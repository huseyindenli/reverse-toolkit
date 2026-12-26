(in-package "REVERSE-BINUTILS")

;;; ANALYZE-BINUTILS-BUNDLE: K1-K7 in contract order and the fresh section 7.1
;;; envelope.  Missing keywords are told apart from NIL with &key supplied-p
;;; variables (S-0034 section 3.3); no sentinel object or global state exists.

(defun %text-fields ()
  (list :disassembly :relocation-disassembly :readelf-sections
        :readelf-symbols :nm-symbols :gcc-assembly))

(defun %list-vector (list)
  "Fresh simple vector with LIST's elements."
  (let ((vector (make-array (length list))))
    (loop for item in list
          for index from 0
          do (setf (svref vector index) item))
    vector))

(defun %fresh-value (value)
  (if (stringp value) (%fresh-string value) value))

(defun %instruction-plist (instruction functions section-name)
  (multiple-value-bind (mnemonic operands)
      (%mnemonic-and-operands (%od-instruction-text instruction))
    (let ((owner (%function-owner functions section-name
                                  (%od-instruction-address instruction)))
          (octets (%od-instruction-octets instruction)))
      (list :address (%od-instruction-address instruction)
            :bytes (%octets-range octets 0 (length octets))
            :text (%fresh-string (%od-instruction-text instruction))
            :mnemonic mnemonic
            :operands operands
            :function (if owner (%fresh-string (%function-name owner)) :padding)))))

(defun %sections-vector (bundle c03-failed)
  (declare (ignorable c03-failed))
  ;; MUTANT-ANCHOR M30: every executable section stays in :sections when C03 fails.
  (let ((rows (%bundle-executable-rows bundle)))
    (%list-vector
     (mapcar (lambda (row)
               (let ((name (%section-row-name row)))
                 (list :index (%section-row-index row)
                       :name (%fresh-string name)
                       :section-octets (%section-row-size row)
                       :flags (%fresh-string (%section-row-flags row))
                       :instructions
                       (%list-vector
                        (mapcar (lambda (instruction)
                                  (%instruction-plist instruction
                                                      (%bundle-functions bundle)
                                                      name))
                                (%section-instructions (%bundle-d-table bundle)
                                                       name))))))
             rows))))

(defun %functions-vector (bundle results)
  (%list-vector
   (loop for func in (%bundle-functions bundle)
         for result in results
         collect (list :section (%fresh-string (%function-section-name func))
                       :value (%function-value func)
                       :size (%function-size func)
                       :name (%fresh-string (%function-name func))
                       :gcc-s-exact-p (and (second result) t)
                       :gcc-s-n1-p (and (first result) t)))))

(defun %relocations-vector (bundle c02-failed)
  (declare (ignorable c02-failed))
  ;; MUTANT-ANCHOR M29: :relocations stays total when C02 fails.
  (%list-vector
   (loop for section in (%bundle-r-sections bundle)
         nconc (loop for instruction in (%od-section-instruction-list section)
                     nconc (loop for (offset type target)
                                   in (%od-instruction-tails instruction)
                                 collect (list :section (%fresh-string
                                                         (%od-section-name section))
                                               :instruction-address
                                               (%od-instruction-address instruction)
                                               :offset offset
                                               :type (%fresh-string type)
                                               :target (%fresh-string target)))))))

(defun %gate-plist (code findings)
  (list :code code :role :gate :status (if findings :fail :pass)
        :matched (if findings 0 1) :total 1))

(defun %finding-plist (finding)
  (destructuring-bind (check kind section name index) finding
    (list :check check :subject-kind kind :section (%fresh-value section)
          :name (%fresh-value name) :index index)))

