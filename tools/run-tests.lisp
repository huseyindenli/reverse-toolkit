;;;; tools/run-tests.lisp — REV-MANUAL-CORE-01-S1 temiz-süreç test koşucusu.
;;;;
;;;; Kullanım (herhangi bir dizinden; yollar bu dosyanın konumuna göre çözülür):
;;;;
;;;;   sbcl --non-interactive --no-sysinit --no-userinit \
;;;;        --load tools/run-tests.lisp --end-toplevel-options \
;;;;        --deps-root DIZIN --profile correctness|measurement [--select SEÇİM]
;;;;
;;;; --deps-root zorunludur ve varsayılanı yoktur: kayıtlı release dizinlerini
;;;; içeren dizin (bu makinede Quicklisp `dists/quicklisp/software/`).
;;;; S1 seçimleri: inventory (varsayılan), ROVE-EXIT-RED-001, ROVE-EXIT-GREEN-001,
;;;; POLICY-LEAK-RED-001, POLICY-LEAK-GREEN-001, DEPENDENCY-PATH-RED-001,
;;;; DEPENDENCY-PATH-GREEN-001. S2 seçimleri: S2-INVENTORY ile LABEL-FALLBACK,
;;;; VALIDATOR-DIAGNOSTIC-DROP ve INPUT-MUTATION RED/GREEN çiftleri. S3
;;;; seçimleri: S3-INVENTORY ile MODEL-CONSENSUS-UPGRADE, PROOF-CONTEXT-BYPASS,
;;;; RUN-VERDICT-MISMATCH ve RUN-RECORD-GATE RED/GREEN çiftleri. S4 seçimleri:
;;;; S4-INVENTORY ile MARKDOWN-INJECTION, FABRICATED-CLASSIFICATION ve
;;;; PROVENANCE-DROP RED/GREEN çiftleri. S5 seçimi: S5-INVENTORY (S4 envanteri +
;;;; REVERSE/TESTS/S5; S-0010 K6). S6 seçimleri (REV-SBCL-DATA-ADAPTER-01-S3,
;;;; S-0014 + A1): JSON-INVENTORY, JSON-LOAD-DELTA-001 ve JSON-* RED/GREEN
;;;; dişleri. S8 seçimi: S8-INVENTORY (S5 envanteri + REVERSE/TESTS/S8;
;;;; S-0022). Deney C seçimi: EXPERIMENT-C-001
;;;; (REVERSE/TESTS/EXPERIMENT-C; S-0023 + A1). RED seçimleri yalnız bu
;;;; argümanla etkinleşir.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0005 B + S-0005-A1 + S-0005-A2.
;;;; - Quicklisp yüklenmez, `ql:` çağrılmaz, ağ kullanılmaz.
;;;; - ASDF source registry yalnız repo, prob dizini ve kayıtlı exact release
;;;;   dizinlerinden; output translations yalnız build/fasl/<profile>/ altına.
;;;; - stdout'ta kanıt olan satırlar yalnız `REV-AUX/1` ve `REV-RUN/1`'dir;
;;;;   süreç başına tam bir `REV-RUN/1` makbuzu en son basılır.
;;;; - Koşucu izlenen dosyaları değiştirmez.

(require :asdf)

(defpackage #:reverse-runner
  (:use #:cl))

(in-package #:reverse-runner)

;;; ------------------------------------------------------------------
;;; Sabitler

(defparameter *failure-precedence*
  '("bad-arguments" "dirty-worktree" "git-unavailable" "load-failed"
    "dependency-path-violation" "policy-probe-failed" "tests-failed")
  "Kapalı S1 failure-code kümesi; birden çok kusurda ilk gelen seçilir.")

(defparameter *inventory-suites*
  '("REVERSE/TESTS/EXPERIMENT-A" "REVERSE/TESTS/ROVE-EXIT-GREEN"))

(defparameter *s2-inventory-suites*
  (append *inventory-suites*
          '("REVERSE/TESTS/S2"
            "REVERSE/TESTS/S2-LABEL-FALLBACK-GREEN"
            "REVERSE/TESTS/S2-VALIDATOR-DROP-GREEN"
            "REVERSE/TESTS/S2-INPUT-MUTATION-GREEN")))

(defparameter *s3-inventory-suites*
  (append *s2-inventory-suites*
          '("REVERSE/TESTS/S3"
            "REVERSE/TESTS/S3-MODEL-CONSENSUS-GREEN"
            "REVERSE/TESTS/S3-PROOF-CONTEXT-BYPASS-GREEN"
            "REVERSE/TESTS/S3-RUN-VERDICT-MISMATCH-GREEN"
            "REVERSE/TESTS/S3-RUN-RECORD-GATE-GREEN")))

(defparameter *s4-inventory-suites*
  (append *s3-inventory-suites*
          '("REVERSE/TESTS/S4"
            "REVERSE/TESTS/S4-MARKDOWN-INJECTION-GREEN"
            "REVERSE/TESTS/S4-FABRICATED-CLASSIFICATION-GREEN"
            "REVERSE/TESTS/S4-PROVENANCE-DROP-GREEN")))

(defparameter *s5-inventory-suites*
  (append *s4-inventory-suites* '("REVERSE/TESTS/S5")))

(defparameter *s6-inventory-suites*
  (append *s5-inventory-suites*
          '("REVERSE/JSON-TESTS/ACCEPTANCE"
            "REVERSE/JSON-TESTS/ACCEPTANCE-GATE-GREEN"
            "REVERSE/JSON-TESTS/CODE-GATE-GREEN"
            "REVERSE/JSON-TESTS/ORACLE-DRIFT-GREEN"
            "REVERSE/JSON-TESTS/ORACLE-POLICY-GREEN"
            "REVERSE/JSON-TESTS/SCRATCH-GUARD-GREEN"
            "REVERSE/JSON-TESTS/FAULT-SEAM-GREEN"
            "REVERSE/JSON-TESTS/REACHABILITY"))
  "Son suite, aynı süreçte çalışan kabul testlerinin erişilebilirlik kapısıdır.")

(defparameter *s7-inventory-suites*
  '("REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE"
    "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-GREEN"
    "REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-GREEN"
    "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-GREEN"
    "REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-GREEN"
    "REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-GREEN"
    "REVERSE/SBCL-TRACE-TESTS/REACHABILITY"))

