;;;; reverse.asd — reverse sistem tanımları.
;;;;
;;;; Derleme profilleri (contracts/MANUAL-CORE.md §10) yalnız bu dosyadaki
;;;; `reverse`, `reverse/tests`, `reverse/json` ve `reverse/json-tests`
;;;; sistemlerine `:around-compile` ile uygulanır.
;;;; Global `declaim`/`proclaim` yoktur; bağımlılıklar ve
;;;; `reverse-policy-probe` SBCL'in temel politikasıyla derlenir.
;;;; `with-compilation-unit :policy` SBCL'e özgüdür (SBCL 2.6.3'te runtime
;;;; doğrulandı: governance/DECISIONS.md S-0005-A2 olgu 5).

(defvar *reverse-compile-profile* :correctness
  "Etkin derleme profili. Temiz-süreç koşucusu (tools/run-tests.lisp) bunu
sistemler derlenmeden önce ayarlar; koşucu dışında kanonik varsayılan
`:correctness`'tır.")

(defun reverse-profile-policy (profile)
  "PROFILE için optimize bildirimini döndürür. `safety 0` hiçbir profilde yoktur."
  (ecase profile
    (:correctness '(optimize (speed 1) (safety 3) (debug 3)))
    (:measurement '(optimize (speed 3) (safety 2) (debug 1)))))

(defun call-with-reverse-profile (thunk)
  "THUNK'ı (bir dosyanın derlenmesini) etkin profil politikasıyla çağırır.
Politika yalnız bu derleme biriminin dinamik kapsamında geçerlidir."
  (with-compilation-unit (:policy (reverse-profile-policy *reverse-compile-profile*))
    (funcall thunk)))

(defsystem "reverse"
  :description "reverse — MANUAL çekirdek (sözleşme: contracts/MANUAL-CORE.md)"
  :version "0.0.1"
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :serial t
  :components ((:file "src/package")
               (:file "src/records")
               (:file "src/labels")
               (:file "src/classify")
               (:file "src/report")
               (:file "src/observation-summary")))

(defsystem "reverse/tests"
  :description "reverse test sistemi: test güven kökü, Deney A, politika kontrolü"
  :version "0.0.1"
  :depends-on ("reverse" "reverse-policy-probe" "rove")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/"
  :serial t
  :components ((:file "package")
               (:file "rove-exit")
               (:file "experiment-a")
               (:file "s2-helpers")
               (:file "s2-validation")
               (:file "s2-labels")
               (:file "s3-helpers")
               (:file "s3-oracle")
               (:file "s3-classify")
               (:file "s4-helpers")
               (:file "s4-report")
               (:file "s4-render")
               (:file "run-compare")
               (:file "s5-report")
               (:file "s5-compare")
               (:file "s8-observation-summary")
               (:file "experiment-c-reader")
               (:file "experiment-c")))

(defsystem "reverse/json"
  :description "reverse JSON veri adaptörü (sözleşme: contracts/DATA-ADAPTER.md)"
  :version "0.0.1"
  :depends-on ("reverse" "shasht")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "src/json/"
  :serial t
  :components ((:file "package")
               (:file "condition")
               (:file "recognizer")
               (:file "decode")
               (:file "encode")
               (:file "file")))

(defsystem "reverse/json-tests"
  :description "reverse/json kabul testleri, kapılar ve dişler (S-0014)"
  :version "0.0.1"
  :depends-on ("reverse/json" "reverse/tests" "rove")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/json/"
  :serial t
  ;; `oracle` ilk bileşendir ve kendi package'ını tanımlar (S-0014-A2 G1):
  ;; oracle derlenirken hiçbir test dosyası yüklenmemiştir.
  :components ((:file "oracle")
               (:file "package")
               (:file "helpers")
               (:file "api")
               (:file "decode")
               (:file "encode")
               (:file "file")
               (:file "gates")))

(defsystem "reverse/sbcl-trace"
  :description "SBCL 2.6.3 trace envelope adapter"
  :version "0.0.1"
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "src/sbcl-trace/"
  :serial t
  :components ((:file "package")
               (:file "condition")
               (:file "sha256")
               (:file "utf8")
               (:file "parser")))

(defsystem "reverse/sbcl-trace-tests"
  :description "reverse/sbcl-trace contract acceptance and trust-root gates"
  :version "0.0.1"
  :depends-on ("reverse/sbcl-trace" "reverse/tests" "rove")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/sbcl-trace/"
  :serial t
  :components ((:file "oracle")
               (:file "package")
               (:file "helpers")
               (:file "api")
               (:file "errors")
               (:file "vectors")
               (:file "envelopes")
               (:file "goldens")
               (:file "gates")))

(defsystem "reverse/binutils"
  :description "B13 caller-captured binutils/gcc text bundle cross-check adapter"
  :version "0.0.1"
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "src/binutils/"
  :serial t
  :components ((:file "package")
               (:file "condition")
               (:file "text")
               (:file "inputs")
               (:file "objdump")
               (:file "readelf")
               (:file "nm")
               (:file "gcc")
               (:file "model")
               (:file "checks")
               (:file "analyze")))

(defsystem "reverse/binutils-tests"
  :description "reverse/binutils contract acceptance and trust-root gates"
  :version "0.0.1"
  :depends-on ("reverse/binutils" "reverse/tests" "rove")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/binutils/"
  :serial t
  :components ((:file "oracle")
               (:file "cases")
               (:file "package")
               (:file "helpers")
               (:file "api")
               (:file "errors")
               (:file "grammar")
               (:file "envelopes")
               (:file "limits")
               (:file "goldens")
               (:file "properties")
               (:file "gates")))

(defsystem "reverse/tool-evidence"
  :description "REV-TOOL-EVIDENCE-01 adapter result to MANUAL core evidence bridge"
  :version "0.0.1"
  :depends-on ("reverse" "reverse/sbcl-trace" "reverse/binutils")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "src/tool-evidence/"
  :serial t
  :components ((:file "package")
               (:file "condition")
               (:file "context")
               (:file "build")
               (:file "api")))

(defsystem "reverse/tool-evidence-tests"
  :description "reverse/tool-evidence contract acceptance and trust-root gates"
  :version "0.0.1"
  :depends-on ("reverse/tool-evidence" "reverse/tests" "rove")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/tool-evidence/"
  :serial t
  :components ((:file "oracle")
               (:file "package")
               (:file "helpers")
               (:file "api")
               (:file "vectors")
               (:file "context")
               (:file "mapping")
               (:file "properties")
               (:file "gates")))

(defsystem "reverse/experiment-b"
  :description "REV-EXPERIMENT-B-01: Deney B saf Lisp tarafı (S-0030)"
  :version "0.0.1"
  :depends-on ("reverse-policy-probe")
  :around-compile (lambda (thunk) (call-with-reverse-profile thunk))
  :pathname "tests/experiment-b/"
  :serial t
  :components ((:file "package")
               (:file "contract")
               (:file "corpus")
               (:file "subject")))
