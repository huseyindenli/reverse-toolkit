;;;; tests/json/file.lisp — A19 ve X1: reader fixture'ları, gerçek dosya
;;;; sistemi writer sonuçları, seam fault senaryoları F1–F7, writer statik
;;;; yasakları ve kurulu SBCL'in exclusive open/abort-unlink davranışı.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §13.2–13.4, §14.19;
;;;; governance/DECISIONS.md S-0014 §3.3 madde 2, 3, 7 ve §4 "A19 + X1",
;;;; S-0014-A1 §3. Her dosya operandı scratch kapısından geçer; chmod geri
;;;; alımı unwind-protect içindedir; scratch dizinleri silinmez.

(in-package #:reverse/json-tests)

;;; ---------------------------------------------------------------------------
;;; Paylaşılan writer senaryo yardımcıları (kabul ve C5 dişi)

(defun call-counting-aborts (thunk)
  "THUNK'ı `%writer-abort` üzerinde pass-through sayaçla çağırır.
(values THUNK-sonucu abort-sayısı)."
  (let ((count 0))
    (values (with-writer-fault (reverse-json::%writer-abort
                                (lambda (original)
                                  (lambda (stream)
                                    (incf count)
                                    (funcall original stream))))
              (funcall thunk))
            count)))

(defun golden-review-octets ()
  (apply #'reverse-json:encode-review-package (golden-package)))

(defun write-golden-package (target)
  (outcome (apply #'reverse-json:write-review-package-file target (golden-package))))

(defun target-state (target expected)
  "(values present-p octet-count-or-nil prefix-keyword) — TARGET'ın gözlenen
durumu; içerik EXPECTED'in prefix'i mi."
  (if (scratch-exists-p target)
      (let ((actual (read-scratch-octets target)))
        (values t (length actual) (if (octets-prefix-p actual expected) :yes :no)))
      (values nil nil nil)))

(defun run-fault-seam-f1 (directory-name inject)
  "F1: write hatası + abort başarılı. INJECT NIL ise write seam'i orijinali
çağırır (C5 RED). (values outcome enjeksiyon target-present abort-calls)."
  (let* ((directory (scratch-dir directory-name))
         (target (scratch-file directory "out.json"))
         (injections 0))
    (multiple-value-bind (result aborts)
        (call-counting-aborts
         (lambda ()
           (with-writer-fault (reverse-json::%writer-write
                               (lambda (original)
                                 (lambda (stream octets)
                                   (if inject
                                       (progn (incf injections)
                                              (error 'stream-error :stream stream))
                                       (funcall original stream octets)))))
             (write-golden-package target))))
      (values result injections (scratch-exists-p target) aborts))))

(in-package #:reverse/json-tests/acceptance)

;;; ---------------------------------------------------------------------------
;;; A19 — reader

(defun file-path (target)
  (list "file" (namestring target)))

(defun encoded-result (result)
  "Başarılı decode/read sonucunun canonical byte'ları."
  (second (outcome (apply #'reverse-json:encode-review-package (rest result)))))

(defun emit-read (scenario result target)
  "Reader senaryosunun json-file-outcome satırı; reader abort etmez."
  (emit-file-outcome scenario (and (eq (first result) :error) (second result))
                     (scratch-exists-p target) nil nil 0))

(deftest reader-file-fixtures
  (require-non-root)
  (let* ((directory (scratch-dir "a19-reader"))
         (golden (golden-review-octets))
         (good (write-scratch-octets (scratch-file directory "good.json") golden))
         (direct (outcome (reverse-json:decode-review-package golden))))
    ;; Başarılı binary read direct decode'a eşittir (string ve pathname designator).
    (loop for designator in (list good (namestring good))
          for scenario in '("R1-pathname" "R1-string")
          do (let ((read (outcome (reverse-json:read-review-package-file designator))))
               (ok (eq (first read) :ok) "A19 reader success")
               (ok (= (length read) 5) "A19 reader returns the four decode values")
               (ok (equalp (encoded-result read) (encoded-result direct))
                   "A19 reader result equals direct decode")
               (emit-read scenario read good)))
    ;; Eksik target
    (let* ((missing (scratch-file directory "missing.json"))
           (by-pathname (outcome (reverse-json:read-review-package-file missing)))
           (by-string (outcome (reverse-json:read-review-package-file (namestring missing)))))
      (ok (equal by-pathname (err :file-not-found (file-path missing)))
          "A19 reader missing target is file-not-found")
      (ok (equal by-string (err :file-not-found (file-path missing)))
          "A19 reader missing string target is file-not-found")
      (emit-read "R2-pathname" by-pathname missing)
      (emit-read "R2-string" by-string missing))
    ;; Dizin: open başarılı, read hatası → file-io
    (let* ((subdirectory (scratch-dir "a19-reader/subdirectory"))
           (as-file (scratch-file directory "subdirectory")))
      (ok (scratch-exists-p subdirectory) "A19 reader directory fixture exists")
      (let ((result (outcome (reverse-json:read-review-package-file as-file))))
        (ok (equal result (err :file-io (file-path as-file)))
            "A19 reader directory target is file-io")
        (emit-read "R3" result as-file)))
    ;; chmod 0000: open hatası → file-io
    (let ((locked (write-scratch-octets (scratch-file directory "locked.json") golden)))
      (unwind-protect
           (progn
             (scratch-chmod "0000" locked)
             (let ((result (outcome (reverse-json:read-review-package-file locked))))
               (ok (equal result (err :file-io (file-path locked)))
                   "A19 reader unreadable target is file-io")
               (emit-read "R4" result locked)))
        (scratch-chmod "0600" locked)))
    ;; 4 MiB + 1 normal dosya: cap+1 octette input-too-large
    (let ((large (write-scratch-octets (scratch-file directory "large.json")
                                       (make-array 4194305 :element-type '(unsigned-byte 8)
                                                           :initial-element 32)))
          (equal-size (write-scratch-octets
                       (scratch-file directory "equal.json")
                       (concatenate '(simple-array (unsigned-byte 8) (*)) golden
                                    (make-array (- 4194304 (length golden))
                                                :element-type '(unsigned-byte 8)
                                                :initial-element 32)))))
      (let ((too-large (outcome (reverse-json:read-review-package-file large)))
            (at-cap (outcome (reverse-json:read-review-package-file equal-size))))
        (ok (equal too-large (err :input-too-large '("byte" 4194304)))
            "A19 reader stops at cap plus one octet")
        (ok (eq (first at-cap) :ok) "A19 reader accepts an input of exactly the cap")
        (emit-read "R5" too-large large)
        (emit-read "R6" at-cap equal-size))))
  (note-acceptance :a19 'reader-file-fixtures))

;;; ---------------------------------------------------------------------------
;;; A19 — writer, gerçek dosya sistemi (W1–W6)

(defun write-counting (target)
  "Golden paketi TARGET'a yazar; (values outcome abort-sayısı)."
  (call-counting-aborts
   (lambda () (write-golden-package target))))

(defun emit-target (scenario code target expected aborts)
  (multiple-value-bind (present count prefix) (target-state target expected)
    (emit-file-outcome scenario code present count prefix aborts)
    (values present count prefix)))

(deftest writer-real-filesystem-outcomes
  (require-non-root)
  (let ((golden (golden-review-octets)))
    ;; W1 başarılı yazım
    (let* ((directory (scratch-dir "a19-w1"))
           (target (scratch-file directory "out.json")))
      (multiple-value-bind (result aborts) (write-counting target)
        (ok (and (eq (first result) :ok) (pathnamep (second result))
                 (string= (namestring (second result)) (namestring target))
                 (eql (third result) (length golden)))
            "W1 writer returns the merged target and octet count")
        (ok (equalp (read-scratch-octets target) golden) "W1 written bytes equal the encoder")
        (ok (zerop aborts) "W1 success path does not abort")
        (emit-target "W1" nil target golden aborts)))
    ;; W1 report-model writer
    (let* ((directory (scratch-dir "a19-w1-report"))
           (target (scratch-file directory "report.json"))
           (result (outcome (reverse-json:write-report-model-file (namestring target)
                                                                  (golden-model)))))
      (ok (and (eq (first result) :ok)
               (equalp (read-scratch-octets target)
                       (reverse-json:encode-report-model (golden-model))))
          "W1 report writer bytes equal the report encoder"))
    ;; W2 mevcut normal dosya
    (let* ((directory (scratch-dir "a19-w2"))
           (target (write-scratch-octets (scratch-file directory "existing.json") (utf8 "old"))))
      (multiple-value-bind (result aborts) (write-counting target)
        (ok (equal result (err :file-exists (file-path target))) "W2 existing file is file-exists")
        (ok (equalp (read-scratch-octets target) (utf8 "old")) "W2 existing bytes unchanged")
        (ok (zerop aborts) "W2 no abort")
        (emit-file-outcome "W2" :file-exists t 3 nil aborts)))
    ;; W3 mevcut dizin
    (let* ((directory (scratch-dir "a19-w3"))
           (inner (scratch-dir "a19-w3/existing-directory"))
           (target (scratch-file directory "existing-directory")))
      (multiple-value-bind (result aborts) (write-counting target)
        (ok (equal result (err :file-exists (file-path target)))
            "W3 existing directory is file-exists")
        (ok (scratch-exists-p inner) "W3 directory remains")
        (ok (zerop aborts) "W3 no abort")
        (emit-file-outcome "W3" :file-exists t nil nil aborts)))
    ;; W4 dangling symlink
    (let* ((directory (scratch-dir "a19-w4"))
           (referent (scratch-file directory "referent.json"))
           (link (scratch-file directory "dangling.json")))
      (scratch-symlink referent link)
      (multiple-value-bind (result aborts) (write-counting link)
        (ok (equal result (err :file-exists (file-path link))) "W4 dangling symlink is file-exists")
        (ok (not (scratch-exists-p referent)) "W4 referent is not created")
        (ok (zerop aborts) "W4 no abort")
        (emit-file-outcome "W4" :file-exists nil nil nil aborts)))
    ;; W5 var olan dosyaya symlink
    (let* ((directory (scratch-dir "a19-w5"))
           (referent (write-scratch-octets (scratch-file directory "referent.json") (utf8 "keep")))
           (link (scratch-file directory "link.json")))
      (scratch-symlink referent link)
      (multiple-value-bind (result aborts) (write-counting link)
        (ok (equal result (err :file-exists (file-path link)))
            "W5 symlink to an existing file is file-exists")
        (ok (equalp (read-scratch-octets referent) (utf8 "keep")) "W5 referent unchanged")
        (ok (zerop aborts) "W5 no abort")
        (emit-file-outcome "W5" :file-exists t 4 nil aborts)))
    ;; W6 eksik parent
    (let* ((directory (scratch-dir "a19-w6"))
           (target (scratch-file directory "missing/out.json")))
      (multiple-value-bind (result aborts) (write-counting target)
        (ok (equal result (err :file-io (file-path target))) "W6 missing parent is file-io")
        (ok (not (scratch-exists-p (scratch-file directory "missing/")))
            "W6 writer creates no directory")
        (ok (zerop aborts) "W6 no abort")
        (emit-file-outcome "W6" :file-io nil nil nil aborts))))
  (ok (writer-seams-original-p) "A19 writer seams are original after real-filesystem scenarios")
  (note-acceptance :a19 'writer-real-filesystem-outcomes))

;;; ---------------------------------------------------------------------------
;;; A19 — writer seam fault senaryoları (F1–F7)

(defun injected-error (stream)
  (error 'stream-error :stream stream))

(defmacro with-scenario ((directory target) name &body body)
  `(let* ((,directory (scratch-dir ,name))
          (,target (scratch-file ,directory "out.json")))
     ,@body))

(defun assert-fault (scenario result target golden injections aborts expected-aborts
                     allowed-states)
  "Public code file-io, enjeksiyon=1, abort sayısı ve gözlenen target durumu
ALLOWED-STATES'ten biri (:absent / :prefix / :complete)."
  (multiple-value-bind (present count prefix) (emit-target scenario :file-io target golden aborts)
    (ok (equal result (err :file-io (file-path target))) "A19 fault public code is file-io")
    (ok (= injections 1) "A19 fault injection count is one")
    (ok (= aborts expected-aborts) "A19 fault abort-call count")
    (ok (member (cond ((not present) :absent)
                      ((and (eq prefix :yes) (= count (length golden))) :complete)
                      ((eq prefix :yes) :prefix)
                      (t :foreign))
                allowed-states)
        "A19 fault target state is in the allowed set")))

(deftest writer-seam-fault-outcomes
  (require-non-root)
  (let ((golden (golden-review-octets)))
    ;; F1 write hatası + abort başarılı
    (multiple-value-bind (result injections present aborts)
        (run-fault-seam-f1 "a19-f1" t)
      (declare (ignore present))
      (assert-fault "F1" result (scratch-file (scratch-dir "a19-f1") "out.json") golden
                    injections aborts 1 '(:absent)))
    ;; F2 finish hatası + abort başarılı
    (with-scenario (directory target) "a19-f2"
      (declare (ignorable directory))
      (let ((injections 0))
        (multiple-value-bind (result aborts)
            (call-counting-aborts
             (lambda ()
               (with-writer-fault (reverse-json::%writer-finish
                                   (lambda (original)
                                     (declare (ignore original))
                                     (lambda (stream) (incf injections) (injected-error stream))))
                 (write-golden-package target))))
          (assert-fault "F2" result target golden injections aborts 1 '(:absent)))))
    ;; F3 write hatası, dizin 0500, gerçek abort unlink EACCES
    (with-scenario (directory target) "a19-f3"
      (let ((injections 0))
        (unwind-protect
             (multiple-value-bind (result aborts)
                 (call-counting-aborts
                  (lambda ()
                    (with-writer-fault (reverse-json::%writer-write
                                        (lambda (original)
                                          (declare (ignore original))
                                          (lambda (stream octets)
                                            (declare (ignore octets))
                                            (incf injections)
                                            (scratch-chmod "0500" directory)
                                            (injected-error stream))))
                      (write-golden-package target))))
               (scratch-chmod "0700" directory)
               (assert-fault "F3" result target golden injections aborts 1
                             '(:absent :prefix :complete)))
          (scratch-chmod "0700" directory))))
    ;; F4 normal close hatası, stream açık + abort başarılı
    (with-scenario (directory target) "a19-f4"
      (declare (ignorable directory))
      (let ((injections 0))
        (multiple-value-bind (result aborts)
            (call-counting-aborts
             (lambda ()
               (with-writer-fault (reverse-json::%writer-close
                                   (lambda (original)
                                     (declare (ignore original))
                                     (lambda (stream) (incf injections) (injected-error stream))))
                 (write-golden-package target))))
          (assert-fault "F4" result target golden injections aborts 1 '(:absent)))))
    ;; F5 normal close hatası + abort hatası (dizin 0500)
    (with-scenario (directory target) "a19-f5"
      (let ((injections 0))
        (unwind-protect
             (multiple-value-bind (result aborts)
                 (call-counting-aborts
                  (lambda ()
                    (with-writer-fault (reverse-json::%writer-close
                                        (lambda (original)
                                          (declare (ignore original))
                                          (lambda (stream)
                                            (incf injections)
                                            (scratch-chmod "0500" directory)
                                            (injected-error stream))))
                      (write-golden-package target))))
               (scratch-chmod "0700" directory)
               (assert-fault "F5" result target golden injections aborts 1
                             '(:absent :prefix :complete)))
          (scratch-chmod "0700" directory))))
    ;; F6 seam gerçek close'u yapar, sonra hata: abort denenmez
    (with-scenario (directory target) "a19-f6"
      (declare (ignorable directory))
      (let ((injections 0))
        (multiple-value-bind (result aborts)
            (call-counting-aborts
             (lambda ()
               (with-writer-fault (reverse-json::%writer-close
                                   (lambda (original)
                                     (lambda (stream)
                                       (funcall original stream)
                                       (incf injections)
                                       (injected-error stream))))
                 (write-golden-package target))))
          (assert-fault "F6" result target golden injections aborts 0
                        '(:absent :prefix :complete)))))
    ;; F7 başarılı yolda exact çağrı sırası
    (with-scenario (directory target) "a19-f7"
      (declare (ignorable directory))
      (let ((calls '()))
        (flet ((recorder (name)
                 (lambda (original)
                   (lambda (&rest arguments)
                     (push name calls)
                     (apply original arguments)))))
          (multiple-value-bind (result aborts)
              (call-counting-aborts
               (lambda ()
                 (with-writer-fault (reverse-json::%writer-open (recorder :open))
                   (with-writer-fault (reverse-json::%writer-write (recorder :write))
                     (with-writer-fault (reverse-json::%writer-finish (recorder :finish))
                       (with-writer-fault (reverse-json::%writer-close (recorder :close))
                         (write-golden-package target)))))))
            (ok (eq (first result) :ok) "F7 success")
            (ok (equal (reverse calls) '(:open :write :finish :close))
                "F7 exact call order open write finish close")
            (ok (zerop aborts) "F7 no abort on success")
            (ok (equalp (read-scratch-octets target) golden) "F7 target bytes complete")
            (emit-target "F7" nil target golden aborts))))))
  (ok (writer-seams-original-p) "A19 writer seams are restored after fault scenarios")
  (note-acceptance :a19 'writer-seam-fault-outcomes))

;;; ---------------------------------------------------------------------------
;;; A19 — writer statik yasakları

(defun production-file-forms ()
  (read-source-forms
   (find "file" (production-source-files)
         :key #'pathname-name :test #'string=)
   "REVERSE-JSON"))

(defun defun-body (forms name)
  (let ((form (find-if (lambda (form)
                         (and (consp form) (eq (first form) 'defun)
                              (string= (symbol-name (second form)) name)))
                       forms)))
    (unless form (error "Üretim formu bulunamadı: ~A" name))
    (remove-if #'stringp (cdddr form))))

(defun form-symbols-of (form)
  (form-symbols form))

(defun seam-symbol (name)
  (find-symbol name "REVERSE-JSON"))

(deftest writer-forbidden-operations-static
  (let ((forms (production-file-forms)))
    (ok (equal (defun-body forms "%WRITER-OPEN")
               (list (list 'open (seam-symbol "TARGET") :direction :output
                           :element-type ''(unsigned-byte 8)
                           :if-exists :error :if-does-not-exist :create)))
        "A19 open seam is the exact contract open")
    (ok (equal (defun-body forms "%WRITER-WRITE")
               (list (list 'write-sequence (seam-symbol "OCTETS") (seam-symbol "STREAM"))))
        "A19 write seam is write-sequence only")
    (ok (equal (defun-body forms "%WRITER-FINISH")
               (list (list 'finish-output (seam-symbol "STREAM"))))
        "A19 finish seam is finish-output only")
    (ok (equal (defun-body forms "%WRITER-CLOSE")
               (list (list 'close (seam-symbol "STREAM"))))
        "A19 close seam is normal close only")
    (ok (equal (defun-body forms "%WRITER-ABORT")
               (list (list 'close (seam-symbol "STREAM") :abort t)))
        "A19 abort seam is close abort only")
    (let ((machine (form-symbols-of (defun-body forms "%WRITE-OCTETS"))))
      (ok (every (lambda (seam) (member seam machine)) +writer-seams+)
          "A19 state machine calls the five seams")
      (ok (notany (lambda (symbol) (member symbol machine))
                  '(open close write-sequence finish-output with-open-file))
          "A19 state machine performs no direct stream operation"))
    (let ((all (form-symbols-of forms)))
      (ok (notany (lambda (symbol) (member symbol all))
                  '(delete-file probe-file truename rename-file ensure-directories-exist))
          "A19 file source has no delete probe truename rename or mkdir")))
  (note-acceptance :a19 'writer-forbidden-operations-static))

;;; ---------------------------------------------------------------------------
;;; X1 — kurulu SBCL'in exclusive open ve abort-unlink davranışı (contract §13.4)

(defun exclusive-open (path)
  (open (scratch-path path) :direction :output :element-type '(unsigned-byte 8)
                            :if-exists :error :if-does-not-exist :create))

(defun open-signals-file-exists-p (path)
  (handler-case (let ((stream (exclusive-open path)))
                  (close stream)
                  nil)
    (sb-ext:file-exists () t)))

(deftest installed-sbcl-exclusive-open-and-abort-unlink
  (require-non-root)
  (let ((payload (utf8 "{\"partial\":")))
    ;; Mevcut normal dosya
    (let* ((directory (scratch-dir "x1-existing"))
           (target (write-scratch-octets (scratch-file directory "existing.json") (utf8 "old"))))
      (ok (open-signals-file-exists-p target) "X1 existing file signals FILE-EXISTS")
      (ok (equalp (read-scratch-octets target) (utf8 "old")) "X1 existing bytes unchanged")
      (emit-file-outcome "X1-existing" :file-exists t 3 nil 0))
    ;; Mevcut dizin
    (let* ((directory (scratch-dir "x1-directory"))
           (inner (scratch-dir "x1-directory/inner"))
           (target (scratch-file directory "inner")))
      (ok (open-signals-file-exists-p target) "X1 existing directory signals FILE-EXISTS")
      (ok (scratch-exists-p inner) "X1 directory remains")
      (emit-file-outcome "X1-directory" :file-exists t nil nil 0))
    ;; Dangling symlink
    (let* ((directory (scratch-dir "x1-dangling"))
           (referent (scratch-file directory "referent.json"))
           (link (scratch-file directory "link.json")))
      (scratch-symlink referent link)
      (ok (open-signals-file-exists-p link) "X1 dangling symlink signals FILE-EXISTS")
      (ok (not (scratch-exists-p referent)) "X1 dangling referent is not created")
      (emit-file-outcome "X1-dangling" :file-exists nil nil nil 0))
    ;; Abort close unlink eder
    (let* ((directory (scratch-dir "x1-abort"))
           (target (scratch-file directory "out.json"))
           (stream (exclusive-open target)))
      (write-sequence payload stream)
      (finish-output stream)
      (ok (scratch-exists-p target) "X1 opened target exists before abort")
      (close stream :abort t)
      (ok (not (open-stream-p stream)) "X1 abort closes the stream")
      (ok (not (scratch-exists-p target)) "X1 abort close unlinks the target")
      (emit-file-outcome "X1-abort" nil nil nil nil 1))
    ;; Dizin 0500: abort unlink hatası, stream kapalı, partial kalır
    (let* ((directory (scratch-dir "x1-abort-error"))
           (target (scratch-file directory "out.json"))
           (stream (exclusive-open target))
           (signaled nil))
      (write-sequence payload stream)
      (finish-output stream)
      (unwind-protect
           (progn
             (scratch-chmod "0500" directory)
             (handler-case (close stream :abort t)
               (file-error () (setf signaled t))))
        (scratch-chmod "0700" directory))
      (ok signaled "X1 abort unlink failure signals FILE-ERROR")
      (ok (not (open-stream-p stream)) "X1 stream is closed after abort unlink failure")
      (ok (equalp (read-scratch-octets target) payload) "X1 partial target remains")
      (emit-file-outcome "X1-abort-error" :file-io t (length payload) :yes 1)))
  (note-acceptance :x1 'installed-sbcl-exclusive-open-and-abort-unlink))