(defparameter *s8-inventory-suites*
  (append *s5-inventory-suites* '("REVERSE/TESTS/S8"))
  "S-0022: S5 envanteri + B15 gözlem karşılaştırma/test özeti suite'i.")

(defparameter *experiment-c-suites*
  '("REVERSE/TESTS/EXPERIMENT-C")
  "S-0023-A1: yalnız sentetik Deney C suite'i.")

(defparameter *s10-inventory-suites*
  '("REVERSE/BINUTILS-TESTS/ACCEPTANCE"
    "REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-GREEN"
    "REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-GREEN"
    "REVERSE/BINUTILS-TESTS/ORACLE-POLICY-GREEN"
    "REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-GREEN"
    "REVERSE/BINUTILS-TESTS/STATIC-GATE-GREEN"
    "REVERSE/BINUTILS-TESTS/CASE-DIFF-GREEN"
    "REVERSE/BINUTILS-TESTS/REACHABILITY")
  "S-0034 §9: ACCEPTANCE, altı GREEN suite ve son olarak REACHABILITY.")

(defparameter *s11-inventory-suites*
  '("REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE"
    "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-GREEN"
    "REVERSE/TOOL-EVIDENCE-TESTS/REACHABILITY")
  "S-0036 §9: ACCEPTANCE, altı GREEN suite ve son olarak REACHABILITY.")

