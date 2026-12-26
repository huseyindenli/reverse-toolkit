(in-package "REVERSE-BINUTILS")

;;; objdump D/R state machine (contracts/BINUTILS-ADAPTER.md section 5.1).
;;; Every line is exactly one of EMPTY, FORMAT, SECTION, LABEL, INSN or (R
;;; only) RELOC; the classes are disjoint, so the first match is the class.

(defstruct (%od-section (:constructor %make-od-section (name)))
  name
  (label-list '())
  (instruction-list '()))

(defstruct (%od-instruction
            (:constructor %make-od-instruction (address octets text tails)))
  address octets text tails)

(defun %objdump-format-end (text start end)
  "FORMAT: end of the object-name group, or NIL."
  (let ((name-end (%run-end text start end (function %name-octet-p))))
    (and (> name-end start)
         (%rest-is text name-end end ":     file format elf64-x86-64")
         name-end)))

(defun %objdump-section-octet-p (octet)
  "[A-Za-z0-9_.] of the SECTION grammar."
  (or (%alnum-octet-p octet) (= octet 95) (= octet 46)))

(defun %objdump-section-bounds (text start end)
  "SECTION: (values name-start name-end), or NIL."
  (let ((dot (%literal-end text start end "Disassembly of section ")))
    (when (and dot (< dot end) (= (aref text dot) 46))
      (let ((name-end (%run-end text (1+ dot) end
                                (function %objdump-section-octet-p))))
        (when (and (> name-end (1+ dot))
                   (= (1+ name-end) end)
                   (= (aref text name-end) 58))
          (values dot name-end))))))

(defun %label-symbol-octet-p (octet)
  "[^<>\\t] of the LABEL grammar."
  (not (or (= octet 60) (= octet 62) (= octet 9))))

(defun %objdump-label-bounds (text start end)
  "LABEL: (values symbol-start symbol-end), or NIL."
  (let* ((address-end (%hex-exact text start end 16))
         (symbol-start (and address-end (%literal-end text address-end end " <"))))
    (when symbol-start
      (let ((symbol-end (%run-end text symbol-start end
                                  (function %label-symbol-octet-p))))
        (when (and (> symbol-end symbol-start)
                   (%rest-is text symbol-end end ">:"))
          (values symbol-start symbol-end))))))

(defun %relocation-type-octet-p (octet)
  (or (%upper-octet-p octet) (%digit-octet-p octet) (= octet 95)))

(defun %objdump-tails (text start end)
  "RELOC tail list ((offset type target) ...) from the TAB at START, or
:INVALID."
  (let ((position start) (tails '()))
    (loop
      (when (>= position end)
        (return (nreverse tails)))
      (unless (= (aref text position) 9)
        (return :invalid))
      (let* ((offset-start (1+ position))
             (offset-end (%run-end text offset-start end (function %hex-octet-p)))
             (type-body (and (> offset-end offset-start)
                             (%literal-end text offset-end end ": R_X86_64_"))))
        (unless type-body
          (return :invalid))
        (let ((type-end (%run-end text type-body end
                                  (function %relocation-type-octet-p))))
          (unless (and (> type-end type-body) (< type-end end)
                       (= (aref text type-end) 9))
            (return :invalid))
          (let* ((target-start (1+ type-end))
                 (target-end (or (position 9 text :start target-start :end end)
                                 end)))
            (unless (> target-end target-start)
              (return :invalid))
            (push (list (%hex-value text offset-start offset-end)
                        (%octets-string text (+ offset-end 2) type-end)
                        (%octets-string text target-start target-end))
                  tails)
            (setf position target-end)))))))

(defun %objdump-instruction (text start end relocation-p)
  "INSN or RELOC: (values instruction text-end), or NIL.  TEXT-END is where
the RELOC tail starts (END for INSN)."
  (let* ((address-start (%space-end text start end))
         (address-end (%run-end text address-start end (function %hex-octet-p))))
    (when (and (> address-end address-start)
               (< (1+ address-end) end)
               (= (aref text address-end) 58)
               (= (aref text (1+ address-end)) 9))
      (let* ((bytes-start (+ address-end 2))
             (position bytes-start)
             (count 0))
        (loop while (and (< (+ position 2) end)
                         (%hex-octet-p (aref text position))
                         (%hex-octet-p (aref text (1+ position)))
                         (= (aref text (+ position 2)) 32))
              do (incf position 3)
                 (incf count))
        (let ((tab (%space-end text position end)))
          (when (and (> count 0) (< tab end) (= (aref text tab) 9))
            (let* ((text-start (1+ tab))
                   (text-end (or (position 9 text :start text-start :end end) end)))
              (when (> text-end text-start)
                (let ((tails (cond ((= text-end end) '())
                                   (relocation-p (%objdump-tails text text-end end))
                                   (t :invalid))))
                  (unless (eq tails :invalid)
                    (let ((octets (make-array count :element-type '(unsigned-byte 8))))
                      (dotimes (index count)
                        (let ((pair (+ bytes-start (* 3 index))))
                          (setf (aref octets index)
                                (%hex-value text pair (+ pair 2)))))
                      (values (%make-od-instruction
                               (%hex-value text address-start address-end)
                               octets
                               (%octets-string text text-start text-end)
                               tails)
                              text-end))))))))))))

(defun %all-space-string-p (string)
  (every (lambda (character) (char= character (char " " 0))) string))

(defun %parse-objdump (field text relocation-p)
  "Parse D (RELOCATION-P false) or R.  Returns (values format-name
sections-in-input-order section-table projection-or-nil)."
  (let* ((starts (%line-starts text))
         (lines (%line-count starts))
         (format-name nil)
         (sections '())
         (table (make-hash-table :test 'equal))
         (current nil)
         (instructions 0)
         (relocations 0)
         (projection (and relocation-p
                          (make-array (length text) :element-type '(unsigned-byte 8)
                                                    :fill-pointer 0))))
    (dotimes (line lines)
      (let* ((start (%line-start starts line))
             (end (%line-end starts line))
             (keep end))
        (flet ((malformed ()
                 (%adapter-error :malformed-input field line start)))
          (cond
            ((= start end))
            ((%objdump-format-end text start end)
             (when format-name (malformed))
             (setf format-name
                   (%octets-string text start (%objdump-format-end text start end))))
            (t
             (multiple-value-bind (name-start name-end)
                 (%objdump-section-bounds text start end)
               (if name-start
                   (let ((name (%octets-string text name-start name-end)))
                     (when (gethash name table) (malformed))
                     (setf current (%make-od-section name))
                     (setf (gethash name table) current)
                     (push current sections))
                   (multiple-value-bind (symbol-start symbol-end)
                       (%objdump-label-bounds text start end)
                     (if symbol-start
                         (progn
                           (unless current (malformed))
                           (push (cons (%hex-value text start (+ start 16))
                                       (%octets-string text symbol-start symbol-end))
                                 (%od-section-label-list current)))
                         (multiple-value-bind (instruction text-end)
                             (%objdump-instruction text start end relocation-p)
                           (unless instruction (malformed))
                           (when (%all-space-string-p
                                  (%od-instruction-text instruction))
                             (malformed))
                           (unless current (malformed))
                           ;; MUTANT-ANCHOR M24: D/R instruction limit is strict (>).
                           (when (> (1+ instructions) +max-instructions+)
                             (%adapter-error :input-size field line start))
                           (when (> (+ relocations
                                       (length (%od-instruction-tails instruction)))
                                    +max-relocations+)
                             (%adapter-error :input-size field line start))
                           (incf instructions)
                           (incf relocations
                                 (length (%od-instruction-tails instruction)))
                           (setf keep text-end)
                           (push instruction
                                 (%od-section-instruction-list current)))))))))
          (when projection
            (loop for index from start below keep
                  do (vector-push (aref text index) projection))
            (vector-push 10 projection)))))
    (unless format-name
      (%adapter-error :malformed-input field lines (length text)))
    (dolist (section sections)
      (setf (%od-section-label-list section)
            (nreverse (%od-section-label-list section))
            (%od-section-instruction-list section)
            (nreverse (%od-section-instruction-list section))))
    (values format-name (nreverse sections) table projection)))
