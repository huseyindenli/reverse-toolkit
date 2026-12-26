;;;; src/json/condition.lisp — public JSON-ADAPTER-ERROR ve iç yardımcılar.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §3.4 ve §9. Condition'ın üç reader'ı
;;;; her çağrıda iç durumdan fresh simple-vector üretir; caller dönen değeri
;;;; değiştirse bile condition'ın kendisi değişmez.

(in-package #:reverse-json)

(defconstant +input-limit+ 4194304
  "Contract §7.1: input üst sınırı (octet).")

(defconstant +output-limit+ 4194304
  "Contract §7.1: canonical output üst sınırı (octet).")

(define-condition json-adapter-error (error)
  ((code :initarg :code :reader %adapter-error-code)
   (path :initarg :path :reader %adapter-error-path)
   (cause :initarg :cause :reader %adapter-error-cause))
  (:report (lambda (condition stream)
             (format stream "JSON adapter error ~(~A~) at ~S, cause ~S."
                     (%adapter-error-code condition)
                     (%adapter-error-path condition)
                     (%adapter-error-cause condition)))))

(defun %copy-path-element (element)
  "Path elemanı string veya tamsayıdır; string'ler fresh simple-string olur."
  (if (stringp element)
      (let ((copy (make-string (length element))))
        (replace copy element)
        copy)
      element))

(defun %fresh-vector (vector)
  "VECTOR'ün elemanlarını (string'ler kopyalanarak) fresh simple-vector'a alır."
  (let ((copy (make-array (length vector))))
    (dotimes (index (length vector) copy)
      (setf (svref copy index) (%copy-path-element (aref vector index))))))

(defun json-adapter-error-code (condition)
  "Contract §3.4: Bölüm 9'daki keyword."
  (check-type condition json-adapter-error)
  (%adapter-error-code condition))

(defun json-adapter-error-path (condition)
  "Contract §3.4: fresh simple-vector."
  (check-type condition json-adapter-error)
  (%fresh-vector (%adapter-error-path condition)))

(defun json-adapter-error-cause (condition)
  "Contract §3.4: fresh simple-vector; non-core hatada exact #()."
  (check-type condition json-adapter-error)
  (%fresh-vector (%adapter-error-cause condition)))

(defun %fail (code path &optional (cause #()))
  "CODE/PATH/CAUSE ile JSON-ADAPTER-ERROR sinyaller. PATH ve CAUSE iç durum
olarak kopyalanır."
  (error 'json-adapter-error
         :code code
         :path (%fresh-vector path)
         :cause (%fresh-vector cause)))

(defun %byte-path (offset)
  (vector "byte" offset))

(defun %argument-fail (index)
  "Contract §3.3: ilk shallow argüman kusuru."
  (%fail :invalid-argument (vector "argument" index)))