(defparameter *selections*
  `(("inventory"                 :phase "s1" :suites ,*inventory-suites*)
    ("ROVE-EXIT-RED-001"         :phase "s1" :suites ("REVERSE/TESTS/ROVE-EXIT-RED"))
    ("ROVE-EXIT-GREEN-001"       :phase "s1" :suites ("REVERSE/TESTS/ROVE-EXIT-GREEN"))
    ("POLICY-LEAK-RED-001"       :phase "s1" :suites ,*inventory-suites* :mutant :policy-leak)
    ("POLICY-LEAK-GREEN-001"     :phase "s1" :suites ,*inventory-suites*)
    ("DEPENDENCY-PATH-RED-001"   :phase "s1" :suites ,*inventory-suites* :mutant :dependency-path)
    ("DEPENDENCY-PATH-GREEN-001" :phase "s1" :suites ,*inventory-suites*)
    ("S2-INVENTORY" :phase "s2" :suites ,*s2-inventory-suites*)
    ("LABEL-FALLBACK-RED-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-LABEL-FALLBACK-RED"))
    ("LABEL-FALLBACK-GREEN-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-LABEL-FALLBACK-GREEN"))
    ("VALIDATOR-DIAGNOSTIC-DROP-RED-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-VALIDATOR-DROP-RED"))
    ("VALIDATOR-DIAGNOSTIC-DROP-GREEN-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-VALIDATOR-DROP-GREEN"))
    ("INPUT-MUTATION-RED-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-INPUT-MUTATION-RED"))
    ("INPUT-MUTATION-GREEN-001" :phase "s2"
     :suites ("REVERSE/TESTS/S2-INPUT-MUTATION-GREEN"))
    ("S3-INVENTORY" :phase "s3" :suites ,*s3-inventory-suites*)
    ("MODEL-CONSENSUS-UPGRADE-RED-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-MODEL-CONSENSUS-RED"))
    ("MODEL-CONSENSUS-UPGRADE-GREEN-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-MODEL-CONSENSUS-GREEN"))
    ("PROOF-CONTEXT-BYPASS-RED-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-PROOF-CONTEXT-BYPASS-RED"))
    ("PROOF-CONTEXT-BYPASS-GREEN-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-PROOF-CONTEXT-BYPASS-GREEN"))
    ("RUN-VERDICT-MISMATCH-RED-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-RUN-VERDICT-MISMATCH-RED"))
    ("RUN-VERDICT-MISMATCH-GREEN-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-RUN-VERDICT-MISMATCH-GREEN"))
    ("RUN-RECORD-GATE-RED-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-RUN-RECORD-GATE-RED"))
    ("RUN-RECORD-GATE-GREEN-001" :phase "s3"
     :suites ("REVERSE/TESTS/S3-RUN-RECORD-GATE-GREEN"))
    ("S4-INVENTORY" :phase "s4" :suites ,*s4-inventory-suites*)
    ("MARKDOWN-INJECTION-RED-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-MARKDOWN-INJECTION-RED"))
    ("MARKDOWN-INJECTION-GREEN-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-MARKDOWN-INJECTION-GREEN"))
    ("FABRICATED-CLASSIFICATION-RED-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-FABRICATED-CLASSIFICATION-RED"))
    ("FABRICATED-CLASSIFICATION-GREEN-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-FABRICATED-CLASSIFICATION-GREEN"))
    ("PROVENANCE-DROP-RED-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-PROVENANCE-DROP-RED"))
    ("PROVENANCE-DROP-GREEN-001" :phase "s4"
     :suites ("REVERSE/TESTS/S4-PROVENANCE-DROP-GREEN"))
    ("S5-INVENTORY" :phase "s5" :suites ,*s5-inventory-suites*)
    ("S8-INVENTORY" :phase "s8" :suites ,*s8-inventory-suites*)
    ("EXPERIMENT-C-001" :phase "s9" :suites ,*experiment-c-suites*)
    ("JSON-INVENTORY" :phase "s6" :json t :suites ,*s6-inventory-suites*)
    ("JSON-LOAD-DELTA-001" :phase "s6" :mode :load-delta :suites ())
    ("JSON-LOAD-DELTA-SYSTEM-RED-001" :phase "s6" :mode :load-delta :suites ()
     :mutant :load-delta-system-drift)
    ("JSON-LOAD-DELTA-PACKAGE-RED-001" :phase "s6" :mode :load-delta :suites ()
     :mutant :load-delta-package-drift)
    ("JSON-LOAD-DELTA-FEATURE-RED-001" :phase "s6" :mode :load-delta :suites ()
     :mutant :load-delta-feature-drift)
    ("JSON-DEPENDENCY-PERMISSION-RED-001" :phase "s6" :json t
     :suites ,*s6-inventory-suites* :mutant :dependency-permission)
    ("JSON-DEPENDENCY-PERMISSION-GREEN-001" :phase "s6" :json t
     :suites ,*s6-inventory-suites*)
    ("JSON-ACCEPTANCE-GATE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ACCEPTANCE-GATE-RED"))
    ("JSON-ACCEPTANCE-GATE-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ACCEPTANCE-GATE-GREEN"))
    ("JSON-CODE-GATE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/CODE-GATE-RED"))
    ("JSON-CODE-GATE-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/CODE-GATE-GREEN"))
    ("JSON-ORACLE-DRIFT-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-DRIFT-RED"))
    ("JSON-ORACLE-DRIFT-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-DRIFT-GREEN"))
    ("JSON-ORACLE-POLICY-QUALIFIED-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-QUALIFIED-RED"))
    ("JSON-ORACLE-POLICY-LOOKUP-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-LOOKUP-RED"))
    ("JSON-ORACLE-POLICY-COERCION-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-COERCION-RED"))
    ("JSON-ORACLE-POLICY-READER-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-READER-RED"))
    ("JSON-ORACLE-POLICY-PACKAGE-SWITCH-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-PACKAGE-SWITCH-RED"))
    ("JSON-ORACLE-POLICY-CLOSURE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-CLOSURE-RED"))
    ("JSON-ORACLE-POLICY-SETF-CLOSURE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-SETF-CLOSURE-RED"))
    ("JSON-ORACLE-POLICY-VALUE-CLOSURE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-VALUE-CLOSURE-RED"))
    ("JSON-ORACLE-POLICY-COMPILER-MACRO-CLOSURE-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-COMPILER-MACRO-CLOSURE-RED"))
    ("JSON-ORACLE-POLICY-TYPE-POSITION-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-TYPE-POSITION-RED"))
    ("JSON-ORACLE-POLICY-FUNCTION-REDEFINITION-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-FUNCTION-REDEFINITION-RED"))
    ("JSON-ORACLE-POLICY-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/ORACLE-POLICY-GREEN"))
    ("JSON-SCRATCH-GUARD-DIRECT-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/SCRATCH-GUARD-DIRECT-RED"))
    ("JSON-SCRATCH-GUARD-LEXICAL-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/SCRATCH-GUARD-LEXICAL-RED"))
    ("JSON-SCRATCH-GUARD-SYMLINK-PARENT-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/SCRATCH-GUARD-SYMLINK-PARENT-RED"))
    ("JSON-SCRATCH-GUARD-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/SCRATCH-GUARD-GREEN"))
    ("JSON-FAULT-SEAM-RED-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/FAULT-SEAM-RED"))
    ("JSON-FAULT-SEAM-GREEN-001" :phase "s6" :json t
     :suites ("REVERSE/JSON-TESTS/FAULT-SEAM-GREEN"))
    ("TRACE-INVENTORY" :phase "s7" :json t :trace t :suites ,*s7-inventory-suites*)
    ("TRACE-ACCEPTANCE-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE"
              "REVERSE/SBCL-TRACE-TESTS/REACHABILITY"))
    ("TRACE-LOAD-DELTA-001" :phase "s7" :mode :trace-load-delta :suites ())
    ("TRACE-LOAD-DELTA-SYSTEM-RED-001" :phase "s7" :mode :trace-load-delta
     :suites () :mutant :trace-load-delta-system-drift)
    ("TRACE-LOAD-DELTA-PACKAGE-RED-001" :phase "s7" :mode :trace-load-delta
     :suites () :mutant :trace-load-delta-package-drift)
    ("TRACE-LOAD-DELTA-FEATURE-RED-001" :phase "s7" :mode :trace-load-delta
     :suites () :mutant :trace-load-delta-feature-drift)
    ("TRACE-ACCEPTANCE-GATE-RED-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-RED"))
    ("TRACE-ACCEPTANCE-GATE-GREEN-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-GREEN"))
    ("TRACE-FIXTURE-DRIFT-RED-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-RED"))
    ("TRACE-FIXTURE-DRIFT-GREEN-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-GREEN"))
    ("TRACE-ORACLE-POLICY-RED-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-RED"))
    ("TRACE-ORACLE-POLICY-GREEN-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-GREEN"))
    ("TRACE-UNIQUENESS-GATE-RED-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-RED"))
    ("TRACE-UNIQUENESS-GATE-GREEN-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-GREEN"))
    ("TRACE-STATIC-GATE-RED-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-RED"))
    ("TRACE-STATIC-GATE-GREEN-001" :phase "s7" :trace t
     :suites ("REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-GREEN"))
    ("BINUTILS-INVENTORY" :phase "s10" :binutils t :suites ,*s10-inventory-suites*)
    ("BINUTILS-ACCEPTANCE-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/ACCEPTANCE"
              "REVERSE/BINUTILS-TESTS/REACHABILITY"))
    ("BINUTILS-LOAD-DELTA-001" :phase "s10" :mode :binutils-load-delta :suites ())
    ("BINUTILS-LOAD-DELTA-SYSTEM-RED-001" :phase "s10" :mode :binutils-load-delta
     :suites () :mutant :binutils-load-delta-system-drift)
    ("BINUTILS-LOAD-DELTA-PACKAGE-RED-001" :phase "s10" :mode :binutils-load-delta
     :suites () :mutant :binutils-load-delta-package-drift)
    ("BINUTILS-LOAD-DELTA-FEATURE-RED-001" :phase "s10" :mode :binutils-load-delta
     :suites () :mutant :binutils-load-delta-feature-drift)
    ("BINUTILS-ACCEPTANCE-GATE-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-RED"))
    ("BINUTILS-ACCEPTANCE-GATE-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-GREEN"))
    ("BINUTILS-FIXTURE-DRIFT-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-RED"))
    ("BINUTILS-FIXTURE-DRIFT-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-GREEN"))
    ("BINUTILS-ORACLE-POLICY-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/ORACLE-POLICY-RED"))
    ("BINUTILS-ORACLE-POLICY-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/ORACLE-POLICY-GREEN"))
    ("BINUTILS-UNIQUENESS-GATE-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-RED"))
    ("BINUTILS-UNIQUENESS-GATE-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-GREEN"))
    ("BINUTILS-STATIC-GATE-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/STATIC-GATE-RED"))
    ("BINUTILS-STATIC-GATE-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/STATIC-GATE-GREEN"))
    ("BINUTILS-CASE-DIFF-RED-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/CASE-DIFF-RED"))
    ("BINUTILS-CASE-DIFF-GREEN-001" :phase "s10" :binutils t
     :suites ("REVERSE/BINUTILS-TESTS/CASE-DIFF-GREEN"))
    ("TOOL-EVIDENCE-INVENTORY" :phase "s11" :tool-evidence t
     :suites ,*s11-inventory-suites*)
    ("TOOL-EVIDENCE-ACCEPTANCE-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE"
              "REVERSE/TOOL-EVIDENCE-TESTS/REACHABILITY"))
    ("TOOL-EVIDENCE-LOAD-DELTA-001" :phase "s11" :mode :tool-evidence-load-delta
     :suites ())
    ("TOOL-EVIDENCE-LOAD-DELTA-SYSTEM-RED-001" :phase "s11"
     :mode :tool-evidence-load-delta :suites ()
     :mutant :tool-evidence-load-delta-system-drift)
    ("TOOL-EVIDENCE-LOAD-DELTA-PACKAGE-RED-001" :phase "s11"
     :mode :tool-evidence-load-delta :suites ()
     :mutant :tool-evidence-load-delta-package-drift)
    ("TOOL-EVIDENCE-LOAD-DELTA-FEATURE-RED-001" :phase "s11"
     :mode :tool-evidence-load-delta :suites ()
     :mutant :tool-evidence-load-delta-feature-drift)
    ("TOOL-EVIDENCE-ACCEPTANCE-GATE-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-RED"))
    ("TOOL-EVIDENCE-ACCEPTANCE-GATE-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-GREEN"))
    ("TOOL-EVIDENCE-ORACLE-DRIFT-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-RED"))
    ("TOOL-EVIDENCE-ORACLE-DRIFT-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-GREEN"))
    ("TOOL-EVIDENCE-ORACLE-POLICY-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-RED"))
    ("TOOL-EVIDENCE-ORACLE-POLICY-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-GREEN"))
    ("TOOL-EVIDENCE-UNIQUENESS-GATE-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-RED"))
    ("TOOL-EVIDENCE-UNIQUENESS-GATE-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-GREEN"))
    ("TOOL-EVIDENCE-STATIC-GATE-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-RED"))
    ("TOOL-EVIDENCE-STATIC-GATE-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-GREEN"))
    ("TOOL-EVIDENCE-CASE-DIFF-RED-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-RED"))
    ("TOOL-EVIDENCE-CASE-DIFF-GREEN-001" :phase "s11" :tool-evidence t
     :suites ("REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-GREEN")))
  "Seçim adı -> koşulacak Rove suite paketleri ve varsa diş mutantı.")

(defparameter *profiles*
  '(("correctness" :correctness (("speed" 1) ("safety" 3) ("debug" 3)))
    ("measurement" :measurement (("speed" 3) ("safety" 2) ("debug" 1))))
  "Profil adı -> anahtar ve contracts/MANUAL-CORE.md §10 nitelik değerleri.")

(defparameter *deps-record* "tools/deps-s1.sexp")
(defparameter *tooth-record* "tools/deps-s1-tooth-dissect-old.sexp")
(defparameter *permission-tooth-record* "tools/deps-s6-tooth-shasht-unpermitted.sexp")
(defparameter *load-delta-record* "tools/json-load-delta-v1.sexp")
(defparameter *trace-load-delta-record* "tools/sbcl-trace-load-delta-v1.sexp")
(defparameter *binutils-load-delta-record* "tools/binutils-load-delta-v1.sexp")
(defparameter *tool-evidence-load-delta-record* "tools/tool-evidence-load-delta-v1.sexp")

;;; ------------------------------------------------------------------
;;; Koşum durumu

(defvar *failures* '()
  "Tespit edilen failure-code'lar.")

(defvar *stage* :args
  "Beklenmeyen bir hatanın hangi failure-code'a eşleneceğini belirler.")

(defparameter *stage-failure*
  '((:args . "bad-arguments") (:git . "git-unavailable") (:load . "load-failed")
    (:deps . "dependency-path-violation") (:policy . "policy-probe-failed")
    (:tests . "tests-failed")))

(defun note-failure (code)
  (assert (member code *failure-precedence* :test #'string=))
  (pushnew code *failures* :test #'string=))

(defun final-failure ()
  (find-if (lambda (code) (member code *failures* :test #'string=))
           *failure-precedence*))

(defun exit-code-for (failure)
  (cond ((null failure) 0)
        ((string= failure "bad-arguments") 2)
        (t 1)))

;;; ------------------------------------------------------------------
;;; Makbuz dilbilgisi (S-0005-A1 F3)

(defun escape-value (string)
  "UTF-8 baytlarından [A-Za-z0-9._/:+=,@-] dışındakileri %HH yapar."
  (with-output-to-string (out)
    (loop for byte across (sb-ext:string-to-octets string :external-format :utf-8)
          for char = (code-char byte)
          do (if (and (< byte 128)
                      (or (alphanumericp char) (find char "._/:+=,@-")))
                 (write-char char out)
                 (format out "%~2,'0X" byte)))))

(defun emit-aux (key value)
  (format *standard-output* "~&REV-AUX/1~C~A~C~A~%" #\Tab key #\Tab value))

(defun composite (&rest pairs)
  "Anahtar=değer çiftlerini `;` ile birleştirir; değerler kaçışlıdır, `;`
kaçış kümesinde olmadığından ayırıcı tek anlamlıdır."
  (format nil "~{~A~^;~}"
          (loop for (k v) on pairs by #'cddr
                collect (format nil "~A=~A" k (escape-value (or v "not-applicable"))))))

;;; ------------------------------------------------------------------
;;; Politika (SBCL-iç API; S-0005-A2 olgu 5)

(defun policy-snapshot ()
  (let ((var (find-symbol "*POLICY*" "SB-C"))
        (fn (find-symbol "POLICY-TO-DECL-SPEC" "SB-C")))
    (unless (and var fn (boundp var) (fboundp fn))
      (error "SBCL politika iç API'si bulunamadı."))
    (sort (mapcar (lambda (entry)
                    (list (string-downcase (symbol-name (first entry)))
                          (second entry)))
                  (funcall fn (symbol-value var)))
          #'string< :key #'first)))

(defun policy-string (policy)
  (format nil "~{~A~^,~}"
          (mapcar (lambda (entry) (format nil "~A:~D" (first entry) (second entry)))
                  policy)))

(defun policy-quality (policy name)
  (second (assoc name policy :test #'string=)))

;;; ------------------------------------------------------------------
;;; Yardımcılar

(defun repo-root ()
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-directory-pathname *load-truename*)))

(defun git (root &rest args)
  "git'i kabuk olmadan çalıştırır; (values çıktı çıkış-kodu) ya da hata/bulunamazsa
(values nil nil)."
  (handler-case
      (multiple-value-bind (out err code)
          (uiop:run-program (list* "git" "-C" (namestring root) args)
                            :output :string :error-output :string
                            :ignore-error-status t)
        (declare (ignore err))
        (values (string-right-trim '(#\Newline #\Return) out) code))
    (error () (values nil nil))))

(defun clean-status-p (status)
  "`git status --porcelain -z --untracked-files=all --ignored` çıktısında
yalnız `build/` altındaki ignored girdiler varsa T. İzlenen değişiklik,
izlenmeyen dosya veya `build/` dışındaki ignored dosya (ör. kaynak yanında
bayat FASL) ağacı kirli yapar."
  (every (lambda (entry)
           (and (> (length entry) 9) (string= "!! build/" entry :end2 9)))
         (remove "" (uiop:split-string status :separator (string (code-char 0)))
                 :test #'string=)))

(defun hex40-p (string)
  (and (stringp string) (= (length string) 40)
       (every (lambda (c) (find c "0123456789abcdef")) string)))

(defun git-failure (operation)
  (format *error-output* "~&reverse-runner: git işlemi başarısız veya biçimsiz: ~A~%"
          operation)
  (note-failure "git-unavailable"))

(defun stamps-complete-p (receipt)
  "Makbuzun git damgaları zorunlu biçimdeyse T: `exact-commit` 40-hex,
`input-version` `deps:` + 40-hex."
  (let ((commit (getf receipt :exact-commit))
        (input (getf receipt :input-version)))
    (and (hex40-p commit)
         (stringp input) (= (length input) 45)
         (string= "deps:" input :end2 5)
         (hex40-p (subseq input 5)))))

(defun read-record (root relative)
  (with-open-file (in (uiop:subpathname root relative) :external-format :utf-8)
    (with-standard-io-syntax
      (let ((*read-eval* nil))
        (read in)))))

(defun under-directory-p (path directory)
  (let ((p (and path (ignore-errors (namestring (truename path)))))
        (d (and directory (ignore-errors (namestring (truename directory))))))
    (and p d (>= (length p) (length d)) (string= d p :end2 (length d)))))

(defun utc-stamp ()
  (multiple-value-bind (s mi h d mo y) (decode-universal-time (get-universal-time) 0)
    (format nil "~4,'0D~2,'0D~2,'0DT~2,'0D~2,'0D~2,'0DZ" y mo d h mi s)))

(defun user-arguments ()
  "SBCL 2.6.3, `--end-toplevel-options`'tan sonraki kullanıcı argümanlarını
`*posix-argv*`'de program adından sonra bırakır; runtime ve toplevel
seçenekleri ile işaretin kendisi listede yoktur (runtime doğrulandı)."
  (rest sb-ext:*posix-argv*))

(defun parse-arguments ()
  "Plist döndürür ya da bozuk argümanda NIL."
  (let ((args (user-arguments))
        (flags '(("--deps-root" . :deps-root) ("--profile" . :profile)
                 ("--select" . :select)))
        (result '()))
    (loop while args
          do (let* ((flag (pop args))
                    (value (pop args))
                    (key (cdr (assoc flag flags :test #'string=))))
               ;; Bilinmeyen bayrak, eksik değer veya tekrar eden bayrak.
               (when (or (null key) (null value) (getf result key))
                 (return-from parse-arguments nil))
               (setf (getf result key) value)))
    (unless (getf result :select)
      (setf (getf result :select) "inventory"))
    result))

(defun usage ()
  (format *error-output* "~&Kullanım: sbcl --non-interactive --no-sysinit --no-userinit ~
--load tools/run-tests.lisp --end-toplevel-options --deps-root DIZIN ~
--profile correctness|measurement [--select SEÇİM]~%Seçimler: ~{~A~^, ~}~%"
          (mapcar #'first *selections*)))

;;; ------------------------------------------------------------------
;;; Bağımlılık provenance sınıfları (S-0005-A1 F2 + A2)

(defun contrib-file (name)
  (let ((file (if (string= name "uiop") "contrib/uiop.fasl" "contrib/asdf.fasl")))
    (ignore-errors (truename (merge-pathnames file (sb-int:sbcl-homedir-pathname))))))

(defun system-path (system)
  (or (asdf:system-source-directory system)
      (asdf:component-pathname system)))

(defun classify-systems (root deps-root record)
  "Her yüklü sistemi tam bir sınıfa atar, REV-AUX/1 satırlarını basar ve
violation varsa T döndürür."
  (let* ((project (getf record :project))
         (toolchain (getf record :toolchain))
         (allowed (mapcar (lambda (r) (uiop:subpathname deps-root (concatenate 'string r "/")))
                          (getf record :releases)))
         (forbidden (mapcar (lambda (r) (uiop:subpathname deps-root (concatenate 'string r "/")))
                            (getf record :forbidden)))
         (violation nil)
         (used-dirs '()))
    (dolist (name (sort (copy-list (asdf:already-loaded-systems)) #'string<))
      (let* ((system (asdf:find-system name nil))
             (version (and system (asdf:component-version system)))
             (path (and system (system-path system)))
             (class nil)
             (shown-path (and path (ignore-errors (namestring (truename path))))))
        (cond ((member name project :test #'string=)
               (when (under-directory-p path root)
                 (setf class "project")))
              ((member name toolchain :test #'string=)
               (let ((file (contrib-file name)))
                 (when (and (null path) file (equal version (asdf:asdf-version)))
                   (setf class "toolchain"
                         shown-path (namestring file)))))
              (t
               (let ((dir (find-if (lambda (d) (under-directory-p path d)) allowed)))
                 (when (and dir (notany (lambda (d) (under-directory-p path d)) forbidden))
                   (pushnew dir used-dirs :test #'equal)
                   (setf class "external")))))
        (unless class
          (setf violation t class "violation"))
        (emit-aux "system" (composite "name" name "class" class
                                      "version" version "path" shown-path))))
    (dolist (release (getf record :releases))
      (unless (member (uiop:subpathname deps-root (concatenate 'string release "/"))
                      used-dirs :test #'equal)
        (emit-aux "unloaded-recorded-dir" (escape-value release))))
    violation))

;;; ------------------------------------------------------------------
;;; JSON adaptör bağımlılık dişleri ve yükleme deltası (S-0014 + A1)

(defun omit-releases (record omitted)
  "RECORD'un izin listesinden OMITTED release'lerini çıkaran kopya. Source
registry değişmez; yalnız classify-systems izni daralır."
  (let ((copy (copy-list record)))
    (setf (getf copy :releases)
          (remove-if (lambda (release) (member release omitted :test #'string=))
                     (getf record :releases)))
    copy))

(defun add-project-system (record name)
  "RECORD'un :project listesine NAME eklenmiş kopyası (S-0014-A2 G2). Kayıt
dosyası değişmez; yalnız JSON-LOAD-DELTA-SYSTEM-RED-001 dişinin boş sistemi
provenance'ta proje sistemi sayılır ve RED yalnız systems dalından gelir."
  (let ((copy (copy-list record)))
    (setf (getf copy :project) (append (getf record :project) (list name)))
    copy))

(defun load-snapshot ()
  (list :packages (sort (mapcar #'package-name (list-all-packages)) #'string<)
        :features (sort (mapcar #'symbol-name (remove-if-not #'symbolp *features*))
                        #'string<)
        :systems (sort (copy-list (asdf:already-loaded-systems)) #'string<)))

(defun added-names (after before)
  (sort (set-difference after before :test #'string=) #'string<))

(defun load-delta-matches-p (before after expected)
  "Yüklü sistemleri ve eklenen package/feature adlarını REV-AUX/1 ile basar.
Uyuşmayan her dal için ayrı bir `load-delta-mismatch` satırı basar; üç dal da
beklenen kayıtla exact eşitse T."
  (let ((branches
          (list (list "systems" (getf after :systems) (getf expected :systems))
                (list "packages-added"
                      (added-names (getf after :packages) (getf before :packages))
                      (getf expected :packages-added))
                (list "features-added"
                      (added-names (getf after :features) (getf before :features))
                      (getf expected :features-added))))
        (matches t))
    (dolist (branch branches)
      (emit-aux (format nil "load-delta-~A" (first branch))
                (escape-value (format nil "~{~A~^,~}" (second branch)))))
    (dolist (branch branches)
      (unless (equal (second branch) (third branch))
        (emit-aux "load-delta-mismatch" (first branch))
        (setf matches nil)))
    matches))

(defun run-load-delta (root deps-root record profile-key mutant)
  "JSON-LOAD-DELTA seçimleri: Rove ve test sistemleri yüklenmez; yalnız
`reverse` ve `reverse/json` yüklenir ve delta exact kayıtla karşılaştırılır.
Delta veya provenance kusuru `dependency-path-violation`dır."
  (let ((expected (read-record root *load-delta-record*))
        (before (load-snapshot))
        (matches nil))
    (unless (equal (getf expected :format) "reverse-json-load-delta/1")
      (error "Yükleme deltası kaydı biçimi tanınmadı."))
    (handler-case
        (progn
          (asdf:find-system "reverse")
          (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                profile-key)
          (asdf:load-system "reverse/json" :force '("reverse" "reverse/json"))
          ;; JSON-LOAD-DELTA-*-RED-001: her diş yalnız kendi dalında sapma
          ;; üretir; package ve feature eklemeyen boş sistem, sistem eklemeyen
          ;; boş package, sistem/package eklemeyen feature.
          (case mutant
            (:load-delta-system-drift
             ;; S-0014-A4 J4: kaynak dosyası yoktur, koşucu sistem tanımı
             ;; olarak yeniden yüklenmez; dizin repo `tools/`'udur (A2 §3.1).
             (eval `(asdf:defsystem "reverse-json-delta-tooth"
                      :source-file nil :pathname ,(uiop:subpathname root "tools/")))
             (asdf:load-system "reverse-json-delta-tooth"))
            (:load-delta-package-drift
             (make-package "REVERSE-JSON-DELTA-TOOTH" :use '()))
            (:load-delta-feature-drift
             (pushnew :reverse-json-delta-tooth *features*)))
          (setf matches (load-delta-matches-p before (load-snapshot) expected)))
      (serious-condition (c)
        (format *error-output* "~&reverse-runner: yükleme hatası: ~A~%" c)
        (note-failure "load-failed")))
    (setf *stage* :deps)
    (when (or (classify-systems root deps-root
                                (if (eq mutant :load-delta-system-drift)
                                    (add-project-system record "reverse-json-delta-tooth")
                                    record))
              (not matches))
      (note-failure "dependency-path-violation"))))

