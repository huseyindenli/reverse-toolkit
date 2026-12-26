;;;; tests/run-compare.lisp — REV-MANUAL-CORE-01-S5 profil karşılaştırıcısı.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0010 K5, S-0010-A1 K5 (tamamı) ve
;;;; S-0010-A2 V1. İki koşucu sürecinin tam stdout'unu karşılaştırır ve tek
;;;; `REV-CMP/1` sonucu üretir.
;;;;
;;;; - Yalnız Common Lisp kullanır; Rove, UIOP veya SBCL eklentisi yoktur.
;;;; - Yükleme anında yan etkisi yoktur; dosya yazmaz, ağ veya alt süreç
;;;;   kullanmaz, girdiyi Lisp reader'a vermez.
;;;; - CLI sarmalayıcısı tools/compare-runs.lisp'tir.

(defpackage #:reverse-compare
  (:use #:cl)
  (:export #:compare-texts
           #:compare-paths
           #:result-line
           #:result-exit
           #:result-field
           #:decode-utf8
           #:canonical-escaped-value-p
           #:strip-duration-suffix))

(in-package #:reverse-compare)

;;; ------------------------------------------------------------------
;;; Sabitler

(defparameter +receipt-prefix+ (format nil "REV-RUN/1~C" #\Tab))
(defparameter +aux-prefix+ (format nil "REV-AUX/1~C" #\Tab))
(defparameter +body-boundary+ ";; testing ")
(defparameter +na+ "not-applicable")

(defparameter +receipt-keys+
  '("run-id" "exact-commit" "sbcl-version" "platform" "profile"
    "fasl-cache-directory" "seed" "input-version" "configuration-id"
    "metrics" "exit-code" "failure-code")
  "S-0005-A1 madde 3: sabit sıradaki 12 anahtar.")

(defparameter +stamp-keys+
  '("exact-commit" "sbcl-version" "platform" "profile" "fasl-cache-directory")
  "Contract §3.4: beş koşum damgası.")

(defparameter +pair-keys+
  '("exact-commit" "sbcl-version" "platform" "seed" "input-version"
    "configuration-id")
  "S-0010 K5.4: iki profilde byte-eşit olması gereken alanlar.")

(defparameter +runner-failure-codes+
  '("bad-arguments" "dirty-worktree" "git-unavailable" "load-failed"
    "dependency-path-violation" "policy-probe-failed" "tests-failed")
  "S-0005-A1 madde 5: koşucunun kapalı failure-code kümesi.")

(defparameter +literal-punctuation+ "._/:+=,@-"
  "S-0005-A1 madde 4: ASCII alfanümerik dışındaki literal kaçış kümesi.")

;;; ------------------------------------------------------------------
;;; Karakter ve dizgi yardımcıları (yalnız ASCII aralıkları)

(defun ascii-digit-p (char) (char<= #\0 char #\9))
(defun ascii-lower-hex-p (char) (or (ascii-digit-p char) (char<= #\a char #\f)))
(defun ascii-upper-hex-p (char) (or (ascii-digit-p char) (char<= #\A char #\F)))
(defun ascii-lower-p (char) (char<= #\a char #\z))
(defun ascii-alnum-p (char)
  (or (ascii-digit-p char) (char<= #\a char #\z) (char<= #\A char #\Z)))

(defun literal-byte-p (byte)
  "Koşucunun `escape-value` kuralında literal yazılan bayt."
  (and (< byte 128)
       (let ((char (code-char byte)))
         (or (ascii-alnum-p char) (find char +literal-punctuation+)))))

(defun prefixp (prefix string)
  (and (<= (length prefix) (length string))
       (string= prefix string :end2 (length prefix))))

(defun all-chars-p (predicate string &key (start 0) (end (length string)))
  (and (< start end)
       (loop for i from start below end always (funcall predicate (char string i)))))

(defun digits-p (string &key (start 0))
  (all-chars-p #'ascii-digit-p string :start start))

(defun signed-digits-p (string)
  (if (and (plusp (length string)) (char= (char string 0) #\-))
      (digits-p string :start 1)
      (digits-p string)))

(defun digits-value (string)
  "Yalnız ASCII rakamlardan oluşan STRING'in ondalık değeri (reader yok)."
  (let ((value 0))
    (loop for char across string
          do (setf value (+ (* value 10) (- (char-code char) (char-code #\0)))))
    value))

(defun hex40-p (string)
  (and (= (length string) 40) (all-chars-p #'ascii-lower-hex-p string)))

(defun split-on (char string)
  (loop with start = 0
        for position = (position char string :start start)
        collect (subseq string start position)
        while position
        do (setf start (1+ position))))

(defun split-lines (text)
  "LF ile böler; sondaki LF'den sonraki boş parça satır sayılmaz."
  (let ((lines (split-on #\Newline text)))
    (if (and lines (string= (car (last lines)) ""))
        (butlast lines)
        lines)))

;;; ------------------------------------------------------------------
;;; Katı UTF-8 çözümü

(defun utf8-sequence-length (bytes index)
  "INDEX'te başlayan geçerli UTF-8 dizisinin bayt uzunluğu; geçersizse NIL."
  (let* ((length (length bytes))
         (lead (aref bytes index)))
    (flet ((continuation-p (offset &optional (low #x80) (high #xBF))
             (let ((position (+ index offset)))
               (and (< position length)
                    (<= low (aref bytes position) high)))))
      (cond ((< lead #x80) 1)
            ((<= #xC2 lead #xDF) (and (continuation-p 1) 2))
            ((= lead #xE0) (and (continuation-p 1 #xA0) (continuation-p 2) 3))
            ((or (<= #xE1 lead #xEC) (<= #xEE lead #xEF))
             (and (continuation-p 1) (continuation-p 2) 3))
            ((= lead #xED) (and (continuation-p 1 #x80 #x9F) (continuation-p 2) 3))
            ((= lead #xF0)
             (and (continuation-p 1 #x90) (continuation-p 2) (continuation-p 3) 4))
            ((<= #xF1 lead #xF3)
             (and (continuation-p 1) (continuation-p 2) (continuation-p 3) 4))
            ((= lead #xF4)
             (and (continuation-p 1 #x80 #x8F) (continuation-p 2) (continuation-p 3) 4))
            (t nil)))))

(defun decode-utf8 (bytes)
  "BYTES geçerli UTF-8 ise çözülmüş string'i, değilse NIL döndürür."
  (let ((out (make-string-output-stream))
        (index 0)
        (length (length bytes)))
    (loop while (< index length)
          do (let ((size (utf8-sequence-length bytes index)))
               (unless size (return-from decode-utf8 nil))
               (let ((lead (aref bytes index))
                     (code 0))
                 (setf code
                       (ecase size
                         (1 lead)
                         (2 (logand lead #x1F))
                         (3 (logand lead #x0F))
                         (4 (logand lead #x07))))
                 (loop for offset from 1 below size
                       do (setf code (logior (ash code 6)
                                             (logand (aref bytes (+ index offset))
                                                     #x3F))))
                 (write-char (code-char code) out)
                 (incf index size))))
    (get-output-stream-string out)))

(defun valid-utf8-p (bytes)
  (loop with index = 0
        while (< index (length bytes))
        do (let ((size (utf8-sequence-length bytes index)))
             (unless size (return nil))
             (incf index size))
        finally (return t)))

;;; ------------------------------------------------------------------
;;; Kanonik kaçış (S-0010-A2 V1)

(defun unescape-bytes (value)
  "VALUE'yu soldan sağa bayt vektörüne çözer; sözdizimi kusurunda NIL."
  (let ((bytes (make-array (length value) :element-type '(unsigned-byte 8)
                                          :fill-pointer 0))
        (index 0)
        (length (length value)))
    (loop while (< index length)
          do (let ((char (char value index)))
               (cond ((char= char #\%)
                      (unless (and (< (+ index 2) length)
                                   (ascii-upper-hex-p (char value (+ index 1)))
                                   (ascii-upper-hex-p (char value (+ index 2))))
                        (return-from unescape-bytes nil))
                      (vector-push (+ (* 16 (digit-char-p (char value (+ index 1)) 16))
                                      (digit-char-p (char value (+ index 2)) 16))
                                   bytes)
                      (incf index 3))
                     ((and (< (char-code char) 128) (literal-byte-p (char-code char)))
                      (vector-push (char-code char) bytes)
                      (incf index))
                     (t (return-from unescape-bytes nil)))))
    bytes))

(defun escape-bytes (bytes)
  "Koşucunun `escape-value` kuralı, bayt düzeyinde."
  (with-output-to-string (out)
    (loop for byte across bytes
          do (if (literal-byte-p byte)
                 (write-char (code-char byte) out)
                 (format out "%~2,'0X" byte)))))

(defun canonical-escaped-value-p (value)
  "Çöz → geçerli UTF-8 → yeniden kodla eşitliği."
  (let ((bytes (unescape-bytes value)))
    (and bytes
         (valid-utf8-p bytes)
         (string= (escape-bytes bytes) value))))

;;; ------------------------------------------------------------------
;;; Makbuz ve dosya doğrulaması (Aşama 1)

(defun parse-receipt-fields (line)
  "Makbuz satırından (anahtar . değer) listesi; yapısal kusurda NIL."
  (let ((parts (split-on #\Tab (subseq line (length +receipt-prefix+)))))
    (when (= (length parts) (length +receipt-keys+))
      (loop for part in parts
            for expected in +receipt-keys+
            for split = (position #\= part)
            unless (and split (string= (subseq part 0 split) expected))
              do (return nil)
            collect (cons expected (subseq part (1+ split)))))))

(defun field (fields key) (cdr (assoc key fields :test #'string=)))

(defun stamp-malformed-p (fields)
  (let ((profile (field fields "profile")))
    (or (not (hex40-p (field fields "exact-commit")))
        (not (member profile '("correctness" "measurement") :test #'string=))
        (string/= (field fields "fasl-cache-directory")
                  (concatenate 'string "build/fasl/" profile "/")))))

(defun run-id-p (value)
  ;; run- + YYYYMMDD + T + HHMMSS + Z + - + rakamlar
  (and (>= (length value) 22)
       (prefixp "run-" value)
       (all-chars-p #'ascii-digit-p value :start 4 :end 12)
       (char= (char value 12) #\T)
       (all-chars-p #'ascii-digit-p value :start 13 :end 19)
       (char= (char value 19) #\Z)
       (char= (char value 20) #\-)
       (digits-p value :start 21)))

(defun seed-p (value)
  (or (string= value +na+) (signed-digits-p value)))

(defun input-version-p (value)
  (and (= (length value) 45) (prefixp "deps:" value) (hex40-p (subseq value 5))))

(defun configuration-id-p (value)
  (let ((colon (position #\: value)))
    (and colon
         (> colon 1)
         (char= (char value 0) #\s)
         (all-chars-p #'ascii-digit-p value :start 1 :end colon)
         (all-chars-p (lambda (char) (or (ascii-alnum-p char) (char= char #\-)))
                      value :start (1+ colon)))))

(defun metrics-p (value)
  (or (string= value +na+)
      (let ((previous nil))
        (every (lambda (pair)
                 (let ((colon (position #\: pair)))
                   (and colon
                        (all-chars-p (lambda (char)
                                       (or (ascii-lower-p char) (ascii-digit-p char)
                                           (char= char #\-)))
                                     pair :end colon)
                        (signed-digits-p (subseq pair (1+ colon)))
                        (let ((key (subseq pair 0 colon)))
                          (prog1 (or (null previous) (string< previous key))
                            (setf previous key))))))
               (split-on #\, value)))))

(defun exit-failure-consistent-p (exit failure)
  (let ((code (digits-value exit)))
    (cond ((string= failure +na+) (= code 0))
          ((string= failure "bad-arguments") (= code 2))
          (t (= code 1)))))

(defun run-field-invalid-p (fields)
  (let ((exit (field fields "exit-code"))
        (failure (field fields "failure-code")))
    (not (and (run-id-p (field fields "run-id"))
              (seed-p (field fields "seed"))
              (input-version-p (field fields "input-version"))
              (configuration-id-p (field fields "configuration-id"))
              (metrics-p (field fields "metrics"))
              (digits-p exit)
              (or (string= failure +na+)
                  (member failure +runner-failure-codes+ :test #'string=))
              (exit-failure-consistent-p exit failure)))))

(defun extract-body (lines)
  "İlk sınır satırından (dahil) sona; REV-AUX/1 ve REV-RUN/1 satırları hariç.
Sınır yoksa NIL."
  (let ((start (position-if (lambda (line) (prefixp +body-boundary+ line)) lines)))
    (when start
      (remove-if (lambda (line)
                   (or (prefixp +aux-prefix+ line) (prefixp +receipt-prefix+ line)))
                 (nthcdr start lines)))))

(defun check-file (text)
  "Aşama 1. Değerler: kusur kodu (string) veya NIL; alanlar; gövde."
  (let* ((lines (split-lines text))
         (receipt-positions
           (loop for line in lines
                 for index from 0
                 when (prefixp +receipt-prefix+ line) collect index)))
    (unless (and (= (length receipt-positions) 1)
                 (= (first receipt-positions) (1- (length lines))))
      (return-from check-file "receipt-invalid"))
    (let ((fields (parse-receipt-fields (car (last lines)))))
      (unless (and fields
                   (every (lambda (entry)
                            (and (plusp (length (cdr entry)))
                                 (canonical-escaped-value-p (cdr entry))))
                          fields))
        (return-from check-file "receipt-invalid"))
      (when (some (lambda (key) (string= (field fields key) +na+)) +stamp-keys+)
        (return-from check-file "stamp-missing"))
      (when (stamp-malformed-p fields)
        (return-from check-file "stamp-malformed"))
      (when (run-field-invalid-p fields)
        (return-from check-file "run-field-invalid"))
      (let ((body (extract-body lines)))
        (unless body
          (return-from check-file "body-missing"))
        (values nil fields body)))))

;;; ------------------------------------------------------------------
;;; Normalize ve karşılaştırma (Aşama 2–5)

(defun strip-duration-suffix (line)
  "Satır sonundaki ` (<rakamlar>ms)` ekini bir kez siler.
Değerler: yeni satır ve silme olduysa T."
  (let ((length (length line)))
    (when (and (>= length 6)
               (string= "ms)" line :start2 (- length 3)))
      (let ((index (- length 4)))
        (loop while (and (>= index 0) (ascii-digit-p (char line index)))
              do (decf index))
        (when (and (< index (- length 4))
                   (>= index 1)
                   (char= (char line index) #\()
                   (char= (char line (1- index)) #\Space))
          (return-from strip-duration-suffix
            (values (subseq line 0 (1- index)) t)))))
    (values line nil)))

(defun normalize-body (body)
  (let ((removed 0))
    (values (mapcar (lambda (line)
                      (multiple-value-bind (normalized strippedp)
                          (strip-duration-suffix line)
                        (when strippedp (incf removed))
                        normalized))
                    body)
            removed)))

(defun make-result (verdict failure-code exit &key (removed-a +na+) (removed-b +na+)
                                                    (body-lines-a +na+)
                                                    (body-lines-b +na+)
                                                    (first-difference +na+))
  (list :verdict verdict :failure-code failure-code
        :removed-a removed-a :removed-b removed-b
        :body-lines-a body-lines-a :body-lines-b body-lines-b
        :first-difference first-difference :exit exit))

(defun rejected (code) (make-result "rejected" code 2))

(defun first-difference-index (a b)
  (let ((shorter (min (length a) (length b))))
    (or (loop for left in a
              for right in b
              for index from 0
              unless (string= left right) do (return index))
        (and (/= (length a) (length b)) shorter))))

(defun compare-texts (text-a text-b)
  "Aşama 1–5. İki tam stdout metnini karşılaştırır; sonuç plist'i döndürür."
  (multiple-value-bind (defect-a fields-a body-a) (check-file text-a)
    (when defect-a (return-from compare-texts (rejected defect-a)))
    (multiple-value-bind (defect-b fields-b body-b) (check-file text-b)
      (when defect-b (return-from compare-texts (rejected defect-b)))
      ;; Aşama 2 — çift.
      (unless (equal (sort (list (field fields-a "profile") (field fields-b "profile"))
                           #'string<)
                     '("correctness" "measurement"))
        (return-from compare-texts (rejected "profile-pair-invalid")))
      (unless (every (lambda (key) (string= (field fields-a key) (field fields-b key)))
                     +pair-keys+)
        (return-from compare-texts (rejected "pair-mismatch")))
      ;; Aşama 3 — normalize.
      (multiple-value-bind (normal-a removed-a) (normalize-body body-a)
        (multiple-value-bind (normal-b removed-b) (normalize-body body-b)
          (let ((counts (list :removed-a removed-a :removed-b removed-b
                              :body-lines-a (length normal-a)
                              :body-lines-b (length normal-b))))
            ;; Aşama 4 — sonuç.
            (unless (and (= (digits-value (field fields-a "exit-code"))
                            (digits-value (field fields-b "exit-code")))
                         (string= (field fields-a "failure-code")
                                  (field fields-b "failure-code")))
              (return-from compare-texts
                (apply #'make-result "different" "result-difference" 1 counts)))
            ;; Aşama 5 — gövde.
            (let ((index (first-difference-index normal-a normal-b)))
              (if index
                  (apply #'make-result "different" "output-difference" 1
                         :first-difference index counts)
                  (apply #'make-result "equal" +na+ 0 counts)))))))))

;;; ------------------------------------------------------------------
;;; Aşama 0 ve çıktı

(defun read-file-octets (path)
  (with-open-file (in path :element-type '(unsigned-byte 8))
    (let ((bytes (make-array (file-length in) :element-type '(unsigned-byte 8))))
      (let ((count (read-sequence bytes in)))
        (unless (= count (length bytes))
          (error "Kısa okuma: ~A" path)))
      bytes)))

(defun read-text (path)
  "PATH'in katı UTF-8 içeriği; okunamıyorsa veya geçersizse NIL."
  (let ((bytes (handler-case (read-file-octets path)
                 (error () nil))))
    (and bytes (decode-utf8 bytes))))

(defun compare-paths (arguments)
  "Aşama 0 + 1–5. ARGUMENTS kullanıcı argümanlarının listesidir."
  (unless (= (length arguments) 2)
    (return-from compare-paths (rejected "bad-arguments")))
  (let ((text-a (read-text (first arguments))))
    (unless text-a (return-from compare-paths (rejected "unreadable-input")))
    (let ((text-b (read-text (second arguments))))
      (unless text-b (return-from compare-paths (rejected "unreadable-input")))
      (compare-texts text-a text-b))))

(defun result-field (result key) (getf result key))
(defun result-exit (result) (getf result :exit))

(defun result-line (result)
  "Tek `REV-CMP/1` satırı (sonda LF yok)."
  (format nil "REV-CMP/1~{~C~A=~A~}"
          (loop for (label key) in '(("verdict" :verdict)
                                     ("failure-code" :failure-code)
                                     ("removed-a" :removed-a)
                                     ("removed-b" :removed-b)
                                     ("body-lines-a" :body-lines-a)
                                     ("body-lines-b" :body-lines-b)
                                     ("first-difference" :first-difference))
                append (list #\Tab label (getf result key)))))
