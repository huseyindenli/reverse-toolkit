;;;; src/json/file.lisp — file designator kapısı, reader ve no-overwrite writer.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §3.3, §13.2–13.3. Kapı filesystem'e
;;;; erişmez; `truename` ve ön existence probu yoktur. Writer bütün octet'leri
;;;; bellekte ürettikten sonra yalnız beş private seam'i (S-0014 §3.2) exact
;;;; state-machine sırasıyla çağırır.

(in-package #:reverse-json)

;;; ---------------------------------------------------------------------------
;;; Designator kapısı (contract §13.2)

(defun %file-target (designator index defaults)
  "DESIGNATOR'ı DEFAULTS ile birleştirilmiş physical target'a çevirir;
(values target namestring). Her kusur INDEX'te `invalid-argument`dır."
  (let ((result
          (handler-case
              (when (and (or (stringp designator) (pathnamep designator))
                         (not (typep designator 'logical-pathname)))
                (let ((pathname (pathname designator)))
                  (when (and (not (typep pathname 'logical-pathname))
                             (not (wild-pathname-p pathname))
                             (pathname-name pathname))
                    (let ((merged (merge-pathnames pathname defaults)))
                      (when (and (not (typep merged 'logical-pathname))
                                 (not (wild-pathname-p merged)))
                        (let ((namestring (namestring merged)))
                          (when (stringp namestring)
                            (cons merged namestring))))))))
            (error () nil))))
    (unless result
      (%argument-fail index))
    (values (car result) (cdr result))))

(defun %file-fail (code namestring)
  (%fail code (vector "file" namestring)))

;;; ---------------------------------------------------------------------------
;;; Reader

(defun %read-capped-octets (target namestring)
  "Contract §13.2 exact input open; en çok cap+1 octet okur."
  (let ((buffer (make-array (1+ +input-limit+) :element-type '(unsigned-byte 8)))
        (count 0))
    (handler-case
        (let ((stream (open target :direction :input
                                   :element-type '(unsigned-byte 8)
                                   :if-does-not-exist :error)))
          (unwind-protect
               (loop
                 (let ((position (read-sequence buffer stream :start count)))
                   (when (= position count) (return))
                   (setf count position)
                   (when (= count (length buffer)) (return))))
            (close stream)))
      (sb-ext:file-does-not-exist ()
        (%file-fail :file-not-found namestring))
      (file-error ()
        (%file-fail :file-io namestring))
      (stream-error ()
        (%file-fail :file-io namestring)))
    (when (> count +input-limit+)
      (%fail :input-too-large (%byte-path +input-limit+)))
    (subseq buffer 0 count)))

(defun read-review-package-file (pathname-designator)
  "Contract §3.2: dosyayı binary okur ve `decode-review-package` ile aynı dört
değeri döndürür."
  (let ((defaults *default-pathname-defaults*))
    (multiple-value-bind (target namestring) (%file-target pathname-designator 0 defaults)
      (%decode-octets (%read-capped-octets target namestring)))))

;;; ---------------------------------------------------------------------------
;;; Writer seam'leri (S-0014 §3.2). Her biri yalnız kendi contract çağrısını
;;; yapar; state machine yalnız bunları çağırır.

(declaim (notinline %writer-open %writer-write %writer-finish %writer-close
                    %writer-abort))

(defun %writer-open (target)
  (open target :direction :output
               :element-type '(unsigned-byte 8)
               :if-exists :error
               :if-does-not-exist :create))

(defun %writer-write (stream octets)
  (write-sequence octets stream))

(defun %writer-finish (stream)
  (finish-output stream))

(defun %writer-close (stream)
  (close stream))

(defun %writer-abort (stream)
  (close stream :abort t))

(defun %write-octets (target namestring octets)
  "Contract §13.3 state machine. Başarıda (values target octet-count)."
  (let ((stream (handler-case (%writer-open target)
                  (sb-ext:file-exists ()
                    (%file-fail :file-exists namestring))
                  (error ()
                    (%file-fail :file-io namestring)))))
    (handler-case
        (progn
          (%writer-write stream octets)
          (%writer-finish stream)
          (%writer-close stream))
      (error ()
        ;; Primary condition'dan sonra stream hâlâ açıksa yalnız bir abort
        ;; close denenir; cleanup hatası public code'u değiştirmez.
        (when (open-stream-p stream)
          (handler-case (%writer-abort stream)
            (error () nil)))
        (%file-fail :file-io namestring)))
    (values target (length octets))))

(defun write-review-package-file (pathname-designator header claims evidence runs)
  "Contract §3.2: bütün argüman kapılarından ve E1–E3'ten sonra yalnız var
olmayan target'ı oluşturur; (values merged-physical-pathname octet-count)."
  (let ((defaults *default-pathname-defaults*))
    (multiple-value-bind (target namestring) (%file-target pathname-designator 0 defaults)
      (%gate-package-arguments 1 header claims evidence runs)
      (%write-octets target namestring
                     (%encode-package-octets header claims evidence runs)))))

(defun write-report-model-file (pathname-designator model)
  "Contract §3.2: argüman kapılarından ve R1–R3'ten sonra no-overwrite yazar;
(values merged-physical-pathname octet-count)."
  (let ((defaults *default-pathname-defaults*))
    (multiple-value-bind (target namestring) (%file-target pathname-designator 0 defaults)
      (%gate-model-argument 1 model)
      (%write-octets target namestring (%encode-report-octets model)))))
