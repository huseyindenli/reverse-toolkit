;;;; tests/tool-evidence/package.lisp - S-0036 sections 5.4 and 6: the common
;;;; test package, the fourteen suite packages and the snapshot of the oracle
;;;; package taken before any other test component is loaded.

(defpackage "REVERSE/TOOL-EVIDENCE-TESTS"
  (:use "CL")
  (:import-from "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE"
                "ORACLE-METADATA" "ADAPTER-INPUTS" "VECTOR-ROWS")
  (:export
   ;; data, inputs and expectations
   "ORACLE-METADATA" "ADAPTER-INPUTS" "VECTOR-ROWS" "+PRODUCTION-COMPONENTS+"
   "READ-PRODUCTION-SOURCE" "READ-ORACLE-SOURCE" "REPO-FILE-PATH"
   "MATERIALIZE-RECIPE" "REALIZE-INPUT" "REALIZE-VALUE" "VECTOR-ROW"
   "ROW-CONTEXT" "ROW-INPUT" "ROW-ADAPTER" "ROW-EXPECTED" "WITH-FIELD"
   "CONTEXT-VALUE" "SET-EXPECTED-FIELD" "OCTETS-FROM-STRING"
   ;; calling, comparison and case-diff
   "CALL-BRIDGE" "CALL-BRIDGE-ARGUMENTS" "CALL-ADAPTER-DIRECT" "VALUE="
   "RECORD-MATCHES-P" "VALUES-DESCRIPTOR" "CASE-DESCRIPTOR"
   "CASE-LABEL" "MAKE-SPEC" "SPEC-ID" "SPEC-ADAPTER" "SPEC-INPUT"
   "SPEC-CONTEXT" "SPEC-EXPECTED" "SPEC-DESCRIPTOR" "+BRIDGE-CODES+"
   "VECTOR-ROW-SPECS" "GREEN-SPECS"
   ;; acceptance map
   "NOTE-ACCEPTANCE" "ACCEPTANCE-MAP-VIOLATIONS" "+ACCEPTANCE-MAP+"
   "*ACCEPTANCE-LOG*"
   ;; uniqueness and properties
   "OUTPUT-ALIAS-P" "GRAPH-OBJECTS" "MUTATION-DESCRIPTOR"
   "INPUT-DESCRIPTOR" "UNIQUENESS-DESCRIPTOR" "AUTHORITY-DESCRIPTOR"
   "CORE-DESCRIPTOR"
   ;; tokenizers, static and oracle-policy gates
   "PRODUCTION-TEXT-VIOLATIONS" "PRODUCTION-STATIC-VIOLATIONS"
   "DATA-SOURCE-VIOLATIONS" "ORACLE-POLICY-VIOLATIONS"
   "DATA-PACKAGE-SNAPSHOT-VIOLATIONS" "*DATA-PACKAGE-SNAPSHOT*"))

(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/REACHABILITY"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-RED"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))
(defpackage "REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-GREEN"
  (:use "CL" "ROVE" "REVERSE/TOOL-EVIDENCE-TESTS"))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS")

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
  (list (cons "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE"
              (%data-package-state
               (find-package "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE"))))
  "S-0036 5.4: oracle package state taken by the last form of package.lisp,
before any other test component is loaded.")
