(in-package "REVERSE-BINUTILS")

;;; C01-C12 and the section 7.2 findings order/dedupe
;;; (contracts/BINUTILS-ADAPTER.md sections 6.2 and 7.2).  A finding is the
;;; internal list (check-code subject-kind section name index); section, name
;;; and index may be :NOT-APPLICABLE.  Strings are copied when the envelope is
;;; built, never here.

(defstruct (%bundle (:constructor %make-bundle))
  object-name d-format r-format d-text r-projection
  section-rows executable-rows d-sections d-table r-sections r-table
  raw-entries raw-table functions excluded nm-rows gcc-table)

(defun %finding (check kind &key (section :not-applicable) (name :not-applicable)
                                 (index :not-applicable))
  (list check kind section name index))

(defun %dedupe (findings)
  "Keep the first occurrence of each (section name index) subject."
  (let ((seen (make-hash-table :test 'equal)) (kept '()))
    (dolist (finding findings (nreverse kept))
      (let ((key (cddr finding)))
        (unless (gethash key seen)
          (setf (gethash key seen) t)
          (push finding kept))))))

(defun %section-instructions (table name)
  (let ((section (gethash name table)))
    (and section (%od-section-instruction-list section))))

(defun %c01-object-name (bundle)
  (let ((d (%bundle-d-format bundle)) (r (%bundle-r-format bundle)))
    ;; MUTANT-ANCHOR M01: C01 fails unless D format = R format = asserted name.
    (if (and (string= d r) (string= d (%bundle-object-name bundle)))
        '()
        (mapcar (lambda (name) (%finding :object-name :object :name name))
                (if (string= d r) (list d) (list d r))))))

(defun %c02-relocation-projection (bundle)
  ;; MUTANT-ANCHOR M02: C02 fails unless the R projection equals D.
  (if (%octets-equal-p (%bundle-r-projection bundle) (%bundle-d-text bundle))
      '()
      (list (%finding :relocation-projection :bundle))))

(defun %raw-present-p (bundle name)
  (nth-value 1 (gethash name (%bundle-raw-table bundle))))

(defun %c03-executable-sections (bundle)
  (let ((bad '()) (names '()) (extras '()))
    (dolist (row (%bundle-executable-rows bundle))
      (let* ((name (%section-row-name row))
             (size (%section-row-size row))
             (in-d (gethash name (%bundle-d-table bundle)))
             (in-r (gethash name (%bundle-r-table bundle))))
        (push name names)
        (when (or (not (%raw-present-p bundle name))
                  (and (> size 0) (or (not in-d) (not in-r)))
                  (and (= size 0) (or in-d in-r)))
          (push (%finding :executable-sections :section :section name) bad))))
    (flet ((note (name)
             (unless (or (member name names :test (function string=))
                         (member name extras :test (function string=)))
               (push name extras))))
      (dolist (section (%bundle-d-sections bundle)) (note (%od-section-name section)))
      (dolist (section (%bundle-r-sections bundle)) (note (%od-section-name section)))
      (dolist (entry (%bundle-raw-entries bundle)) (note (car entry))))
    ;; MUTANT-ANCHOR M03: C03 fails on any executable-set mismatch.
    (append (nreverse bad)
            (mapcar (lambda (name) (%finding :executable-sections :section :section name))
                    (sort extras (function string<))))))

(defun %c04-section-octets (bundle)
  (let ((findings '()))
    (dolist (row (%bundle-executable-rows bundle) (nreverse findings))
      (let ((name (%section-row-name row)))
        (multiple-value-bind (octets present)
            (gethash name (%bundle-raw-table bundle))
          ;; MUTANT-ANCHOR M04: C04 fails on missing raw or a size mismatch.
          (unless (and present (= (length octets) (%section-row-size row)))
            (push (%finding :section-octets :section :section name) findings)))))))

(defun %c05-instruction-layout (bundle)
  (let ((findings '()))
    (dolist (row (%bundle-executable-rows bundle))
      (let ((name (%section-row-name row)) (expected 0) (local '()))
        (dolist (instruction (%section-instructions (%bundle-d-table bundle) name))
          (unless (= (%od-instruction-address instruction) expected)
            (push (%finding :instruction-layout :instruction
                            :section name :index (%od-instruction-address instruction))
                  local))
          (incf expected (length (%od-instruction-octets instruction))))
        (setf findings (append (reverse (%dedupe (nreverse local))) findings))
        (unless (= expected (%section-row-size row))
          (push (%finding :instruction-layout :section :section name) findings))))
    ;; MUTANT-ANCHOR M05: C05 fails on any cumulative-address mismatch.
    (nreverse findings)))

(defun %instruction-octets-equal-p (instructions octets)
  (let ((position 0) (count (length octets)))
    (dolist (instruction instructions (= position count))
      (let ((bytes (%od-instruction-octets instruction)))
        (when (> (+ position (length bytes)) count)
          (return nil))
        (dotimes (index (length bytes))
          (unless (= (aref bytes index) (aref octets (+ position index)))
            (return-from %instruction-octets-equal-p nil)))
        (incf position (length bytes))))))

(defun %c06-instruction-bytes (bundle)
  (let ((findings '()))
    (dolist (row (%bundle-executable-rows bundle) (nreverse findings))
      (let ((name (%section-row-name row)))
        (multiple-value-bind (octets present)
            (gethash name (%bundle-raw-table bundle))
          ;; MUTANT-ANCHOR M06: C06 fails unless raw exists and equals D bytes.
          (unless (and present
                       (or (= (%section-row-size row) 0)
                           (gethash name (%bundle-d-table bundle)))
                       (%instruction-octets-equal-p
                        (%section-instructions (%bundle-d-table bundle) name)
                        octets))
            (push (%finding :instruction-bytes :section :section name) findings)))))))

(defun %pair< (left right)
  (if (/= (car left) (car right))
      (< (car left) (car right))
      (and (string< (cdr left) (cdr right)) t)))

(defun %sorted-pairs (pairs)
  (sort (copy-list pairs) (function %pair<)))

(defun %c07-function-labels (bundle)
  (let* ((executable (mapcar (function %section-row-name)
                             (%bundle-executable-rows bundle)))
         (d-only (sort (loop for section in (%bundle-d-sections bundle)
                             for name = (%od-section-name section)
                             unless (member name executable :test (function string=))
                               collect name)
                       (function string<)))
         (findings '()))
    (dolist (name (append executable d-only))
      (let* ((section (gethash name (%bundle-d-table bundle)))
             (marks (%sorted-pairs (and section (%od-section-label-list section))))
             (functions (%sorted-pairs
                         (loop for func in (%bundle-functions bundle)
                               when (string= (%function-section-name func) name)
                                 collect (cons (%function-value func)
                                               (%function-name func))))))
        ;; MUTANT-ANCHOR M19: labels are compared as a multiset (list), not a set.
        (unless (equal marks functions)
          (push (%finding :function-labels :section :section name) findings))))
    ;; MUTANT-ANCHOR M07: C07 fails on a label mismatch or an excluded FUNC.
    (append (nreverse findings)
            (%dedupe (mapcar (lambda (entry)
                               (%finding :function-labels :function
                                         :section (first entry) :name (second entry)
                                         :index (third entry)))
                             (%bundle-excluded bundle))))))

(defun %nm-function-row-p (row)
  (let ((type (%nm-row-type row)))
    (or (char= type (char "t" 0)) (char= type (char "T" 0)))))

(defun %c08-function-symbols (bundle)
  (let* ((rows (remove-if-not (function %nm-function-row-p) (%bundle-nm-rows bundle)))
         (used (make-array (length rows) :initial-element nil))
         (functions (%bundle-functions bundle))
         (subjects (make-hash-table :test 'equal))
         (unbound nil))
    (flet ((note (func)
             (setf (gethash (list (%function-section-name func)
                                  (%function-name func)
                                  (%function-value func))
                            subjects)
                   t)))
      (dolist (func functions)
        (let ((hit (loop for row in rows
                         for index from 0
                         ;; MUTANT-ANCHOR M18: only WITH-SIZE rows cancel exactly.
                         when (and (not (aref used index))
                                   (eq (%nm-row-kind row) :with-size)
                                   (= (%nm-row-value row) (%function-value func))
                                   (= (%nm-row-size row) (%function-size func))
                                   (string= (%nm-row-name row) (%function-name func)))
                           return index)))
          (if hit
              (setf (aref used hit) t)
              (note func))))
      (loop for row in rows
            for index from 0
            unless (aref used index)
              do (let ((matches
                         (remove-if-not
                          (lambda (func)
                            (and (string= (%nm-row-name row) (%function-name func))
                                 (or (eq (%nm-row-kind row) :undefined)
                                     (= (%nm-row-value row) (%function-value func)))))
                          functions)))
                   (if (= (length matches) 1)
                       (note (first matches))
                       (setf unbound t)))))
    ;; MUTANT-ANCHOR M08: C08 fails on an uncancelled or unbound nm t/T row.
    (append (%dedupe
             (loop for func in functions
                   when (gethash (list (%function-section-name func)
                                       (%function-name func)
                                       (%function-value func))
                                 subjects)
                     collect (%finding :function-symbols :function
                                       :section (%function-section-name func)
                                       :name (%function-name func)
                                       :index (%function-value func))))
            (and unbound (list (%finding :function-symbols :bundle))))))

(defun %section-size (bundle name)
  (%section-row-size (find name (%bundle-section-rows bundle)
                           :key (function %section-row-name) :test (function string=))))

(defun %c09-function-ranges (bundle)
  (let ((functions (%bundle-functions bundle)))
    ;; MUTANT-ANCHOR M09: C09 fails on an overflowing or overlapping FUNC range.
    (%dedupe
     (loop for func in functions
           for start = (%function-value func)
           for stop = (+ start (%function-size func))
           when (or (> stop (%section-size bundle (%function-section-name func)))
                    (some (lambda (other)
                            (and (not (eq other func))
                                 (string= (%function-section-name other)
                                          (%function-section-name func))
                                 (< (max start (%function-value other))
                                    (min stop (+ (%function-value other)
                                                 (%function-size other))))))
                          functions))
             collect (%finding :function-ranges :function
                               :section (%function-section-name func)
                               :name (%function-name func)
                               :index start)))))

(defun %c10-padding (bundle)
  (let ((findings '()))
    (dolist (row (%bundle-executable-rows bundle))
      (let ((name (%section-row-name row)) (local '()))
        (dolist (instruction (%section-instructions (%bundle-d-table bundle) name))
          ;; MUTANT-ANCHOR M10: C10 fails on non-NOP text outside every FUNC.
          (unless (or (%function-owner (%bundle-functions bundle) name
                                       (%od-instruction-address instruction))
                      (%nop-family-p (%od-instruction-text instruction)))
            (push (%finding :padding :instruction :section name
                            :index (%od-instruction-address instruction))
                  local)))
        (setf findings (append findings (%dedupe (nreverse local))))))
    findings))

(defun %function-objdump-texts (bundle func)
  (loop for instruction in (%section-instructions (%bundle-d-table bundle)
                                                  (%function-section-name func))
        for address = (%od-instruction-address instruction)
        when (and (<= (%function-value func) address)
                  (< address (+ (%function-value func) (%function-size func))))
          collect (%od-instruction-text instruction)))

(defun %gcc-function-results (bundle)
  "List of (n1-p exact-p) per envelope FUNC; NIL entries for a missing or
duplicate gcc counterpart."
  (let* ((functions (%bundle-functions bundle))
         (counts (make-hash-table :test 'equal)))
    (dolist (func functions)
      (incf (gethash (%function-name func) counts 0)))
    (mapcar (lambda (func)
              (multiple-value-bind (mnemonics present)
                  (gethash (%function-name func) (%bundle-gcc-table bundle))
                (if (or (not present) (> (gethash (%function-name func) counts) 1))
                    (list nil nil)
                    (let ((texts (%function-objdump-texts bundle func)))
                      (list (%n1-p mnemonics texts)
                            (and (= (length mnemonics) (length texts))
                                 (every (lambda (gcc text)
                                          (string= gcc (%mnemonic text)))
                                        mnemonics texts)
                                 t))))))
            functions)))

(defun %c11-gcc-s-n1 (bundle results)
  (let ((functions (%bundle-functions bundle)))
    ;; MUTANT-ANCHOR M28: zero FUNC fails C11 with one bundle finding.
    (if (null functions)
        (list (%finding :gcc-s-n1 :bundle))
        ;; MUTANT-ANCHOR M11: C11 fails on a missing/duplicate gcc FUNC or N1 false.
        (%dedupe
         (loop for func in functions
               for result in results
               unless (first result)
                 collect (%finding :gcc-s-n1 :function
                                   :section (%function-section-name func)
                                   :name (%function-name func)
                                   :index (%function-value func)))))))

(defun %c12-status (matched total)
  ;; MUTANT-ANCHOR M12: C12 passes exactly when matched = total.
  (if (= matched total) :pass :fail))
