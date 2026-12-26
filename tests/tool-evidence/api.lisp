;;;; tests/tool-evidence/api.lisp - T01 export surface, T02 public call arity
;;;; and T03 condition surface and code inventory (S-0036 6 and 7.1).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(defun %external-names (package)
  (let ((names '()))
    (do-external-symbols (symbol package)
      (push (symbol-name symbol) names))
    (sort names #'string<)))

(deftest export-surface-exact
  (ok (equal (%external-names "REVERSE-TOOL-EVIDENCE")
             '("MAP-BINUTILS-EVIDENCE" "MAP-SBCL-TRACE-EVIDENCE"
               "TOOL-EVIDENCE-ERROR" "TOOL-EVIDENCE-ERROR-CODE"
               "TOOL-EVIDENCE-ERROR-FIELD"))
      "T01 exports")
  (ok (every (lambda (name)
               (and (fboundp name) (null (macro-function name))
                    (functionp (fdefinition name))))
             '(reverse-tool-evidence:map-sbcl-trace-evidence
               reverse-tool-evidence:map-binutils-evidence))
      "T01 functions")
  (ok (and (find-class 'reverse-tool-evidence:tool-evidence-error nil)
           (subtypep 'reverse-tool-evidence:tool-evidence-error 'error))
      "T01 condition class")
  (ok (every (lambda (name) (and (fboundp name) (null (macro-function name))))
             '(reverse-tool-evidence:tool-evidence-error-code
               reverse-tool-evidence:tool-evidence-error-field))
      "T01 readers")
  (ok (equal (mapcar #'package-name
                     (package-use-list (find-package "REVERSE-TOOL-EVIDENCE")))
             '("COMMON-LISP"))
      "T01 package uses only CL")
  (note-acceptance :T01 'export-surface-exact))

(deftest public-call-arity-a-cases
  (dolist (spec (reverse/tool-evidence-tests::a-specs))
    (let ((descriptor
            (case-descriptor (spec-expected spec)
                             (call-bridge-arguments (spec-adapter spec)
                                                    (spec-input spec))
                             nil nil nil)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T02 'public-call-arity-a-cases))

(defun %expected-bridge-codes ()
  "Codes of every bridge condition expectation of the T04-T08 case data."
  (let ((codes '()))
    (dolist (spec (append (reverse/tool-evidence-tests::vector-row-specs)
                          (reverse/tool-evidence-tests::k2-specs)
                          (reverse/tool-evidence-tests::k3-specs)
                          (reverse/tool-evidence-tests::k45-specs)
                          (reverse/tool-evidence-tests::k6-specs)))
      (let ((expected (spec-expected spec)))
        (case (first expected)
          (:bridge-error (pushnew (second expected) codes))
          (:ad-and (when (eq (first (second expected)) :bridge-error)
                     (pushnew (second (second expected)) codes))))))
    codes))

(deftest condition-surface-and-code-inventory
  (ok (and (= (length +bridge-codes+) 9)
           (= (length (remove-duplicates +bridge-codes+)) 9))
      "T03 nine contract codes")
  (let ((codes (%expected-bridge-codes)))
    (ok (and (= (length codes) 8)
             (null (set-difference codes +bridge-codes+))
             (null (set-difference (remove :internal-core-rejection +bridge-codes+)
                                   codes)))
        "T03 case data covers exactly eight codes"))
  (note-acceptance :T03 'condition-surface-and-code-inventory))
