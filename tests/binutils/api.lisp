;;;; tests/binutils/api.lisp - T01 export surface and T02 public call shape
;;;; (S-0034 6 and 7.1).

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(defun %external-names (package)
  (let ((names '()))
    (do-external-symbols (symbol package)
      (push (symbol-name symbol) names))
    (sort names #'string<)))

(deftest export-surface-exact
  (ok (equal (%external-names "REVERSE-BINUTILS")
             '("ANALYZE-BINUTILS-BUNDLE" "BINUTILS-ADAPTER-ERROR"
               "BINUTILS-ADAPTER-ERROR-CODE" "BINUTILS-ADAPTER-ERROR-FIELD"
               "BINUTILS-ADAPTER-ERROR-LINE-INDEX"
               "BINUTILS-ADAPTER-ERROR-OCTET-OFFSET"))
      "T01 exports")
  (ok (and (fboundp 'reverse-binutils:analyze-binutils-bundle)
           (null (macro-function 'reverse-binutils:analyze-binutils-bundle))
           (functionp (fdefinition 'reverse-binutils:analyze-binutils-bundle)))
      "T01 function")
  (ok (and (find-class 'reverse-binutils:binutils-adapter-error nil)
           (subtypep 'reverse-binutils:binutils-adapter-error 'condition))
      "T01 condition class")
  (ok (every (lambda (name) (and (fboundp name) (null (macro-function name))))
             '(reverse-binutils:binutils-adapter-error-code
               reverse-binutils:binutils-adapter-error-field
               reverse-binutils:binutils-adapter-error-line-index
               reverse-binutils:binutils-adapter-error-octet-offset))
      "T01 readers")
  (note-acceptance :T01 'export-surface-exact))

(defun %a-case-specs ()
  "S-0034 7.1: argument lists are built at run time and passed through APPLY."
  (let ((program-error (lambda () (list :program-error)))
        (e0 (lambda () (list :value (expected-envelope "all-pass")))))
    (flet ((arguments (function)
             (lambda ()
               (values (funcall function (base-positional) (base-keywords)) '()))))
      (list
       (make-spec "owner/A01"
                  (arguments (lambda (positional keywords)
                               (append (butlast positional) keywords)))
                  program-error)
       (make-spec "owner/A02"
                  (arguments (lambda (positional keywords)
                               (append positional
                                       (list (copy-seq (seventh positional)))
                                       keywords)))
                  program-error)
       (make-spec "owner/A03"
                  (arguments (lambda (positional keywords)
                               (append positional keywords (list :extra 1))))
                  program-error)
       (make-spec "owner/A04"
                  (arguments (lambda (positional keywords)
                               (append positional keywords (list :run-id))))
                  program-error)
       (make-spec "owner/A05"
                  (arguments (lambda (positional keywords)
                               (append positional keywords
                                       (list :run-id (copy-seq "")))))
                  e0)
       (make-spec "owner/A06"
                  (arguments (lambda (positional keywords)
                               (append positional
                                       (list :run-id (copy-seq ""))
                                       keywords)))
                  (lambda () (list :error :invalid-provenance :run-id nil nil)))
       (make-spec "owner/A07"
                  (arguments (lambda (positional keywords)
                               (declare (ignore keywords))
                               positional))
                  (lambda () (list :error :missing-provenance :run-id nil nil)))
       (make-spec "owner/A08"
                  (arguments (lambda (positional keywords)
                               (append positional
                                       (with-keyword-value keywords :run-id nil))))
                  (lambda () (list :error :invalid-provenance :run-id nil nil)))))))

(deftest public-call-shape-a-cases
  (dolist (spec (%a-case-specs))
    (let ((descriptor (spec-descriptor spec :T02)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T02 'public-call-shape-a-cases))
