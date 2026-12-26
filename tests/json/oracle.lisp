(defpackage #:reverse/json-tests/oracle
  (:use #:cl)
  (:export #:canonical-octets))

(in-package #:reverse/json-tests/oracle)

;;;; tests/json/oracle.lisp — contract §10 canonical JSON writer, bagimsiz
;;;; oracle. Kaynak politikasi: governance/DECISIONS.md S-0014-A1 §4,
;;;; S-0014-A2 §2 (O1-O7, 132 adlik allowlist), S-0014-A3 §2.
;;;;
;;;; Agac bicimi (yalniz test literal'leri):
;;;;   cons      -> object; ((key . value) ...) listesi, key string
;;;;   null      -> {}
;;;;   string    -> JSON string
;;;;   integer   -> decimal integer
;;;;   keyword   -> :null null, :true true, :false false; digerleri
;;;;                lowercase string
;;;;   vector    -> JSON array
;;;; Baska her nesne etypecase hatasidir. Surrogate ve NUL scalar'lari ecase
;;;; hatasidir; oracle domain disi byte uretmez.

(defun emit-octet (buffer octet)
  (vector-push-extend octet buffer)
  buffer)

(defun emit-ascii (buffer text)
  (dotimes (index (length text) buffer)
    (emit-octet buffer (char-code (char text index)))))

(defun emit-scalar (buffer code)
  (ecase (if (and (<= 55296 code) (<= code 57343)) :surrogate :scalar)
    (:scalar
     (cond ((< code 128)
            (emit-octet buffer code))
           ((< code 2048)
            (emit-octet buffer (logior 192 (ash code -6)))
            (emit-octet buffer (logior 128 (logand code 63))))
           ((< code 65536)
            (emit-octet buffer (logior 224 (ash code -12)))
            (emit-octet buffer (logior 128 (logand (ash code -6) 63)))
            (emit-octet buffer (logior 128 (logand code 63))))
           (t
            (emit-octet buffer (logior 240 (ash code -18)))
            (emit-octet buffer (logior 128 (logand (ash code -12) 63)))
            (emit-octet buffer (logior 128 (logand (ash code -6) 63)))
            (emit-octet buffer (logior 128 (logand code 63))))))))

(defun emit-control (buffer code)
  (ecase (if (zerop code) :nul :control)
    (:control
     (emit-ascii buffer "\\u00")
     (emit-octet buffer (char-code (digit-char (ash code -4) 16)))
     (emit-octet buffer (char-code (digit-char (logand code 15) 16))))))

(defun emit-string (buffer text)
  (emit-octet buffer 34)
  (dotimes (index (length text))
    (let ((code (char-code (char text index))))
      (cond ((= code 34) (emit-ascii buffer "\\\""))
            ((= code 92) (emit-ascii buffer "\\\\"))
            ((= code 8) (emit-ascii buffer "\\b"))
            ((= code 9) (emit-ascii buffer "\\t"))
            ((= code 10) (emit-ascii buffer "\\n"))
            ((= code 12) (emit-ascii buffer "\\f"))
            ((= code 13) (emit-ascii buffer "\\r"))
            ((< code 32) (emit-control buffer code))
            (t (emit-scalar buffer code)))))
  (emit-octet buffer 34))

(defun emit-integer (buffer value)
  (when (minusp value)
    (emit-octet buffer 45))
  (let ((magnitude (abs value))
        (digits '()))
    (if (zerop magnitude)
        (push 48 digits)
        (do ()
            ((zerop magnitude))
          (multiple-value-bind (quotient remainder) (floor magnitude 10)
            (push (+ 48 remainder) digits)
            (setq magnitude quotient))))
    (dolist (digit digits buffer)
      (emit-octet buffer digit))))

(defun emit-keyword (buffer value)
  (cond ((eq value :null) (emit-ascii buffer "null"))
        ((eq value :true) (emit-ascii buffer "true"))
        ((eq value :false) (emit-ascii buffer "false"))
        (t (emit-string buffer (string-downcase (symbol-name value))))))

(defun emit-node (buffer node)
  (etypecase node
    (null (emit-ascii buffer "{}"))
    (cons
     (emit-octet buffer 123)
     (let ((first-p t))
       (dolist (entry node)
         (unless first-p
           (emit-octet buffer 44))
         (setq first-p nil)
         (emit-string buffer (car entry))
         (emit-octet buffer 58)
         (emit-node buffer (cdr entry))))
     (emit-octet buffer 125))
    (string (emit-string buffer node))
    (integer (emit-integer buffer node))
    (keyword (emit-keyword buffer node))
    (vector
     (emit-octet buffer 91)
     (dotimes (index (length node))
       (when (plusp index)
         (emit-octet buffer 44))
       (emit-node buffer (aref node index)))
     (emit-octet buffer 93)))
  buffer)

(defun canonical-octets (tree)
  (let ((buffer (make-array 0 :element-type '(unsigned-byte 8)
                              :adjustable t :fill-pointer 0)))
    (emit-node buffer tree)
    (subseq buffer 0)))
