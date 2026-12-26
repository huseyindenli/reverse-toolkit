;;;; tests/experiment-b/package.lisp - REV-EXPERIMENT-B-01 (S-0030).
;;;;
;;;; Deney B'nin saf Lisp tarafı: sözleşme, alan kapısı, oracle, girdi/çıktı
;;;; protokolü, SplitMix64 korpusu ve Lisp öznesi. Bu sistemde süreç,
;;;; dosya veya derleyici çağrısı yoktur; C derlemesi yalnız
;;;; tools/run-experiment-b.lisp koşucusunda yapılır.

(defpackage #:reverse-experiment-b
  (:use #:cl)
  (:export #:domain-violation
           #:contract-holds-p
           #:*known-answers*
           #:*known-wrong*
           #:*guard-probes*
           #:*parser-probes*
           #:guarded-input-text
           #:parse-output
           #:serialize-results
           #:protocol-error
           #:protocol-error-code
           #:domain-rejected
           #:domain-rejected-code
           #:*seed*
           #:*sample-trials*
           #:splitmix64-next
           #:build-corpus
           #:lisp-floor-div-mod
           #:*subject-compile-policy*))
