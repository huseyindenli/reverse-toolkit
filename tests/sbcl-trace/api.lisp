(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(defun %external-names (package)
  (let ((names '()))
    (do-external-symbols (symbol package)
      (push (symbol-name symbol) names))
    (sort names #'string<)))

(deftest export-surface-and-public-call-shape
  (ok (equal (%external-names "REVERSE-SBCL-TRACE")
             '("PARSE-SBCL-TRACE" "SBCL-TRACE-ERROR"
               "SBCL-TRACE-ERROR-CODE" "SBCL-TRACE-ERROR-FIELD"
               "SBCL-TRACE-ERROR-OCTET-OFFSET")) "T01 exports")
  (dolist (id '(:Y01 :Y02 :Y03 :Y04 :Y05 :Y06))
    (ok (case-equal-p id) (string id)))
  (note-acceptance :T01 'export-surface-and-public-call-shape))

(deftest condition-readers-and-eight-codes
  (let ((codes '()))
    (dolist (id '(:X01 :X04 :X06 :X22 :X26 :X28 :X29 :X30))
      (multiple-value-bind (actual expected) (run-contract-case id)
        (ok (equal actual expected) (string id))
        (pushnew (second actual) codes)))
    (ok (equal (sort codes #'string< :key #'symbol-name)
               (sort (copy-list '(:invalid-octets :missing-provenance
                                  :invalid-provenance :unsupported-producer
                                  :empty-trace :trace-too-large :trace-not-utf8
                                  :too-many-pages))
                     #'string< :key #'symbol-name)) "T02 code set"))
  (ok (subtypep 'reverse-sbcl-trace:sbcl-trace-error 'error) "T02 condition")
  (note-acceptance :T02 'condition-readers-and-eight-codes))

(deftest input-and-caller-values-unchanged
  (let* ((case (reverse/sbcl-trace-tests/oracle:contract-case :E01))
         (input (materialize-input (getf case :input)))
         (arguments (materialize-arguments (getf case :arguments)))
         (input-copy (copy-seq input))
         (argument-copy (reverse/sbcl-trace-tests/oracle:fresh-copy arguments)))
    (apply #'reverse-sbcl-trace:parse-sbcl-trace input arguments)
    (ok (equalp input input-copy) "T15 input")
    (ok (equalp arguments argument-copy) "T15 callers"))
  (note-acceptance :T15 'input-and-caller-values-unchanged))
