;;;; tests/experiment-b/corpus.lisp - SplitMix64 ve donmuş korpus
;;;; (contracts/EXPERIMENT-B.md §3).

(in-package #:reverse-experiment-b)

;;; 64-bit değerler fixnum değildir; DEFCONSTANT yeniden yüklemede eql
;;; olmayan bignum hatası verir, bu yüzden DEFPARAMETER kullanılır.
(defparameter *mask64* #xFFFFFFFFFFFFFFFF)
(defparameter *seed* #x5245564558504231
  "ASCII \"REVEXPB1\" big-endian; S-0030 §3.")
(defparameter *sample-trials* 4096)

(defparameter *boundary-x*
  '(-2147483648 -2147483647 -1073741825 -65537 -65536 -33 -32 -31 -7 -3 -2 -1
    0 1 2 3 7 31 32 33 65535 65536 1073741824 2147483646 2147483647))

(defparameter *boundary-d*
  '(1 2 3 7 31 32 33 65535 65536 1073741824 2147483646 2147483647))

(defun splitmix64-next (state)
  "(values çıktı yeni-durum); 64-bit modüler SplitMix64."
  (let* ((s (logand (+ state #x9E3779B97F4A7C15) *mask64*))
         (z s))
    (setf z (logand (* (logxor z (ash z -30)) #xBF58476D1CE4E5B9) *mask64*))
    (setf z (logand (* (logxor z (ash z -27)) #x94D049BB133111EB) *mask64*))
    (values (logxor z (ash z -31)) s)))

(defun %signed32 (u)
  (if (logbitp 31 u) (- u (expt 2 32)) u))

(defun build-corpus ()
  "Taze (x d) listesi: önce *BOUNDARY-X* x *BOUNDARY-D* (x-major, 300),
sonra *SAMPLE-TRIALS* deneme. Her deneme üç çıktı tüketir: x = ilk çıktının
düşük 32 biti (two's complement), b = 1 + (ikinci mod 31),
d = 1 + (üçüncü mod (2^b - 1))."
  (let ((tuples '())
        (state *seed*))
    (dolist (x *boundary-x*)
      (dolist (d *boundary-d*)
        (push (list x d) tuples)))
    (dotimes (trial *sample-trials*)
      (declare (ignorable trial))
      (let (o1 o2 o3)
        (multiple-value-setq (o1 state) (splitmix64-next state))
        (multiple-value-setq (o2 state) (splitmix64-next state))
        (multiple-value-setq (o3 state) (splitmix64-next state))
        (let ((bits (1+ (mod o2 31))))
          (push (list (%signed32 (ldb (byte 32 0) o1))
                      (1+ (mod o3 (1- (expt 2 bits)))))
                tuples))))
    (nreverse tuples)))
