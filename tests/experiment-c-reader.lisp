;;;; tests/experiment-c-reader.lisp — Deney C private bounded octet reader.

(defpackage #:reverse/tests/experiment-c-reader (:use #:cl))

(in-package #:reverse/tests/experiment-c-reader)

(define-condition experiment-c-format-error (error)
  ((code :initarg :code :reader experiment-c-format-error-code)
   (offset :initarg :offset :reader experiment-c-format-error-offset)
   (record-index :initarg :record-index
                 :reader experiment-c-format-error-record-index)
   (field :initarg :field :reader experiment-c-format-error-field)
   (actual :initarg :actual :reader experiment-c-format-error-actual)))

(defstruct experiment-c-record
  (x 0 :read-only t)
  (y 0 :read-only t)
  (z 0 :read-only t)
  (material 0 :read-only t))

(defun magic-octet (index)
  (aref #(82 69 86 86 79 88 49 0) index))

(defun first-magic-mismatch (octets)
  (dotimes (magic-index 8 nil)
    (unless (= (aref octets magic-index) (magic-octet magic-index))
      (return magic-index))))

(defun magic-matches-p (octets)
  (not (first-magic-mismatch octets)))

(defun format-error (code offset record-index field actual)
  (error 'experiment-c-format-error
         :code code :offset offset :record-index record-index
         :field field :actual actual))

(defun read-u16-be (octets offset)
  (+ (ash (aref octets offset) 8)
     (aref octets (1+ offset))))

(defun read-s16-be (octets offset)
  (let ((value (read-u16-be octets offset)))
    (if (>= value 32768) (- value 65536) value)))

(defun read-u32-be (octets offset)
  (+ (ash (aref octets offset) 24)
     (ash (aref octets (1+ offset)) 16)
     (ash (aref octets (+ offset 2)) 8)
     (aref octets (+ offset 3))))

(defun read-experiment-c-octets (octets)
  (unless (typep octets '(simple-array (unsigned-byte 8) (*)))
    (format-error :invalid-octet-vector :not-applicable :not-applicable
                  :not-applicable :not-applicable))
  (let ((octet-count (length octets)))
    (when (> octet-count 2064)
      (format-error :byte-limit-exceeded :not-applicable :not-applicable
                    :file-length octet-count))
    (when (< octet-count 16)
      (format-error :truncated-header :not-applicable :not-applicable
                    :file-length octet-count))
    (unless (magic-matches-p octets)
      (let ((magic-index (first-magic-mismatch octets)))
        (format-error :bad-magic magic-index :not-applicable :magic
                      (aref octets magic-index))))
    (unless (= (aref octets 8) 1)
      (format-error :unsupported-version 8 :not-applicable :version
                    (aref octets 8)))
    (unless (= (aref octets 9) 0)
      (format-error :unsupported-header-flags 9 :not-applicable :header-flags
                    (aref octets 9)))
    (let ((value (read-u16-be octets 10)))
      (unless (= value 8)
        (format-error :bad-record-size 10 :not-applicable :record-size value)))
    (let ((record-count (read-u32-be octets 12)))
      (when (> record-count 256)
        (format-error :record-count-limit 12 :not-applicable :record-count
                      record-count))
      (unless (= octet-count (+ 16 (* 8 record-count)))
        (format-error :length-mismatch :not-applicable :not-applicable
                      :file-length octet-count))
      (let ((records (make-array record-count))
            (seen (make-hash-table)))
        (dotimes (record-index record-count records)
          (let* ((start (+ 16 (* 8 record-index)))
                 (x (read-s16-be octets start))
                 (y (read-u16-be octets (+ start 2)))
                 (z (read-s16-be octets (+ start 4)))
                 (material (aref octets (+ start 6)))
                 (flags (aref octets (+ start 7))))
            (cond ((not (<= -32 x 31))
                   (format-error :coordinate-out-of-range start record-index :x x))
                  ((not (<= 0 y 255))
                   (format-error :coordinate-out-of-range (+ start 2) record-index :y y))
                  ((not (<= -32 z 31))
                   (format-error :coordinate-out-of-range (+ start 4) record-index :z z)))
            (unless (<= 1 material 63)
              (format-error :material-out-of-range (+ start 6) record-index
                            :material material))
            (unless (= flags 0)
              (format-error :unsupported-record-flags (+ start 7) record-index
                            :record-flags flags))
            (let ((key (+ (* (+ x 32) 16384) (* y 64) (+ z 32))))
              (when (gethash key seen)
                (format-error :duplicate-coordinate start record-index
                              :coordinate (vector x y z)))
              (setf (gethash key seen) t)
              (setf (aref records record-index)
                    (make-experiment-c-record
                     :x x :y y :z z :material material)))))))))
