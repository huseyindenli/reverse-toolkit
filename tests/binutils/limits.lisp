;;;; tests/binutils/limits.lisp - T11 size and parsed limits (S-0034 7.5)
;;;; and T03, which is defined after T04-T11 so that it reads the adapter
;;;; condition codes those tests observed in the same process.

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(defparameter +limit-input-table+
  '(
    ("L01" :disassembly 1048576)
    ("L02" :disassembly 1048577)
    ("L03a" :disassembly 1048576)
    ("L03a" :relocation-disassembly 1048576)
    ("L03a" :readelf-sections 1048576)
    ("L03a" :readelf-symbols 1048574)
    ("L03a" :nm-symbols 1)
    ("L03a" :gcc-assembly 1)
    ("L03b" :readelf-symbols 1048575)
    ("L04a" :disassembly 3)
    ("L04b" :disassembly 3)
    ("L05a" :raw-big 4194302)
    ("L05b" :raw-big 4194303)
    ("L06a" :readelf-symbols 250027)
    ("L06a" :nm-symbols 3)
    ("L06b" :readelf-symbols 250088)
    ("L07a" :disassembly 983107)
    ("L07a" :relocation-disassembly 3)
    ("L07b" :disassembly 983122)
    ("L08a" :relocation-disassembly 983107)
    ("L08a" :readelf-sections 3)
    ("L08b" :relocation-disassembly 983122)
    ("L10a" :readelf-sections 23613)
    ("L10a" :readelf-symbols 3))
  "S-0034 7.5: changed L-input field byte counts (SHA-256 values are checked by s3-cases-check.py).")

(defun %limit-input-length (id slot)
  "Byte length of the materialized L-case input field (or raw .big entry)."
  (let* ((owner-case (or (find id (owner-cases)
                               :key (lambda (entry) (getf entry :id))
                               :test #'string=)
                         (error "Unknown L case ~A" id)))
         (change-slot (if (eq slot :raw-big) :raw-sections slot))
         (change (or (assoc change-slot (getf owner-case :changes))
                     (error "L case ~A does not change ~S" id change-slot)))
         (value (materialize-positional (second change))))
    (if (eq slot :raw-big)
        (length (svref (or (find ".big" value :key (lambda (entry) (svref entry 0))
                                              :test #'string=)
                           (error "L case ~A has no .big entry" id))
                       1))
        (length value))))

(deftest size-limit-l-cases-exact
  (ok (= (length (parsed-limit-vectors)) 1) "T11 parsed-limit inventory")
  (ok (= (length (owner-case-specs "L")) 15) "T11 L inventory")
  (ok (= (length +limit-input-table+) 24) "T11 L length table")
  (dolist (row +limit-input-table+)
    (destructuring-bind (id slot size) row
      (ok (= (%limit-input-length id slot) size)
          (format nil "T11 ~A ~(~A~) length" id (symbol-name slot)))))
  (dolist (spec (append (limit-case-specs) (owner-case-specs "L")))
    (let ((descriptor (spec-descriptor spec :T11)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T11 'size-limit-l-cases-exact))

(defun %caught-condition (spec)
  (multiple-value-bind (positional keywords) (funcall (getf spec :inputs))
    (handler-case
        (progn (apply #'reverse-binutils:analyze-binutils-bundle
                      (append positional keywords))
               nil)
      (reverse-binutils:binutils-adapter-error (condition) condition))))

(deftest condition-class-readers-and-eight-codes
  (ok (subtypep 'reverse-binutils:binutils-adapter-error 'error)
      "T03 error subclass")
  (let ((positioned (%caught-condition
                     (find "grammar/objdump-empty-negative" (grammar-case-specs)
                           :key #'spec-id :test #'string=)))
        (unpositioned (%caught-condition
                       (find "error/k1-before-k2" (error-case-specs)
                             :key #'spec-id :test #'string=))))
    (ok (and positioned
             (typep positioned 'error)
             (eq (reverse-binutils:binutils-adapter-error-code positioned)
                 :malformed-input)
             (eq (reverse-binutils:binutils-adapter-error-field positioned)
                 :disassembly)
             (eql (reverse-binutils:binutils-adapter-error-line-index positioned) 1)
             (eql (reverse-binutils:binutils-adapter-error-octet-offset positioned)
                  34))
        "T03 readers on a positioned condition")
    (ok (and unpositioned
             (eq (reverse-binutils:binutils-adapter-error-code unpositioned)
                 :invalid-argument)
             (eq (reverse-binutils:binutils-adapter-error-field unpositioned)
                 :disassembly)
             (null (reverse-binutils:binutils-adapter-error-line-index unpositioned))
             (null (reverse-binutils:binutils-adapter-error-octet-offset
                    unpositioned)))
        "T03 readers on an unpositioned condition"))
  (ok (equal (sort (copy-list (observed-codes
                               '(:T04 :T05 :T06 :T07 :T08 :T09 :T10 :T11)))
                   #'string< :key #'symbol-name)
             (sort (copy-list +adapter-codes+) #'string< :key #'symbol-name))
      "T03 codes observed in T04-T11 are exactly the eight")
  (note-acceptance :T03 'condition-class-readers-and-eight-codes))
