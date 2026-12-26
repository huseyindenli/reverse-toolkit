;;;; tests/experiment-a.lisp — Deney A (contracts/MANUAL-CORE.md §8).

(defpackage #:reverse/tests/experiment-a
  (:use #:cl #:rove))

(in-package #:reverse/tests/experiment-a)

(defparameter *rows*
  '((-33 31 31 -1)
    (-32  0  0  0)
    ( -1 31 31 -1)
    (  0  0  0  0)
    ( 31 31 31 31)
    ( 32  0  0  0)
    ( 33  1  1  1))
  "(x mod logand rem) satırları; §8 tablosuyla aynı.")

(deftest experiment-a-table
  (dolist (row *rows*)
    (destructuring-bind (x m l r) row
      (ok (= (mod x 32) m) (format nil "mod ~D 32 = ~D" x m))
      (ok (= (logand x 31) l) (format nil "logand ~D 31 = ~D" x l))
      (ok (= (rem x 32) r) (format nil "rem ~D 32 = ~D" x r)))))

(deftest experiment-a-mod-logand-agree
  (dolist (row *rows*)
    (let ((x (first row)))
      (ok (= (mod x 32) (logand x 31)) (format nil "mod = logand, x = ~D" x)))))

(deftest experiment-a-rem-counterexample
  (dolist (x '(-33 -1))
    (ok (/= (rem x 32) (mod x 32))
        (format nil "negatif x = ~D için rem, mod'a eşdeğer değildir" x))))
