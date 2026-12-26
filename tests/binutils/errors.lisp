;;;; tests/binutils/errors.lisp - T04 error vectors, T05 K-cases and T06
;;;; P-cases (S-0034 6, 7.2 and 7.3).

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(deftest error-priority-k1-k7-exact
  (ok (= (length (error-vectors)) 9) "T04 inventory")
  (dolist (spec (error-case-specs))
    (let ((descriptor (spec-descriptor spec :T04)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T04 'error-priority-k1-k7-exact))

(defun %raw-octets (positional)
  "Octets of B's single .text raw entry."
  (svref (svref (sixth positional) 0) 1))

(defun %k-case-specs ()
  "S-0034 7.2 K01-K11 except K04, which T05 checks inline."
  (flet ((slot-case (id slot function expected)
           (make-spec (concatenate 'string "owner/" id)
                      (lambda ()
                        (let ((positional (base-positional)))
                          (values (replace-slot positional slot
                                                (funcall function positional))
                                  (base-keywords))))
                      expected))
         (condition (code field)
           (lambda () (list :error code field nil nil))))
    (list
     (slot-case "K01" :disassembly
                (lambda (positional) (map 'string #'code-char (first positional)))
                (condition :invalid-argument :disassembly))
     (slot-case "K02" :relocation-disassembly
                (lambda (positional) (coerce (second positional) 'simple-vector))
                (condition :invalid-argument :relocation-disassembly))
     (slot-case "K03" :raw-sections
                (lambda (positional) (coerce (sixth positional) 'list))
                (condition :invalid-argument :raw-sections))
     (slot-case "K05" :nm-symbols
                (lambda (positional) (declare (ignore positional)) nil)
                (condition :invalid-argument :nm-symbols))
     (slot-case "K06" :gcc-assembly
                (lambda (positional)
                  (declare (ignore positional))
                  (make-array 0 :element-type '(unsigned-byte 8)))
                (condition :input-size :gcc-assembly))
     (slot-case "K07" :raw-sections
                (lambda (positional) (declare (ignore positional)) (vector))
                (condition :input-size :raw-sections))
     (slot-case "K08" :raw-sections
                (lambda (positional)
                  (vector (list (copy-seq ".text") (%raw-octets positional))))
                (condition :malformed-input :raw-sections))
     (slot-case "K09" :raw-sections
                (lambda (positional)
                  (vector (vector (copy-seq ".text") (%raw-octets positional) 0)))
                (condition :malformed-input :raw-sections))
     (slot-case "K10" :raw-sections
                (lambda (positional)
                  (vector (vector (copy-seq "text") (%raw-octets positional))))
                (condition :malformed-input :raw-sections))
     (slot-case "K11" :raw-sections
                (lambda (positional)
                  (vector (vector (copy-seq ".text")
                                  (coerce (%raw-octets positional) 'simple-vector))))
                (condition :malformed-input :raw-sections)))))

(deftest shallow-type-k-cases-exact
  (dolist (spec (%k-case-specs))
    (let ((descriptor (spec-descriptor spec :T05)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  ;; K04: adjustable octet vector whose fill pointer is B's nm length,
  ;; followed by sixteen #xff octets past the fill pointer.
  (let* ((positional (base-positional))
         (nm (fifth positional))
         (size (length nm))
         (fill-vector (make-array (+ size 16) :element-type '(unsigned-byte 8)
                                           :adjustable t :fill-pointer size)))
    (dotimes (index size) (setf (aref fill-vector index) (aref nm index)))
    (loop for index from size below (+ size 16)
          do (setf (aref fill-vector index) 255))
    (let* ((storage (let ((copy (make-array (+ size 16)
                                            :element-type '(unsigned-byte 8))))
                      (dotimes (index (+ size 16) copy)
                        (setf (aref copy index) (aref fill-vector index)))))
           (actual (call-adapter (replace-slot positional :nm-symbols fill-vector)
                                 (base-keywords)))
           (descriptor (case-descriptor (list :value (expected-envelope "all-pass"))
                                        actual)))
      (when (eq (first actual) :error)
        (note-observed-code :T05 (second actual)))
      (ok (string= descriptor "none") (case-label "owner/K04" descriptor))
      (ok (and (= (fill-pointer fill-vector) size)
               (adjustable-array-p fill-vector)
               (= (array-dimension fill-vector 0) (+ size 16))
               (loop for index below (+ size 16)
                     always (= (aref fill-vector index) (aref storage index))))
          "T05 K04 vector and fill pointer unchanged")))
  (note-acceptance :T05 'shallow-type-k-cases-exact))

(defun %p-case-specs ()
  "S-0034 7.3 P01-P22.  Values are built fresh for every call."
  (labels ((ccedilla (count) (make-string count :initial-element (code-char #xE7)))
           (repeat (count character) (make-string count :initial-element character))
           (keyword-case (id key value expected)
             (make-spec (concatenate 'string "owner/" id)
                        (lambda ()
                          (values (base-positional)
                                  (with-keyword-value (base-keywords) key
                                                      (funcall value))))
                        expected))
           (condition (code field)
             (lambda () (list :error code field nil nil)))
           (envelope (name path value)
             (lambda ()
               (list :value (set-path (expected-envelope name) path
                                      (funcall value))))))
    (list
     (keyword-case "P01" :run-id (lambda () (ccedilla 128))
                   (envelope "all-pass" '(:asserted :run-id)
                             (lambda () (ccedilla 128))))
     (keyword-case "P02" :run-id
                   (lambda () (concatenate 'string (ccedilla 128) "a"))
                   (condition :invalid-provenance :run-id))
     (keyword-case "P03" :run-id (lambda () (copy-seq ""))
                   (condition :invalid-provenance :run-id))
     (keyword-case "P04" :run-id
                   (lambda () (concatenate 'string "a" (string (code-char #xD800))))
                   (condition :invalid-provenance :run-id))
     (keyword-case "P05" :run-id (lambda () :x)
                   (condition :invalid-provenance :run-id))
     (keyword-case "P06" :source-id (lambda () (copy-seq ""))
                   (condition :invalid-provenance :source-id))
     (keyword-case "P07" :source-sha256
                   (lambda () (concatenate 'string "A" (repeat 63 #\0)))
                   (condition :invalid-provenance :source-sha256))
     (keyword-case "P08" :source-sha256 (lambda () (repeat 63 #\0))
                   (condition :invalid-provenance :source-sha256))
     (keyword-case "P09" :object-name (lambda () (repeat 255 #\x))
                   (envelope "c01-fail" '(:asserted :object-name)
                             (lambda () (repeat 255 #\x))))
     (keyword-case "P10" :object-name (lambda () (repeat 256 #\x))
                   (condition :invalid-provenance :object-name))
     (keyword-case "P11" :object-name (lambda () (copy-seq "x/o"))
                   (condition :invalid-provenance :object-name))
     (keyword-case "P12" :object-sha256
                   (lambda () (concatenate 'string "A" (repeat 63 #\1)))
                   (condition :invalid-provenance :object-sha256))
     (keyword-case "P13" :optimization (lambda () :o1)
                   (condition :invalid-provenance :optimization))
     (keyword-case "P14" :optimization (lambda () (copy-seq "o0"))
                   (condition :invalid-provenance :optimization))
     (keyword-case "P15" :optimization (lambda () :o2)
                   (envelope "all-pass" '(:asserted :optimization)
                             (lambda () :o2)))
     (keyword-case "P16" :material-origin (lambda () (copy-seq "first-party"))
                   (condition :invalid-provenance :material-origin))
     (keyword-case "P17" :material-origin (lambda () :third-party)
                   (condition :unsupported-provenance :material-origin))
     (keyword-case "P18" :toolchain-id (lambda () (repeat 257 #\a))
                   (condition :invalid-provenance :toolchain-id))
     (keyword-case "P19" :toolchain-id (lambda () (copy-seq "other"))
                   (condition :unsupported-provenance :toolchain-id))
     (keyword-case "P20" :toolchain-id (lambda () (ccedilla 1))
                   (condition :invalid-provenance :toolchain-id))
     (make-spec "owner/P21"
                (lambda ()
                  (values (base-positional)
                          (without-keyword (base-keywords) :optimization)))
                (condition :missing-provenance :optimization))
     (make-spec "owner/P22"
                (lambda ()
                  (values (base-positional)
                          (without-keyword
                           (with-keyword-value (base-keywords) :run-id (copy-seq ""))
                           :object-sha256)))
                (condition :invalid-provenance :run-id)))))

(deftest provenance-p-cases-exact
  (dolist (spec (%p-case-specs))
    (let ((descriptor (spec-descriptor spec :T06)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T06 'provenance-p-cases-exact))