(defun run-trace-load-delta (root deps-root record profile-key mutant)
  "SBCL trace adaptörünün sistem/package/feature yükleme deltası."
  (let ((expected (read-record root *trace-load-delta-record*))
        (before (load-snapshot))
        (matches nil))
    (unless (equal (getf expected :format) "reverse-sbcl-trace-load-delta/1")
      (error "Trace yükleme deltası kaydı biçimi tanınmadı."))
    (handler-case
        (progn
          (asdf:find-system "reverse")
          (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                profile-key)
          (asdf:load-system "reverse/sbcl-trace"
                            :force '("reverse/sbcl-trace"))
          (case mutant
            (:trace-load-delta-system-drift
             (eval `(asdf:defsystem "reverse-sbcl-trace-delta-tooth"
                      :source-file nil :pathname ,(uiop:subpathname root "tools/")))
             (asdf:load-system "reverse-sbcl-trace-delta-tooth"))
            (:trace-load-delta-package-drift
             (make-package "REVERSE-SBCL-TRACE-DELTA-TOOTH" :use '()))
            (:trace-load-delta-feature-drift
             (pushnew :reverse-sbcl-trace-delta-tooth *features*)))
          (setf matches (load-delta-matches-p before (load-snapshot) expected)))
      (serious-condition (condition)
        (format *error-output* "~&reverse-runner: yükleme hatası: ~A~%" condition)
        (note-failure "load-failed")))
    (setf *stage* :deps)
    (when (or (classify-systems
               root deps-root
               (if (eq mutant :trace-load-delta-system-drift)
                   (add-project-system record "reverse-sbcl-trace-delta-tooth")
                   record))
              (not matches))
      (note-failure "dependency-path-violation"))))

(defun run-binutils-load-delta (root deps-root record profile-key mutant)
  "Binutils adaptörünün sistem/package/feature yükleme deltası (S-0034 §4.4)."
  (let ((expected (read-record root *binutils-load-delta-record*))
        (before (load-snapshot))
        (matches nil))
    (unless (equal (getf expected :format) "reverse-binutils-load-delta/1")
      (error "Binutils yükleme deltası kaydı biçimi tanınmadı."))
    (handler-case
        (progn
          (asdf:find-system "reverse")
          (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                profile-key)
          (asdf:load-system "reverse/binutils"
                            :force '("reverse/binutils"))
          (case mutant
            (:binutils-load-delta-system-drift
             (eval `(asdf:defsystem "reverse-binutils-delta-tooth"
                      :source-file nil :pathname ,(uiop:subpathname root "tools/")))
             (asdf:load-system "reverse-binutils-delta-tooth"))
            (:binutils-load-delta-package-drift
             (make-package "REVERSE-BINUTILS-DELTA-TOOTH" :use '()))
            (:binutils-load-delta-feature-drift
             (pushnew :reverse-binutils-delta-tooth *features*)))
          (setf matches (load-delta-matches-p before (load-snapshot) expected)))
      (serious-condition (condition)
        (format *error-output* "~&reverse-runner: yükleme hatası: ~A~%" condition)
        (note-failure "load-failed")))
    (setf *stage* :deps)
    (when (or (classify-systems
               root deps-root
               (if (eq mutant :binutils-load-delta-system-drift)
                   (add-project-system record "reverse-binutils-delta-tooth")
                   record))
              (not matches))
      (note-failure "dependency-path-violation"))))

;;; ------------------------------------------------------------------
;;; Tool-evidence köprüsü yükleme deltası (S-0036 §4.4)

(defun run-tool-evidence-load-delta (root deps-root record profile-key mutant)
  "Tool-evidence köprüsünün sistem/package/feature yükleme deltası (S-0036 §4.4)."
  (let ((expected (read-record root *tool-evidence-load-delta-record*))
        (before (load-snapshot))
        (matches nil))
    (unless (equal (getf expected :format) "reverse-tool-evidence-load-delta/1")
      (error "Tool-evidence yükleme deltası kaydı biçimi tanınmadı."))
    (handler-case
        (progn
          (asdf:find-system "reverse")
          (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                profile-key)
          (asdf:load-system "reverse/tool-evidence"
                            :force '("reverse" "reverse/sbcl-trace" "reverse/binutils"
                                     "reverse/tool-evidence"))
          (case mutant
            (:tool-evidence-load-delta-system-drift
             (eval `(asdf:defsystem "reverse-tool-evidence-delta-tooth"
                      :source-file nil :pathname ,(uiop:subpathname root "tools/")))
             (asdf:load-system "reverse-tool-evidence-delta-tooth"))
            (:tool-evidence-load-delta-package-drift
             (make-package "REVERSE-TOOL-EVIDENCE-DELTA-TOOTH" :use '()))
            (:tool-evidence-load-delta-feature-drift
             (pushnew :reverse-tool-evidence-delta-tooth *features*)))
          (setf matches (load-delta-matches-p before (load-snapshot) expected)))
      (serious-condition (condition)
        (format *error-output* "~&reverse-runner: yükleme hatası: ~A~%" condition)
        (note-failure "load-failed")))
    (setf *stage* :deps)
    (when (or (classify-systems
               root deps-root
               (if (eq mutant :tool-evidence-load-delta-system-drift)
                   (add-project-system record "reverse-tool-evidence-delta-tooth")
                   record))
              (not matches))
      (note-failure "dependency-path-violation"))))

;;; ------------------------------------------------------------------
;;; Ana akış

(defvar *receipt* (list :exact-commit nil :profile nil :input-version nil
                        :select nil :phase nil))

(defun run ()
  (setf *stage* :args)
  (let* ((root (repo-root))
         (args (parse-arguments))
         (profile-entry (and args (assoc (getf args :profile) *profiles* :test #'string=)))
         (selection (and args (assoc (getf args :select) *selections* :test #'string=)))
         (deps-root (and args (getf args :deps-root)
                         (uiop:directory-exists-p
                          (uiop:ensure-directory-pathname (getf args :deps-root))))))
    (setf (getf *receipt* :profile) (and profile-entry (first profile-entry))
          (getf *receipt* :select) (and selection (first selection))
          (getf *receipt* :phase) (and selection (getf (rest selection) :phase)))
    (unless (and args profile-entry selection deps-root)
      (usage)
      (note-failure "bad-arguments")
      (return-from run))
    (setf deps-root (truename deps-root))
    (let ((profile-name (first profile-entry))
          (profile-key (second profile-entry))
          (profile-qualities (third profile-entry))
          (suites (getf (rest selection) :suites))
          (mutant (getf (rest selection) :mutant))
          (json (getf (rest selection) :json))
          (mode (getf (rest selection) :mode))
          (trace (getf (rest selection) :trace))
          (binutils (getf (rest selection) :binutils))
          (tool-evidence (getf (rest selection) :tool-evidence))
          (baseline nil))
      ;; git: her zorunlu işlem bağımsız denetlenir (S-0005-A1 F3; I-0004 F1).
      ;; Başarısız veya biçimsiz çıktı `git-unavailable`'dır; yalnız başarılı
      ;; bir status çıktısındaki izinsiz girdi `dirty-worktree`'dir.
      (setf *stage* :git)
      (multiple-value-bind (head code) (git root "rev-parse" "--verify" "HEAD")
        (if (and (eql code 0) (hex40-p head))
            (setf (getf *receipt* :exact-commit) head)
            (git-failure "rev-parse HEAD")))
      (multiple-value-bind (status code)
          (git root "status" "--porcelain" "-z" "--untracked-files=all" "--ignored")
        (cond ((not (eql code 0)) (git-failure "status"))
              ((not (clean-status-p status)) (note-failure "dirty-worktree"))))
      (multiple-value-bind (blob code)
          (git root "rev-parse" "--verify" (format nil "HEAD:~A" *deps-record*))
        (if (and (eql code 0) (hex40-p blob))
            (setf (getf *receipt* :input-version) (format nil "deps:~A" blob))
            (git-failure (format nil "rev-parse HEAD:~A" *deps-record*))))
      ;; Temel politika, herhangi bir ASDF sistem derlemesinden önce yakalanır.
      ;; SBCL politika iç API'si yoksa koşu burada `policy-probe-failed` ile
      ;; durur (S-0005-A2 olgu 5; I-0004 F2): devam etmek, prob derlemesinin
      ;; aynı nedenle düşmesiyle öncelikte önde gelen `load-failed`'ı üretirdi.
      (setf *stage* :policy)
      (setf baseline (handler-case (policy-snapshot)
                       (error (c)
                         (format *error-output* "~&reverse-runner: politika yakalanamadı: ~A~%" c)
                         (note-failure "policy-probe-failed")
                         (return-from run))))
      ;; ASDF yapılandırması ve yükleme
      (setf *stage* :load)
      (let* ((record (read-record root *deps-record*))
             (tooth (and (eq mutant :dependency-path) (read-record root *tooth-record*)))
             ;; JSON-DEPENDENCY-PERMISSION-RED-001: registry aynı kalır; izin
             ;; listesi shasht release'i olmadan kullanılır.
             (permission-tooth (and (eq mutant :dependency-permission)
                                    (read-record root *permission-tooth-record*)))
             (permission-record (if permission-tooth
                                    (omit-releases record
                                                   (getf permission-tooth :omit-releases))
                                    record))
             ;; Diş yalnız source registry'ye verilen dizinleri değiştirir;
             ;; izin denetimi her zaman kanonik kayıtla yapılır.
             (registry-releases (if tooth
                                    (getf tooth :registry-releases)
                                    (getf record :releases))))
        (unless (equal (getf record :format) "reverse-deps/1")
          (error "Bağımlılık kaydı biçimi tanınmadı."))
        (when (and tooth (not (equal (getf tooth :format) "reverse-deps-tooth/1")))
          (error "Diş kaydı biçimi tanınmadı."))
        (when (and permission-tooth
                   (not (equal (getf permission-tooth :format)
                               "reverse-deps-permission-tooth/1")))
          (error "İzin dişi kaydı biçimi tanınmadı."))
        (emit-aux "deps-root" (escape-value (namestring deps-root)))
        (emit-aux "baseline-policy" (policy-string baseline))
        (asdf:initialize-source-registry
         `(:source-registry
           (:directory ,root)
           (:directory ,(uiop:subpathname root "tests/policy-probe/"))
           ,@(mapcar (lambda (r)
                       `(:directory ,(uiop:subpathname deps-root (concatenate 'string r "/"))))
                     registry-releases)
           :ignore-inherited-configuration))
        (asdf:initialize-output-translations
         `(:output-translations
           (t (,(uiop:subpathname root (format nil "build/fasl/~A/" profile-name))
               :**/ :*.*.*))
           :ignore-inherited-configuration))
        (when (eq mode :load-delta)
          (run-load-delta root deps-root record profile-key mutant)
          (return-from run))
        (when (eq mode :trace-load-delta)
          (run-trace-load-delta root deps-root record profile-key mutant)
          (return-from run))
        (when (eq mode :binutils-load-delta)
          (run-binutils-load-delta root deps-root record profile-key mutant)
          (return-from run))
        (when (eq mode :tool-evidence-load-delta)
          (run-tool-evidence-load-delta root deps-root record profile-key mutant)
          (return-from run))
        (let ((loaded nil))
          (handler-case
              (progn
                (asdf:find-system "reverse")
                (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                      profile-key)
                ;; Bağımlılık kapanışı proje sistemlerinden önce yüklenir.
                (asdf:load-system "rove")
                (when (eq mutant :policy-leak)
                  ;; POLICY-LEAK-RED-001: profil politikasını süreç geneline sızdır.
                  (proclaim (funcall (find-symbol "REVERSE-PROFILE-POLICY" "ASDF-USER")
                                     profile-key)))
                (asdf:load-system "reverse/tests"
                                  :force '("reverse" "reverse/tests" "reverse-policy-probe"))
                (when json
                  (asdf:load-system "reverse/json-tests"
                                    :force '("reverse/json" "reverse/json-tests")))
                (when trace
                  (asdf:load-system "reverse/sbcl-trace-tests"
                                    :force '("reverse/sbcl-trace"
                                             "reverse/sbcl-trace-tests")))
                (when binutils
                  (asdf:load-system "reverse/binutils-tests"
                                    :force '("reverse/binutils"
                                             "reverse/binutils-tests")))
                (when tool-evidence
                  (asdf:load-system "reverse/tool-evidence-tests"
                                    :force '("reverse/tool-evidence"
                                             "reverse/tool-evidence-tests")))
                (setf loaded t))
            (serious-condition (c)
              (format *error-output* "~&reverse-runner: yükleme hatası: ~A~%" c)
              (note-failure "load-failed")))
          ;; Provenance sınıfları
          (setf *stage* :deps)
          (when (classify-systems root deps-root permission-record)
            (note-failure "dependency-path-violation"))
          (unless loaded
            (return-from run))
          ;; Politika probu
          (setf *stage* :policy)
          (let* ((probe (symbol-value (find-symbol "*PROBE-POLICY*" "REVERSE-POLICY-PROBE")))
                 (tests (symbol-value (find-symbol "*TESTS-COMPILE-POLICY*" "REVERSE/TESTS"))))
            (emit-aux "probe-policy" (policy-string probe))
            (emit-aux "tests-policy" (policy-string tests))
            (unless (and (equal probe baseline)
                         (every (lambda (q) (eql (policy-quality tests (first q)) (second q)))
                                profile-qualities)
                         (some (lambda (q) (not (eql (policy-quality baseline (first q))
                                                     (second q))))
                               profile-qualities))
              (note-failure "policy-probe-failed")))
          ;; Testler
          (setf *stage* :tests)
          (setf (symbol-value (find-symbol "*ENABLE-COLORS*" "ROVE")) nil)
          (let ((run-suite (find-symbol "RUN-SUITE" "ROVE"))
                (all-passed t))
            (dolist (suite suites)
              (unless (handler-case (funcall run-suite suite)
                        (serious-condition (c)
                          (format *error-output* "~&reverse-runner: suite hatası ~A: ~A~%"
                                  suite c)
                          nil))
                (setf all-passed nil)))
            (unless all-passed
              (note-failure "tests-failed"))))))))

(defun emit-receipt ()
  (let* ((failure (final-failure))
         (code (exit-code-for failure))
         (profile (getf *receipt* :profile))
         (fields
           (list "run-id" (format nil "run-~A-~D" (utc-stamp) (sb-unix:unix-getpid))
                 "exact-commit" (getf *receipt* :exact-commit)
                 "sbcl-version" (lisp-implementation-version)
                 "platform" (format nil "~A/~A/~A" (software-type) (software-version)
                                    (machine-type))
                 "profile" profile
                 "fasl-cache-directory" (and profile (format nil "build/fasl/~A/" profile))
                 "seed" nil
                 "input-version" (getf *receipt* :input-version)
                 "configuration-id" (and (getf *receipt* :select)
                                         (getf *receipt* :phase)
                                         (format nil "~A:~A" (getf *receipt* :phase)
                                                 (getf *receipt* :select)))
                 "metrics" nil
                 "exit-code" (princ-to-string code)
                 "failure-code" failure)))
    (when *failures*
      (format *error-output* "~&reverse-runner: tespit edilen kusurlar: ~{~A~^, ~}~%"
              (remove-if-not (lambda (c) (member c *failures* :test #'string=))
                             *failure-precedence*)))
    (format *standard-output* "~&REV-RUN/1~{~C~A~}~%"
            (loop for (k v) on fields by #'cddr
                  append (list #\Tab (format nil "~A=~A" k
                                             (escape-value (or v "not-applicable"))))))
    code))

(defun main ()
  (handler-case (run)
    (serious-condition (c)
      (format *error-output* "~&reverse-runner: beklenmeyen hata (~(~A~)): ~A~%" *stage* c)
      (note-failure (cdr (assoc *stage* *stage-failure*)))))
  ;; Son savunma (I-0004 F1): argümanlar geçerliyken git damgaları eksik veya
  ;; biçimsiz bir makbuz hiçbir yolda exit 0 alamaz.
  (unless (or (member "bad-arguments" *failures* :test #'string=)
              (stamps-complete-p *receipt*))
    (note-failure "git-unavailable"))
  (let ((code (emit-receipt)))
    (finish-output *standard-output*)
    (finish-output *error-output*)
    (sb-ext:exit :code code :abort t)))

(main)
