;;;; src/json/recognizer.lisp — D5 tam yapısal/lexical JSON recognizer.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §7.1–7.4 ve §8.1 madde 5. Recognizer
;;;; decoded source'u soldan sağa tek geçişte, recursion kullanmadan explicit
;;;; stack ile tanır. Her karakterin UTF-8 başlangıç offset'i artımlı tutulur;
;;;; bütün D5 path'leri bu offset'ten veya stack'teki JSON path'ten gelir.
;;;; Symbol lookup/creation yoktur; sayı rakamları yalnız ASCII aralığıyla
;;;; tanınır (`digit-char-p` Unicode rakamlarını kabul ettiği için kullanılmaz).
;;;;
;;;; Contract'ın açıkça sabitlemediği üç kenar için seçilen davranış
;;;; (S-0014-A4'te kayıtlıdır):
;;;; - string dışında, value konumu dışında da görülen her ASCII dışı scalar
;;;;   `non-ascii-token`dır (S-0013-A1 §4.1);
;;;; - array'de 4.097'nci value için `collection-limit`, value konumunda
;;;;   whitespace sonrası ilk karakter `{ [ " - 0-9 t f n` kümesindeyse
;;;;   verilir; başka karakter normal yapısal/lexical kuralı izler;
;;;; - `\u` escape'i, ardından dört karakter yoksa EOF'ta kesilmiştir; dört
;;;;   karakter varsa tamamen okunmuştur.

(in-package #:reverse-json)

(defconstant +string-octet-limit+ 65536
  "Contract §7.1: decoded string UTF-8 bütçesi.")

(defconstant +number-token-limit+ 20
  "Contract §6.3/§7.1: number token octet üst sınırı.")

(defconstant +depth-limit+ 16
  "Contract §7.1: container derinliği; root container depth 1'dir.")

(defconstant +member-limit+ 4096
  "Contract §7.1: array/object member üst sınırı.")

(defconstant +signed-64-min+ (- (expt 2 63)))
(defconstant +signed-64-max+ (1- (expt 2 63)))

(defun %scalar-octets (code)
  "CODE scalar'ının UTF-8 octet sayısı."
  (cond ((< code #x80) 1)
        ((< code #x800) 2)
        ((< code #x10000) 3)
        (t 4)))

(defun %json-whitespace-p (character)
  "Contract §7.4: yalnız SP, TAB, LF, CR."
  (let ((code (char-code character)))
    (or (= code 32) (= code 9) (= code 10) (= code 13))))

(defun %delimiter-p (character)
  "Number/literal sonu: whitespace, comma, `]` veya `}`."
  (or (%json-whitespace-p character)
      (char= character #\,)
      (char= character #\])
      (char= character #\})))

(defun %ascii-digit-value (character)
  (let ((code (char-code character)))
    (and (<= 48 code 57) (- code 48))))

(defun %ascii-hex-value (character)
  (let ((code (char-code character)))
    (cond ((<= 48 code 57) (- code 48))
          ((<= 65 code 70) (- code 55))
          ((<= 97 code 102) (- code 87))
          (t nil))))

(defun %value-start-p (character)
  (or (char= character #\{) (char= character #\[) (char= character #\")
      (char= character #\-) (%ascii-digit-value character)
      (char= character #\t) (char= character #\f) (char= character #\n)))

(defun %integer-token-value (text start end)
  "TEXT[START,END) exact `0 | -?[1-9][0-9]*` ve signed-64 ise değeri, değilse NIL.
Token'ın ASCII olduğu çağıran tarafından garanti edilir."
  (let ((index start)
        (negative nil)
        (value 0))
    (when (and (< index end) (char= (char text index) #\-))
      (setf negative t)
      (incf index))
    (when (>= index end)
      (return-from %integer-token-value nil))
    (let ((first (%ascii-digit-value (char text index))))
      (cond ((null first) (return-from %integer-token-value nil))
            ((zerop first)
             (if (and (not negative) (= (1+ index) end))
                 (return-from %integer-token-value 0)
                 (return-from %integer-token-value nil))))
      (setf value first)
      (incf index))
    (loop while (< index end)
          do (let ((digit (%ascii-digit-value (char text index))))
               (unless digit
                 (return-from %integer-token-value nil))
               (setf value (+ (* value 10) digit))
               (incf index)))
    (when negative
      (setf value (- value)))
    (if (<= +signed-64-min+ value +signed-64-max+)
        value
        nil)))

(defstruct (%frame (:constructor %make-frame (kind path)))
  "Recognizer stack frame'i: container türü, container'ın JSON path'i (liste),
array'de başlamış value sayısı / object'te kabul edilmiş key sayısı ve object'in
son key'i."
  kind
  path
  (count 0)
  (key nil))

(defun %recognize (text input-length)
  "D5: TEXT'i (D3/D4'ten geçmiş decoded source) tanır; kusurda D5 kodunu
sinyaller, aksi halde T döndürür. INPUT-LENGTH input octet uzunluğudur."
  (let ((index 0)
        (offset 0)
        (end (length text))
        (stack '())
        (state :value))
    (labels ((eofp () (>= index end))
             (peek () (char text index))
             (advance ()
               (incf offset (%scalar-octets (char-code (char text index))))
               (incf index))
             (skip-whitespace ()
               (loop while (and (not (eofp)) (%json-whitespace-p (peek)))
                     do (advance)))
             (fail-eof ()
               (%fail :invalid-json (%byte-path input-length)))
             (fail-here ()
               (if (>= (char-code (peek)) 128)
                   (%fail :non-ascii-token (%byte-path offset))
                   (%fail :invalid-json (%byte-path offset))))
             (path-vector (list)
               (coerce list 'simple-vector))
             (value-path ()
               (let ((top (first stack)))
                 (cond ((null top) '())
                       ((eq (%frame-kind top) :array)
                        (append (%frame-path top) (list (%frame-count top))))
                       (t (append (%frame-path top) (list (%frame-key top)))))))
             (scan-literal (word)
               (loop for expected across word
                     do (when (eofp) (fail-eof))
                        (unless (char= (peek) expected) (fail-here))
                        (advance))
               (unless (or (eofp) (%delimiter-p (peek)))
                 (fail-here)))
             (scan-number ()
               (let ((start-index index)
                     (start-offset offset)
                     (first-non-ascii nil))
                 (loop
                   (when (eofp) (return))
                   (let ((character (peek)))
                     (when (%delimiter-p character) (return))
                     (when (and (null first-non-ascii) (>= (char-code character) 128))
                       (setf first-non-ascii offset))
                     (advance)))
                 (cond (first-non-ascii
                        (%fail :non-ascii-token (%byte-path first-non-ascii)))
                       ((> (- offset start-offset) +number-token-limit+)
                        (%fail :number-token-too-long
                               (%byte-path (+ start-offset +number-token-limit+))))
                       ((null (%integer-token-value text start-index index))
                        (%fail :invalid-number (%byte-path start-offset))))))
             (read-hex4 (backslash-offset)
               ;; `\u`'dan sonra: dört karakter yoksa EOF-cut; varsa ve hepsi
               ;; ASCII hex değilse tamamen okunmuş malformed escape.
               (when (> (+ index 4) end) (fail-eof))
               (let ((value 0))
                 (dotimes (k 4)
                   (let ((digit (%ascii-hex-value (char text (+ index k)))))
                     (unless digit
                       (%fail :invalid-json (%byte-path backslash-offset)))
                     (setf value (+ (* value 16) digit))))
                 (dotimes (k 4) (advance))
                 value))
             (scan-string (keyp)
               ;; Açılış quote'u tüketilmiştir.
               (let ((budget 0)
                     (out (and keyp (make-array 16 :element-type 'character
                                                   :adjustable t :fill-pointer 0))))
                 (labels ((add-scalar (code source-offset)
                            (incf budget (%scalar-octets code))
                            (when (> budget +string-octet-limit+)
                              (%fail :string-limit (%byte-path source-offset)))
                            (when out
                              (vector-push-extend (code-char code) out)))
                          (high-surrogate (high backslash-offset)
                            ;; Tam okunmuş high-surrogate escape'inden sonra
                            ;; (contract §7.3 kural 4, §7.4).
                            (when (eofp) (fail-eof))
                            (unless (char= (peek) #\\)
                              (%fail :invalid-unicode-escape (%byte-path backslash-offset)))
                            (advance)
                            (when (eofp) (fail-eof))
                            (unless (char= (peek) #\u)
                              (%fail :invalid-unicode-escape (%byte-path backslash-offset)))
                            (advance)
                            (when (> (+ index 4) end) (fail-eof))
                            (let ((low 0))
                              (dotimes (k 4)
                                (let ((digit (%ascii-hex-value (char text (+ index k)))))
                                  (unless digit
                                    (%fail :invalid-unicode-escape
                                           (%byte-path backslash-offset)))
                                  (setf low (+ (* low 16) digit))))
                              (unless (<= #xDC00 low #xDFFF)
                                (%fail :invalid-unicode-escape (%byte-path backslash-offset)))
                              (dotimes (k 4) (advance))
                              (add-scalar (+ #x10000
                                             (ash (- high #xD800) 10)
                                             (- low #xDC00))
                                          backslash-offset)))
                          (scan-escape ()
                            (let ((backslash-offset offset))
                              (advance)
                              (when (eofp) (fail-eof))
                              (let ((character (peek)))
                                (case character
                                  ((#\" #\\ #\/)
                                   (advance)
                                   (add-scalar (char-code character) backslash-offset))
                                  (#\b (advance) (add-scalar 8 backslash-offset))
                                  (#\f (advance) (add-scalar 12 backslash-offset))
                                  (#\n (advance) (add-scalar 10 backslash-offset))
                                  (#\r (advance) (add-scalar 13 backslash-offset))
                                  (#\t (advance) (add-scalar 9 backslash-offset))
                                  (#\u
                                   (advance)
                                   (let ((code (read-hex4 backslash-offset)))
                                     (cond ((zerop code)
                                            (%fail :nul-forbidden
                                                   (%byte-path backslash-offset)))
                                           ((<= #xDC00 code #xDFFF)
                                            (%fail :invalid-unicode-escape
                                                   (%byte-path backslash-offset)))
                                           ((<= #xD800 code #xDBFF)
                                            (high-surrogate code backslash-offset))
                                           (t (add-scalar code backslash-offset)))))
                                  (t (%fail :invalid-json (%byte-path backslash-offset))))))))
                   (loop
                     (when (eofp) (fail-eof))
                     (let ((character (peek)))
                       (cond ((char= character #\")
                              (advance)
                              (return (and out (coerce out 'simple-string))))
                             ((char= character #\\)
                              (scan-escape))
                             ((< (char-code character) 32)
                              (%fail :invalid-json (%byte-path offset)))
                             (t
                              (add-scalar (char-code character) offset)
                              (advance))))))))
             (scan-key ()
               ;; Object key; 4.097'nci geçerli key colon/value öncesi reddedilir.
               (advance)
               (let ((key (scan-string t))
                     (top (first stack)))
                 (when (= (%frame-count top) +member-limit+)
                   (%fail :collection-limit
                          (path-vector (append (%frame-path top) (list key)))))
                 (incf (%frame-count top))
                 (setf (%frame-key top) key)
                 (setf state :colon))))
      (loop
        (ecase state
          (:value
           (skip-whitespace)
           (when (eofp) (fail-eof))
           (let ((character (peek))
                 (top (first stack)))
             (when (and top
                        (eq (%frame-kind top) :array)
                        (= (%frame-count top) +member-limit+)
                        (%value-start-p character))
               (%fail :collection-limit
                      (path-vector (append (%frame-path top) (list +member-limit+)))))
             (let ((path (value-path)))
               (when (and top (eq (%frame-kind top) :array))
                 (incf (%frame-count top)))
               (cond ((or (char= character #\[) (char= character #\{))
                      (when (>= (length stack) +depth-limit+)
                        (%fail :depth-limit (path-vector path)))
                      (push (%make-frame (if (char= character #\[) :array :object) path)
                            stack)
                      (advance)
                      (setf state (if (char= character #\[) :array-open :object-open)))
                     ((char= character #\")
                      (advance)
                      (scan-string nil)
                      (setf state :after))
                     ((or (char= character #\-) (%ascii-digit-value character))
                      (scan-number)
                      (setf state :after))
                     ((char= character #\t) (scan-literal "true") (setf state :after))
                     ((char= character #\f) (scan-literal "false") (setf state :after))
                     ((char= character #\n) (scan-literal "null") (setf state :after))
                     (t (fail-here))))))
          (:array-open
           (skip-whitespace)
           (when (eofp) (fail-eof))
           (if (char= (peek) #\])
               (progn (advance) (pop stack) (setf state :after))
               (setf state :value)))
          (:object-open
           (skip-whitespace)
           (when (eofp) (fail-eof))
           (cond ((char= (peek) #\}) (advance) (pop stack) (setf state :after))
                 ((char= (peek) #\") (scan-key))
                 (t (fail-here))))
          (:object-key
           (skip-whitespace)
           (when (eofp) (fail-eof))
           (if (char= (peek) #\")
               (scan-key)
               (fail-here)))
          (:colon
           (skip-whitespace)
           (when (eofp) (fail-eof))
           (if (char= (peek) #\:)
               (progn (advance) (setf state :value))
               (fail-here)))
          (:after
           (skip-whitespace)
           (let ((top (first stack)))
             (cond ((null top)
                    (if (eofp)
                        (return t)
                        (fail-here)))
                   ((eofp) (fail-eof))
                   ((char= (peek) #\,)
                    (advance)
                    (setf state (if (eq (%frame-kind top) :array) :value :object-key)))
                   ((char= (peek) (if (eq (%frame-kind top) :array) #\] #\}))
                    (advance)
                    (pop stack)
                    (setf state :after))
                   (t (fail-here))))))))))
