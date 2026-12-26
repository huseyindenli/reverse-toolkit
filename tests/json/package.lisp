;;;; tests/json/package.lisp — reverse/json-tests package'ları ve oracle
;;;; işlev snapshot'ı.
;;;;
;;;; Donmuş biçim: governance/DECISIONS.md S-0014-A3 §2.1. Önce oracle dışındaki
;;;; test package'larının `defpackage` formları, sonra tek `in-package`, son
;;;; form snapshot'tır. `#.` yoktur; seçenekler yalnız `:use`, `:import-from`,
;;;; `:export`, `:shadow` ve `:shadowing-import-from`dur. Oracle package'ını
;;;; `tests/json/oracle.lisp` tanımlar.

(defpackage #:reverse/json-tests
  (:use #:cl)
  (:export
   #:repo-root
   #:scratch-root
   #:scratch-path
   #:scratch-escape
   #:scratch-escape-detail
   #:scratch-dir
   #:scratch-file
   #:scratch-chmod
   #:scratch-symlink
   #:require-non-root
   #:read-scratch-octets
   #:write-scratch-octets
   #:scratch-exists-p
   #:contract-golden-octets
   #:utf8
   #:octets
   #:repeat-string
   #:octets-prefix-p
   #:*observations*
   #:path-kind
   #:cause-form
   #:call-adapter
   #:outcome
   #:error-outcome
   #:*acceptance-log*
   #:note-acceptance
   #:+writer-seams+
   #:writer-seams-original-p
   #:with-writer-fault
   #:emit-file-outcome
   #:golden-header-tree
   #:golden-claim-tree
   #:golden-evidence-tree
   #:golden-run-tree
   #:golden-review-tree
   #:golden-classification-tree
   #:golden-report-tree
   #:tree-get
   #:tree-with
   #:tree-without
   #:tree-plus
   #:tree-octets
   #:header-record
   #:claim-record
   #:evidence-record
   #:run-record
   #:golden-package
   #:golden-model
   #:model-with
   #:classification-with
   #:golden-model-with-classification
   #:*oracle-function-snapshot*
   #:oracle-policy-violations
   #:oracle-policy-kinds
   #:read-oracle-source
   #:+acceptance-map+
   #:acceptance-map-violations
   #:+adapter-codes+
   #:code-coverage-violations
   #:synthetic-complete-observations
   #:oracle-drift-octets
   #:run-fault-seam-f1
   #:+oracle-allowlist+
   #:+oracle-allowlist-text+
   #:+oracle-policy-routes+
   #:+production-forbidden-symbols+
   #:call-counting-aborts
   #:direct-escape-path
   #:escape-parent-path
   #:form-contains-p
   #:form-symbols
   #:golden-review-octets
   #:lexical-escape-path
   #:lexical-premise-p
   #:probe-route-violations
   #:production-source-files
   #:read-source-forms
   #:scratch-escape-signaled-p
   #:symbol-anywhere-p
   #:symlink-parent-premise-p
   #:target-state
   #:value-equal
   #:write-golden-package))

(defpackage #:reverse/json-tests/acceptance
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/reachability
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/acceptance-gate-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/acceptance-gate-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/code-gate-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/code-gate-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-drift-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-drift-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/fault-seam-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/fault-seam-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/scratch-guard-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/scratch-guard-direct-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/scratch-guard-lexical-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/scratch-guard-symlink-parent-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-green
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-qualified-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-lookup-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-coercion-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-reader-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-package-switch-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-closure-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-setf-closure-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-value-closure-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-compiler-macro-closure-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-type-position-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(defpackage #:reverse/json-tests/oracle-policy-function-redefinition-red
  (:use #:cl #:rove #:reverse/json-tests)
  (:import-from #:reverse/json-tests/oracle #:canonical-octets))

(in-package #:reverse/json-tests)

(defparameter *oracle-function-snapshot*
  (let ((package (find-package "REVERSE/JSON-TESTS/ORACLE"))
        (pairs '()))
    (do-symbols (symbol package)
      (when (and (eq (symbol-package symbol) package)
                 (fboundp symbol)
                 (not (assoc symbol pairs :test #'eq)))
        (push (cons symbol (symbol-function symbol)) pairs)))
    pairs)
  "S-0014-A3 §2.1: oracle package'ında evi o package olan ve fboundp olan her
sembol için (sembol . symbol-function) çiftleri; oracle yüklendikten hemen
sonra, başka hiçbir test kodu yüklenmeden alınır.")