(defun %envelope (bundle provenance)
  (let* ((results (%gcc-function-results bundle))
         (gates (list (cons :object-name (%c01-object-name bundle))
                      (cons :relocation-projection (%c02-relocation-projection bundle))
                      (cons :executable-sections (%c03-executable-sections bundle))
                      (cons :section-octets (%c04-section-octets bundle))
                      (cons :instruction-layout (%c05-instruction-layout bundle))
                      (cons :instruction-bytes (%c06-instruction-bytes bundle))
                      (cons :function-labels (%c07-function-labels bundle))
                      (cons :function-symbols (%c08-function-symbols bundle))
                      (cons :function-ranges (%c09-function-ranges bundle))
                      (cons :padding (%c10-padding bundle))
                      (cons :gcc-s-n1 (%c11-gcc-s-n1 bundle results))))
         (matched (count-if (function second) results))
         (total (length results)))
    (list :format (%fresh-string "reverse-binutils-cross-check/1")
          :asserted (loop for entry in provenance
                          nconc (list (first entry) (%fresh-value (second entry))))
          :scope :suite-internal-consistency
          :status (if (every (lambda (gate) (null (cdr gate))) gates)
                      :consistent :inconsistent)
          :sections (%sections-vector bundle (cdr (assoc :executable-sections gates)))
          :functions (%functions-vector bundle results)
          :relocations (%relocations-vector
                        bundle (cdr (assoc :relocation-projection gates)))
          :checks (%list-vector
                   (append (mapcar (lambda (gate) (%gate-plist (car gate) (cdr gate)))
                                   gates)
                           (list (list :code :gcc-s-exact :role :report-only
                                       :status (%c12-status matched total)
                                       :matched matched :total total))))
          :findings (%list-vector
                     (mapcar (function %finding-plist)
                             (loop for gate in gates append (cdr gate)))))))

(defun %analyze-texts (texts raw-entries provenance)
  "K7 in field order, then the model, checks and envelope."
  (destructuring-bind (d r sections symbols nm gcc) texts
    (multiple-value-bind (d-format d-sections d-table)
        (%parse-objdump :disassembly d nil)
      (multiple-value-bind (r-format r-sections r-table r-projection)
          (%parse-objdump :relocation-disassembly r t)
        (let* ((section-rows (%parse-readelf-sections sections))
               (symbol-rows (%parse-readelf-symbols symbols))
               (nm-rows (%parse-nm nm))
               (gcc-table (%parse-gcc gcc (function %mnemonic)))
               (raw-table (make-hash-table :test 'equal)))
          (dolist (entry raw-entries)
            (setf (gethash (car entry) raw-table) (cdr entry)))
          (multiple-value-bind (functions excluded)
              (%build-functions section-rows symbol-rows)
            (%envelope
             (%make-bundle :object-name (second (assoc :object-name provenance))
                           :d-format d-format :r-format r-format
                           :d-text d :r-projection r-projection
                           :section-rows section-rows
                           :executable-rows (remove-if-not
                                             (function %executable-row-p)
                                             section-rows)
                           :d-sections d-sections :d-table d-table
                           :r-sections r-sections :r-table r-table
                           :raw-entries raw-entries :raw-table raw-table
                           :functions functions :excluded excluded
                           :nm-rows nm-rows :gcc-table gcc-table)
             provenance)))))))

(defun analyze-binutils-bundle (disassembly relocation-disassembly readelf-sections
                                readelf-symbols nm-symbols raw-sections gcc-assembly
                                &key (run-id nil run-id-p)
                                     (source-id nil source-id-p)
                                     (source-sha256 nil source-sha256-p)
                                     (object-name nil object-name-p)
                                     (object-sha256 nil object-sha256-p)
                                     (optimization nil optimization-p)
                                     (material-origin nil material-origin-p)
                                     (toolchain-id nil toolchain-id-p))
  "Parse and cross-check one caller-captured binutils/gcc text bundle
(contracts/BINUTILS-ADAPTER.md).  Returns a fresh envelope or signals
BINUTILS-ADAPTER-ERROR; argument-shape faults are ANSI PROGRAM-ERRORs."
  (%check-positional-types
   (list :disassembly :relocation-disassembly :readelf-sections :readelf-symbols
         :nm-symbols :raw-sections :gcc-assembly)
   (list disassembly relocation-disassembly readelf-sections readelf-symbols
         nm-symbols raw-sections gcc-assembly))
  (let ((provenance (list (list :run-id run-id run-id-p)
                          (list :source-id source-id source-id-p)
                          (list :source-sha256 source-sha256 source-sha256-p)
                          (list :object-name object-name object-name-p)
                          (list :object-sha256 object-sha256 object-sha256-p)
                          (list :optimization optimization optimization-p)
                          (list :material-origin material-origin material-origin-p)
                          (list :toolchain-id toolchain-id toolchain-id-p)))
        (texts (list disassembly relocation-disassembly readelf-sections
                     readelf-symbols nm-symbols gcc-assembly)))
    (%check-provenance provenance)
    (%check-sizes (%text-fields) texts raw-sections)
    (let ((copies (mapcar (function %simple-octets) texts)))
      (loop for field in (%text-fields)
            for text in copies
            do (%check-text-octets field text))
      (%analyze-texts copies (%check-raw-entries raw-sections) provenance))))
