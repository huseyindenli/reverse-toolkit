;;;; tests/experiment-b/subject.lisp - Deney B'nin Lisp öznesi.
;;;;
;;;; First-party sentetik girdi (S-0030). Etkin derleme profiliyle derlenir;
;;;; derleme anı politikası koşucu tarafından doğrulanır.

(in-package #:reverse-experiment-b)

(defun lisp-floor-div-mod (x d)
  "x = d*q + r, 0 <= r < d olan (values q r)."
  (declare (type (signed-byte 32) x)
           (type (integer 1 2147483647) d))
  (floor x d))

(defparameter *subject-compile-policy* (reverse-policy-probe:compile-time-policy)
  "Bu dosyanın derlendiği andaki politika.")
