(in-package "REVERSE-BINUTILS")

;;; Octet helpers shared by the K5 gate and the K7 parsers.  Every text is
;;; handled as a simple (unsigned-byte 8) vector; lines are found iteratively
;;; and no helper recurses on input size.

(defconstant +max-text-octets+ 1048576)
(defconstant +max-text-total+ 4194304)
(defconstant +max-raw-entries+ 256)
(defconstant +max-raw-total+ 4194304)
(defconstant +max-sections+ 256)
(defconstant +max-functions+ 4096)
(defconstant +max-instructions+ 65536)
(defconstant +max-relocations+ 65536)
(defconstant +decimal-cap+ 4294967296
  "Saturation bound for decimal header/index fields compared with small limits.")

;;; ASCII octet classes.  9 is HT, 10 is LF and 32 is SP.

(defun %digit-octet-p (octet) (<= 48 octet 57))
(defun %hex-octet-p (octet) (or (<= 48 octet 57) (<= 97 octet 102)))
(defun %upper-octet-p (octet) (<= 65 octet 90))
(defun %alpha-octet-p (octet) (or (<= 65 octet 90) (<= 97 octet 122)))
(defun %alnum-octet-p (octet) (or (%alpha-octet-p octet) (%digit-octet-p octet)))
(defun %space-octet-p (octet) (= octet 32))
(defun %token-octet-p (octet) (not (or (= octet 32) (= octet 9))))

(defun %name-octet-p (octet)
  "[A-Za-z0-9_.-]: object names and readelf/raw section-name tails."
  (or (%alnum-octet-p octet) (= octet 95) (= octet 46) (= octet 45)))

(defun %simple-octets (vector)
  "Fresh simple octet copy of VECTOR's active (fill-pointer) elements."
  (let* ((count (length vector))
         (copy (make-array count :element-type '(unsigned-byte 8))))
    (dotimes (index count copy)
      (setf (aref copy index) (aref vector index)))))

(defun %octets-range (text start end)
  (let ((copy (make-array (- end start) :element-type '(unsigned-byte 8))))
    (loop for source from start below end
          for target from 0
          do (setf (aref copy target) (aref text source)))
    copy))

(defun %octets-string (text start end)
  "Fresh simple string of the ASCII octets TEXT[START, END)."
  (let ((string (make-string (- end start))))
    (loop for source from start below end
          for target from 0
          do (setf (char string target) (code-char (aref text source))))
    string))

(defun %fresh-string (string)
  "Fresh simple string with the characters of STRING (any string type)."
  (let ((copy (make-string (length string))))
    (dotimes (index (length string) copy)
      (setf (char copy index) (char string index)))))

(defun %octets-equal-p (left right)
  (and (= (length left) (length right))
       (dotimes (index (length left) t)
         (unless (= (aref left index) (aref right index))
           (return nil)))))

(defun %run-end (text start end predicate)
  "First index in [START, END) whose octet fails PREDICATE, or END."
  (let ((position start))
    (loop while (and (< position end) (funcall predicate (aref text position)))
          do (incf position))
    position))

(defun %space-end (text start end)
  (%run-end text start end (function %space-octet-p)))

(defun %literal-end (text start end literal)
  "Index after LITERAL's ASCII octets when they occur at START before END."
  (let ((count (length literal)))
    (when (<= (+ start count) end)
      (dotimes (index count (+ start count))
        (unless (= (aref text (+ start index)) (char-code (char literal index)))
          (return nil))))))

(defun %rest-is (text start end literal)
  "True when TEXT[START, END) is exactly LITERAL."
  (eql (%literal-end text start end literal) end))

(defun %hex-exact (text start end count)
  "START + COUNT when exactly COUNT lowercase hex octets fit before END."
  (let ((stop (+ start count)))
    (when (and (<= stop end)
               (= (%run-end text start stop (function %hex-octet-p)) stop))
      stop)))

(defun %hex-value (text start end)
  (let ((value 0))
    (loop for index from start below end
          do (let ((octet (aref text index)))
               (setf value (+ (* value 16)
                              (if (<= octet 57) (- octet 48) (- octet 87))))))
    value))

(defun %decimal-value (text start end)
  (let ((value 0))
    (loop for index from start below end
          do (setf value (+ (* value 10) (- (aref text index) 48))))
    value))

(defun %decimal-capped (text start end)
  "Decimal value of TEXT[START, END), saturated at +DECIMAL-CAP+."
  (let ((value 0))
    (loop for index from start below end
          do (setf value (min +decimal-cap+
                              (+ (* value 10) (- (aref text index) 48)))))
    value))

(defun %line-starts (text)
  "Simple vector of line start offsets plus a final entry equal to the length.
TEXT ends with LF (K5), so the line count is the LF count."
  (let* ((count (count 10 text))
         (starts (make-array (1+ count)))
         (next 1))
    (setf (svref starts 0) 0)
    (dotimes (index (length text) starts)
      (when (= (aref text index) 10)
        (setf (svref starts next) (1+ index))
        (incf next)))))

(defun %line-count (starts)
  (1- (length starts)))

(defun %line-start (starts line)
  "Offset of LINE; for the missing line after the last one, the text length."
  (svref starts line))

(defun %line-end (starts line)
  (1- (svref starts (1+ line))))

(defun %check-text-octets (field text)
  "K5: the first illegal octet, then the final LF."
  (let ((count (length text)))
    (dotimes (index count)
      (let ((octet (aref text index)))
        (unless (or (= octet 9) (= octet 10) (<= 32 octet 126))
          (%adapter-error :text-not-ascii field nil index))))
    (unless (= (aref text (1- count)) 10)
      (%adapter-error :text-not-lf-terminated field nil count))))
