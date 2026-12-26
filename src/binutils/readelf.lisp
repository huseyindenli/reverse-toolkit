(in-package "REVERSE-BINUTILS")

;;; readelf -S -W and readelf -s -W state machines
;;; (contracts/BINUTILS-ADAPTER.md sections 5.2 and 5.3).

(defstruct (%section-row (:constructor %make-section-row
                             (index name type size flags)))
  index name type size flags)

(defstruct (%symbol-row (:constructor %make-symbol-row
                            (value size type ndx name)))
  value size type ndx name)

(defun %section-legend (index)
  (ecase index
    (0 "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),")
    (1 "  L (link order), O (extra OS processing required), G (group), T (TLS),")
    (2 "  C (compressed), x (unknown), o (OS specific), E (exclude),")
    (3 "  D (mbind), l (large), p (processor specific)")))

(defun %section-row-fields (text start end)
  "ROW grammar: (values index name type size flags), or NIL."
  (block row
    (let ((position (%space-end text start end)))
      (unless (and (< position end) (= (aref text position) 91))
        (return-from row nil))
      (setf position (%space-end text (1+ position) end))
      (let ((index-end (%run-end text position end (function %digit-octet-p))))
        (unless (and (> index-end position)
                     (%literal-end text index-end end "] "))
          (return-from row nil))
        (let* ((index (%decimal-capped text position index-end))
               (name-start (+ index-end 2))
               (name-end (%run-end text name-start end (function %token-octet-p)))
               (type-start (%space-end text name-end end)))
          (unless (> type-start name-end)
            (return-from row nil))
          (let* ((type-end (%run-end text type-start end (function %token-octet-p)))
                 (address-start (%space-end text type-end end)))
            (unless (and (> type-end type-start) (> address-start type-end))
              (return-from row nil))
            (let* ((p1 (%hex-exact text address-start end 16))
                   (p2 (and p1 (%literal-end text p1 end " ")))
                   (p3 (and p2 (%hex-exact text p2 end 6)))
                   (size-start (and p3 (%literal-end text p3 end " ")))
                   (size-end (and size-start (%hex-exact text size-start end 6)))
                   (p4 (and size-end (%literal-end text size-end end " ")))
                   (es-end (and p4 (%hex-exact text p4 end 2))))
              (unless es-end
                (return-from row nil))
              (let* ((flags-start (%space-end text es-end end))
                     (flags-end (%run-end text flags-start end
                                          (function %alpha-octet-p)))
                     (link-start (%space-end text flags-end end)))
                ;; " +(?P<flags>[A-Za-z]*) +": empty flags need two spaces.
                (unless (if (> flags-end flags-start)
                            (and (> flags-start es-end) (> link-start flags-end))
                            (>= (- link-start es-end) 2))
                  (return-from row nil))
                (let* ((link-end (%run-end text link-start end
                                           (function %digit-octet-p)))
                       (info-start (%space-end text link-end end))
                       (info-end (%run-end text info-start end
                                           (function %digit-octet-p)))
                       (align-start (%space-end text info-end end))
                       (align-end (%run-end text align-start end
                                            (function %digit-octet-p))))
                  (unless (and (> link-end link-start)
                               (> info-start link-end) (> info-end info-start)
                               (> align-start info-end) (> align-end align-start)
                               (= align-end end))
                    (return-from row nil))
                  (values index
                          (%octets-string text name-start name-end)
                          (%octets-string text type-start type-end)
                          (%hex-value text size-start size-end)
                          (%octets-string text flags-start flags-end)))))))))))

(defun %section-name-p (name)
  "Nonempty readelf name: \\.[A-Za-z0-9_.-]+."
  (and (>= (length name) 2)
       (char= (char name 0) (char "." 0))
       (every (lambda (character) (%name-octet-p (char-code character))) name)))

(defun %parse-readelf-sections (text)
  "Rows in index order as %SECTION-ROW structures."
  (let* ((field :readelf-sections)
         (starts (%line-starts text))
         (lines (%line-count starts)))
    (labels ((missing ()
               (%adapter-error :malformed-input field lines (length text)))
             (bad (line)
               (%adapter-error :malformed-input field line (%line-start starts line)))
             (bounds (line)
               (when (>= line lines) (missing))
               (values (%line-start starts line) (%line-end starts line)))
             (expect (line literal)
               (multiple-value-bind (start end) (bounds line)
                 (unless (%rest-is text start end literal) (bad line)))))
      (let ((declared 0))
        (multiple-value-bind (start end) (bounds 0)
          ;; MUTANT-ANCHOR M14: line 0 is always the PREAMBLE, never skipped.
          (let* ((count-start (%literal-end text start end "There are "))
                 (count-end (and count-start
                                 (%run-end text count-start end
                                           (function %digit-octet-p))))
                 (hex-start (and count-end (> count-end count-start)
                                 (%literal-end text count-end end
                                               " section headers, starting at offset 0x")))
                 (hex-end (and hex-start
                               (%run-end text hex-start end (function %hex-octet-p)))))
            (unless (and hex-end (> hex-end hex-start) (%rest-is text hex-end end ":"))
              (bad 0))
            (setf declared (%decimal-capped text count-start count-end))
            ;; MUTANT-ANCHOR M27: the declared-N limit is strict (>).
            (when (> declared +max-sections+)
              (%adapter-error :input-size field 0 start))))
        ;; MUTANT-ANCHOR M15: BLANK-AFTER-PREAMBLE is required, never skipped.
        (expect 1 "")
        (expect 2 "Section Headers:")
        (expect 3 "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al")
        (let ((rows '()) (names '()))
          (dotimes (row declared)
            (let ((line (+ 4 row)))
              (multiple-value-bind (start end) (bounds line)
                (multiple-value-bind (index name type size flags)
                    (%section-row-fields text start end)
                  (unless (and index (= index row)
                               (if (= row 0)
                                   (string= name "")
                                   (and (%section-name-p name)
                                        (not (member name names
                                                     :test (function string=))))))
                    (bad line))
                  (push name names)
                  (push (%make-section-row index name type size flags) rows)))))
          (expect (+ 4 declared) "Key to Flags:")
          (dotimes (legend 4)
            (expect (+ 5 declared legend) (%section-legend legend)))
          (unless (= lines (+ 9 declared))
            (bad (+ 9 declared)))
          (nreverse rows))))))

