(defpackage "REVERSE/SBCL-TRACE-TESTS"
  (:use "CL")
  (:import-from "REVERSE/SBCL-TRACE-TESTS/ORACLE"
                "CONTRACT-CASE-IDS" "CONTRACT-CASE" "FRESH-COPY"
                "ORACLE-METADATA")
  (:export "READ-TEST-FILE" "MATERIALIZE-INPUT" "MATERIALIZE-ARGUMENTS"
           "RUN-CONTRACT-CASE" "CASE-EQUAL-P" "NOTE-ACCEPTANCE"
           "ACCEPTANCE-MAP-VIOLATIONS" "*ACCEPTANCE-LOG*"
           "*ORACLE-PACKAGE-SNAPSHOT*" "UNIQUE-MUTABLE-GRAPH-P"
           "PRODUCTION-STATIC-VIOLATIONS" "ORACLE-POLICY-VIOLATIONS"
           "FIXTURE-METADATA-VIOLATIONS" "CALL-PARSER"
           "ENVELOPE-COMPARISON-VIOLATIONS" "STATIC-ROUTE-VIOLATIONS"
           "ORACLE-ROUTE-VIOLATIONS" "SHARING-ROUTE-VIOLATIONS"
           "ACCEPTANCE-ROUTE-VIOLATIONS" "OUTPUT-SHARING-VIOLATIONS"))

(defpackage "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/REACHABILITY"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-RED"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-GREEN"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-RED"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-GREEN"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))
(defpackage "REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/SBCL-TRACE-TESTS"))

(in-package "REVERSE/SBCL-TRACE-TESTS")

(defparameter *oracle-package-snapshot*
  (let* ((package (find-package "REVERSE/SBCL-TRACE-TESTS/ORACLE"))
         (use-list (sort (copy-list (package-use-list package)) #'string<
                         :key #'package-name))
         (shadowing (sort (copy-list (package-shadowing-symbols package))
                          #'string< :key #'symbol-name))
         (symbols '()))
    (do-symbols (symbol package)
      (multiple-value-bind (found status) (find-symbol (symbol-name symbol) package)
        (when (and found (member status '(:internal :external)))
          (push (list :name (symbol-name symbol) :symbol symbol :status status
                      :home (symbol-package symbol)
                      :function (and (fboundp symbol) (symbol-function symbol))
                      :setf-function (let ((name (list 'setf symbol)))
                                       (and (fboundp name) (fdefinition name)))
                      :boundp (boundp symbol)
                      :compiler-macro (compiler-macro-function symbol))
                symbols))))
    (list :package package
          :use-list use-list
          :shadowing shadowing
          :imports (sort (remove-if
                          (lambda (entry)
                            (eq (getf entry :home) package))
                          (copy-list symbols))
                         #'string< :key (lambda (entry) (getf entry :name)))
          :symbols (sort symbols #'string< :key (lambda (entry) (getf entry :name)))))
  "Oracle yüklendikten hemen sonra alınan package/use/import/function snapshot'ı.")
