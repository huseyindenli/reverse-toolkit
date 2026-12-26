;;;; tests/package.lisp — reverse/tests ortak paketi.

(defpackage #:reverse/tests
  (:use #:cl)
  (:export #:*tests-compile-policy*))

(in-package #:reverse/tests)

(defparameter *tests-compile-policy* (reverse-policy-probe:compile-time-policy)
  "reverse/tests sisteminin derlendiği andaki politika; koşucu bunu seçilen
profille karşılaştırır.")