(defun %symbol-row-fields (text start end)
  "Symbol ROW grammar: (values num value size type ndx name), or NIL."
  (block row
    (let* ((num-start (%space-end text start end))
           (num-end (%run-end text num-start end (function %digit-octet-p)))
           (value-start (and (> num-end num-start)
                             (%literal-end text num-end end ": ")))
           (value-end (and value-start (%hex-exact text value-start end 16))))
      (unless value-end
        (return-from row nil))
      (let* ((size-start (%space-end text value-end end))
             (size-end (%run-end text size-start end (function %digit-octet-p)))
             (type-start (and (> size-start value-end) (> size-end size-start)
                              (%literal-end text size-end end " "))))
        (unless type-start
          (return-from row nil))
        (let* ((type-end (%run-end text type-start end (function %upper-octet-p)))
               (bind-start (%space-end text type-end end))
               (bind-end (%run-end text bind-start end (function %upper-octet-p)))
               (vis-start (%space-end text bind-end end))
               (vis-end (%run-end text vis-start end (function %upper-octet-p)))
               (ndx-start (%space-end text vis-end end))
               (ndx-end (%run-end text ndx-start end (function %token-octet-p))))
          (unless (and (> type-end type-start)
                       (> bind-start type-end) (> bind-end bind-start)
                       (> vis-start bind-end) (> vis-end vis-start)
                       (> ndx-start vis-end) (> ndx-end ndx-start))
            (return-from row nil))
          ;; "(?: (?P<name>\\S*))?": nothing, or one SP and a token-only rest.
          (let ((name-start (cond ((= ndx-end end) end)
                                  ((= (aref text ndx-end) 32) (1+ ndx-end))
                                  (t (return-from row nil)))))
            (unless (= (%run-end text name-start end (function %token-octet-p)) end)
              (return-from row nil))
            (values (%decimal-capped text num-start num-end)
                    (%hex-value text value-start value-end)
                    (%decimal-value text size-start size-end)
                    (%octets-string text type-start type-end)
                    (%octets-string text ndx-start ndx-end)
                    (%octets-string text name-start end))))))))

(defun %numeric-ndx-p (ndx)
  (and (> (length ndx) 0)
       (every (lambda (character) (%digit-octet-p (char-code character))) ndx)))

(defun %parse-readelf-symbols (text)
  "Rows in num order as %SYMBOL-ROW structures."
  (let* ((field :readelf-symbols)
         (starts (%line-starts text))
         (lines (%line-count starts)))
    (labels ((missing ()
               (%adapter-error :malformed-input field lines (length text)))
             (bad (line)
               (%adapter-error :malformed-input field line (%line-start starts line)))
             (bounds (line)
               (when (>= line lines) (missing))
               (values (%line-start starts line) (%line-end starts line))))
      (let ((declared 0) (rows '()) (functions 0))
        ;; MUTANT-ANCHOR M16: LEADING-BLANK is required, never skipped.
        (multiple-value-bind (start end) (bounds 0)
          (unless (= start end) (bad 0)))
        (multiple-value-bind (start end) (bounds 1)
          (let* ((count-start (%literal-end text start end
                                            "Symbol table '.symtab' contains "))
                 (count-end (and count-start
                                 (%run-end text count-start end
                                           (function %digit-octet-p)))))
            (unless (and count-end (> count-end count-start)
                         (%rest-is text count-end end " entries:"))
              (bad 1))
            (setf declared (%decimal-capped text count-start count-end))))
        (multiple-value-bind (start end) (bounds 2)
          (unless (%rest-is text start end
                            "   Num:    Value          Size Type    Bind   Vis      Ndx Name")
            (bad 2)))
        (dotimes (row declared)
          (let ((line (+ 3 row)))
            (multiple-value-bind (start end) (bounds line)
              (multiple-value-bind (num value size type ndx name)
                  (%symbol-row-fields text start end)
                ;; MUTANT-ANCHOR M17: the trailing name may be empty.
                (unless (and num (= num row))
                  (bad line))
                (when (and (string= type "FUNC") (%numeric-ndx-p ndx))
                  (incf functions)
                  ;; MUTANT-ANCHOR M23: the FUNC parsed limit is strict (>).
                  (when (> functions +max-functions+)
                    (%adapter-error :input-size field line start)))
                (push (%make-symbol-row value size type ndx name) rows)))))
        (unless (= lines (+ 3 declared))
          (bad (+ 3 declared)))
        (nreverse rows)))))
