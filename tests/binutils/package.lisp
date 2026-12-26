;;;; tests/binutils/package.lisp - S-0034 section 6 and S-0034-A1 section 2:
;;;; the common test package, the fourteen suite packages and the snapshot
;;;; of the Oracle and Cases packages taken before any other test component
;;;; is loaded.

(defpackage "REVERSE/BINUTILS-TESTS"
  (:use "CL")
  (:import-from "REVERSE/BINUTILS-TESTS/ORACLE"
                "ORACLE-METADATA" "ERROR-VECTORS" "GRAMMAR-VECTORS"
                "CHECK-VECTORS" "PARSED-LIMIT-VECTORS" "PROBE-VECTORS"
                "GOLDEN-VECTORS")
  (:import-from "REVERSE/BINUTILS-TESTS/CASES" "OWNER-CASES")
  (:export
   ;; data and inputs
   "ORACLE-METADATA" "ERROR-VECTORS" "GRAMMAR-VECTORS" "CHECK-VECTORS"
   "PARSED-LIMIT-VECTORS" "PROBE-VECTORS" "GOLDEN-VECTORS" "OWNER-CASES"
   "+FIXTURE-TABLE+" "+PRODUCTION-COMPONENTS+" "READ-FIXTURE"
   "READ-PRODUCTION-SOURCE" "READ-TEST-SOURCE" "READ-CONTRACT"
   "MATERIALIZE-RECIPE" "MATERIALIZE-POSITIONAL" "MATERIALIZE-KEYWORDS"
   "REALIZE" "SET-PATH" "NAMED-ENTRY" "BASE-POSITIONAL" "BASE-KEYWORDS"
   "EXPECTED-ENVELOPE" "SLOT-INDEX" "REPLACE-SLOT" "WITH-KEYWORD-VALUE"
   "WITHOUT-KEYWORD" "MAKE-SPEC"
   ;; calling, comparison and case-diff
   "CALL-ADAPTER" "VALUE=" "DEEP-COPY" "ENVELOPE-DESCRIPTOR"
   "CASE-DESCRIPTOR" "CASE-LABEL" "CHECK-CODE-STRING" "+CHECK-CODES+"
   "ERROR-CASE-SPECS" "GRAMMAR-CASE-SPECS" "CHECK-CASE-SPECS"
   "PROBE-CASE-SPECS" "LIMIT-CASE-SPECS" "GOLDEN-CASE-SPECS"
   "OWNER-CASE-SPECS" "SPEC-ID" "SPEC-DESCRIPTOR" "NOTE-OBSERVED-CODE"
   "OBSERVED-CODES" "+ADAPTER-CODES+"
   ;; acceptance map
   "NOTE-ACCEPTANCE" "ACCEPTANCE-MAP-VIOLATIONS" "+ACCEPTANCE-MAP+"
   "*ACCEPTANCE-LOG*"
   ;; uniqueness
   "MUTABLE-SHARING-VIOLATIONS" "OUTPUT-SHARING-VIOLATIONS"
   ;; tokenizers, static and oracle-policy gates
   "PRODUCTION-TEXT-VIOLATIONS" "PRODUCTION-STATIC-VIOLATIONS"
   "DATA-SOURCE-VIOLATIONS" "ORACLE-POLICY-VIOLATIONS"
   "DATA-PACKAGE-SNAPSHOT-VIOLATIONS" "*DATA-PACKAGE-SNAPSHOT*"
   "OCTETS-FROM-STRING"))

(defpackage "REVERSE/BINUTILS-TESTS/ACCEPTANCE"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/REACHABILITY"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/ORACLE-POLICY-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/ORACLE-POLICY-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/STATIC-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/STATIC-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/CASE-DIFF-RED"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))
(defpackage "REVERSE/BINUTILS-TESTS/CASE-DIFF-GREEN"
  (:use "CL" "ROVE" "REVERSE/BINUTILS-TESTS"))

(in-package "REVERSE/BINUTILS-TESTS")

(defun %data-package-state (package)
  "Present symbols of PACKAGE with their status, home and definition
identities, sorted by name; plus the use and shadowing lists."
  (let ((symbols '()))
    (do-symbols (symbol package)
      (multiple-value-bind (found status) (find-symbol (symbol-name symbol) package)
        (when (and (eq found symbol) (member status '(:internal :external)))
          (push (list :name (symbol-name symbol) :symbol symbol :status status
                      :home (symbol-package symbol)
                      :function (and (fboundp symbol) (fdefinition symbol))
                      :setf-function (let ((name (list 'setf symbol)))
                                       (and (fboundp name) (fdefinition name)))
                      :macro (and (fboundp symbol) (macro-function symbol) t)
                      :boundp (boundp symbol)
                      :compiler-macro (compiler-macro-function symbol))
                symbols))))
    (list :package package
          :use-list (sort (mapcar #'package-name (package-use-list package))
                          #'string<)
          :shadowing (sort (mapcar #'symbol-name
                                   (package-shadowing-symbols package))
                           #'string<)
          :symbols (sort symbols #'string<
                         :key (lambda (entry) (getf entry :name))))))

(defparameter *data-package-snapshot*
  (list (cons "REVERSE/BINUTILS-TESTS/ORACLE"
              (%data-package-state
               (find-package "REVERSE/BINUTILS-TESTS/ORACLE")))
        (cons "REVERSE/BINUTILS-TESTS/CASES"
              (%data-package-state
               (find-package "REVERSE/BINUTILS-TESTS/CASES"))))
  "S-0034-A1 2: Oracle and Cases package state taken by the last form of
package.lisp, before any other test component is loaded.")
