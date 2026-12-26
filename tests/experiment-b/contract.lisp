;;;; tests/experiment-b/contract.lisp - sözleşme, alan kapısı, oracle ve
;;;; satır protokolü (contracts/EXPERIMENT-B.md §2-§4).

(in-package #:reverse-experiment-b)

(defconstant +x-min+ (- (expt 2 31)))
(defconstant +x-max+ (1- (expt 2 31)))
(defconstant +d-min+ 1)
(defconstant +d-max+ (1- (expt 2 31)))

(define-condition domain-rejected (error)
  ((code :initarg :code :reader domain-rejected-code))
  (:report (lambda (c s) (format s "domain-rejected: ~A" (domain-rejected-code c)))))

(define-condition protocol-error (error)
  ((code :initarg :code :reader protocol-error-code))
  (:report (lambda (c s) (format s "protocol-error: ~A" (protocol-error-code c)))))

(defun domain-violation (x d)
  "(X D) sözleşme alanındaysa NIL, değilse kararlı failure-code dizesi."
  (cond ((not (integerp x)) "x-not-integer")
        ((not (integerp d)) "d-not-integer")
        ((not (<= +x-min+ x +x-max+)) "x-out-of-range")
        ((not (<= +d-min+ d +d-max+)) "d-out-of-range")
        (t nil)))

(defun contract-holds-p (x d q r)
  "Bağımsız oracle: x = d*q + r ve 0 <= r < d. FLOOR çağırmaz."
  (and (integerp q) (integerp r)
       (= x (+ (* d q) r))
       (<= 0 r)
       (< r d)))

(defparameter *known-answers*
  '((0 1 0 0) (7 3 2 1) (-7 3 -3 2) (-6 3 -2 0) (-1 2 -1 1) (-33 32 -2 31)
    (-32 32 -1 0) (-2147483648 1 -2147483648 0) (2147483647 1 2147483647 0)
    (-2147483648 3 -715827883 1) (-2147483648 2147483647 -2 2147483646)
    (2147483647 2147483647 1 0) (-2147483647 2147483647 -1 0)
    (2147483646 2147483647 0 2147483646) (-1 2147483647 -1 2147483646))
  "(x d q r) bilinen-cevap vektörü; S-0030 §2'de bağımsız türetildi.")

(defparameter *known-wrong*
  '((-7 3 -2 -1) (-1 2 0 -1) (-33 32 -1 -1) (7 3 1 4) (5 5 0 5) (0 1 1 -1))
  "Oracle'ın reddetmesi gereken (x d q r) dörtlüleri: kesme sonuçları,
r = d ve negatif kalan.")

(defparameter *guard-probes*
  '((-2147483648 1 nil) (2147483647 2147483647 nil) (0 1 nil) (-1 2 nil)
    (2147483648 1 "x-out-of-range") (-2147483649 1 "x-out-of-range")
    (0 0 "d-out-of-range") (0 -1 "d-out-of-range") (0 2147483648 "d-out-of-range")
    (1/2 1 "x-not-integer") (1.0 1 "x-not-integer") ("1" 1 "x-not-integer")
    (0 1.0 "d-not-integer") (0 nil "d-not-integer"))
  "(x d beklenen-kod) alan kapısı probları; NIL kabul demektir.")

(defun guarded-input-text (tuples)
  "TUPLES'ı \"x d\\n\" satırlarına çevirir. Alan dışı ilk dörtlüde, metin
üretilmeden DOMAIN-REJECTED sinyallenir; C programına alan dışı girdi gitmez."
  (dolist (tuple tuples)
    (let ((violation (domain-violation (first tuple) (second tuple))))
      (when violation
        (error 'domain-rejected :code violation))))
  (with-standard-io-syntax
    (with-output-to-string (out)
      (dolist (tuple tuples)
        (format out "~D ~D~C" (first tuple) (second tuple) #\Newline)))))

(defun serialize-results (results)
  "(q r) listesini C programıyla aynı \"q r\\n\" metnine çevirir."
  (with-standard-io-syntax
    (with-output-to-string (out)
      (dolist (pair results)
        (format out "~D ~D~C" (first pair) (second pair) #\Newline)))))

(defun %parse-int32 (text start end)
  "TEXT[START,END) kanonik ondalık int32 ise değeri, değilse NIL."
  (let ((negative (and (< start end) (char= (char text start) #\-)))
        (value 0))
    (when negative (incf start))
    (when (or (>= start end)
              (and (char= (char text start) #\0) (or negative (> (- end start) 1))))
      (return-from %parse-int32 nil))
    (loop for i from start below end
          for digit = (digit-char-p (char text i) 10)
          do (unless (and digit (char<= #\0 (char text i) #\9))
               (return-from %parse-int32 nil))
             (setf value (+ (* value 10) digit))
             (when (> value 2147483648)
               (return-from %parse-int32 nil)))
    (when negative (setf value (- value)))
    (and (<= +x-min+ value +x-max+) value)))

(defun parse-output (text expected-count)
  "TEXT'i tam EXPECTED-COUNT adet kanonik \"q r\\n\" satırı olarak çözer;
(q r) listesi döndürür ya da PROTOCOL-ERROR sinyaller."
  (let ((results '())
        (start 0)
        (length (length text)))
    (loop while (< start length)
          do (let ((newline (position #\Newline text :start start)))
               (unless newline
                 (error 'protocol-error :code "output-unterminated-line"))
               (let ((space (position #\Space text :start start :end newline)))
                 (unless space
                   (error 'protocol-error :code "output-malformed"))
                 (let ((q (%parse-int32 text start space))
                       (r (%parse-int32 text (1+ space) newline)))
                   (unless (and q r)
                     (error 'protocol-error :code "output-malformed"))
                   (push (list q r) results)))
               (setf start (1+ newline))))
    (unless (= (length results) expected-count)
      (error 'protocol-error :code "output-count-mismatch"))
    (nreverse results)))

(defparameter *parser-probes*
  (list (list (format nil "0 0~%-3 2~%") 2 '((0 0) (-3 2)))
        (list (format nil "-2147483648 0~%2147483647 2147483646~%") 2
              '((-2147483648 0) (2147483647 2147483646)))
        (list "" 0 '())
        (list (format nil "0 0") 1 "output-unterminated-line")
        (list (format nil "0  0~%") 1 "output-malformed")
        (list (format nil "-0 0~%") 1 "output-malformed")
        (list (format nil "01 0~%") 1 "output-malformed")
        (list (format nil "+1 0~%") 1 "output-malformed")
        (list (format nil "2147483648 0~%") 1 "output-malformed")
        (list (format nil "-2147483649 0~%") 1 "output-malformed")
        (list (format nil "0~%") 1 "output-malformed")
        (list (format nil "0 0 0~%") 1 "output-malformed")
        (list (format nil "0 0~%") 2 "output-count-mismatch")
        (list (format nil "0 0~%0 0~%") 1 "output-count-mismatch"))
  "(metin beklenen-satır beklenen) protokol probları: beklenen ya (q r)
listesi ya da kararlı PROTOCOL-ERROR kodudur.")
