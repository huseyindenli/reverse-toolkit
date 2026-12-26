;;;; tests/rove-exit.lisp — Rove exit-code dişi (contracts/MANUAL-CORE.md §9).
;;;;
;;;; İki paket yapıca aynıdır; yalnız beklenen değer farklıdır. RED paketi
;;;; yalnız koşucunun `--select ROVE-EXIT-RED-001` seçimiyle koşar.

(defpackage #:reverse/tests/rove-exit-red
  (:use #:cl #:rove))

(in-package #:reverse/tests/rove-exit-red)

(deftest rove-exit-red-001
  (ok (= (+ 1 1) 3) "ROVE-EXIT-RED-001: kasıtlı başarısız iddia"))

(defpackage #:reverse/tests/rove-exit-green
  (:use #:cl #:rove))

(in-package #:reverse/tests/rove-exit-green)

(deftest rove-exit-green-001
  (ok (= (+ 1 1) 2) "ROVE-EXIT-GREEN-001: geri yüklenmiş iddia"))
