;;;; tools/ortak.lisp — tools/rapor.lisp ve tools/kanit-ekle.lisp'in ortak
;;;; bölümü: hata çıkışı, sistemi yükleme ve paket okuma.

(require :asdf)
(require :sb-posix)

(defvar *komut*)                        ; hata satırının başındaki ad

(defun tek-satir (text)
  "TEXT, denetim karakterleri ? ile değiştirilmiş."
  (substitute-if #\? (lambda (c) (or (< (char-code c) 32) (<= 127 (char-code c) 159)))
                 text))

(defun dur (control &rest arguments)
  (format *error-output* "~A: ~A~%" *komut*
          (tek-satir (apply #'format nil control arguments)))
  (finish-output *error-output*)
  (sb-ext:exit :code 1 :abort t))

(defun call-with-kilit (path function)
  "FUNCTION'ı PATH üzerindeki süreçler arası kilitle çağırır.  Kilidi çekirdek
tutar, süreç bitince veya ölünce kalkar.  Dosya açılamıyorsa kilitsiz çağırır:
yazılamayan bir ağaçta önbellek de değişmez."
  (let ((fd (ignore-errors
             (ensure-directories-exist path)
             (sb-posix:open path (logior sb-posix:o-rdwr sb-posix:o-creat) #o644))))
    (unwind-protect
         (progn
           (when fd
             (sb-posix:fcntl fd sb-posix:f-setlkw
                             (make-instance 'sb-posix:flock :type sb-posix:f-wrlck
                                                            :whence 0 :start 0 :len 0)))
           (funcall function))
      (when fd (sb-posix:close fd)))))

(defun yukle (repo deps)
  (handler-case
      (let ((*standard-output* (make-broadcast-stream))
            (*error-output* (make-broadcast-stream)))
        (asdf:initialize-source-registry
         `(:source-registry (:directory ,repo) (:tree ,deps)
                            :ignore-inherited-configuration))
        ;; Derleme önbelleği repo içindeki (git'e girmeyen) build/ altındadır;
        ;; başka SBCL sürümünün FASL'ı yüklenemediği için sürüme göre ayrılır.
        (asdf:initialize-output-translations
         `(:output-translations
           (t (,(uiop:subpathname
                 repo (format nil "build/fasl/usage-~A/" (lisp-implementation-version))) :**/ :*.*.*))
           :ignore-inherited-configuration))
        ;; Boş önbelleği aynı anda dolduran süreçler birbirinin dosyasını bozar.
        (call-with-kilit
         (uiop:native-namestring
          (uiop:subpathname repo (format nil "build/fasl/usage-~A.kilit"
                                         (lisp-implementation-version))))
         (lambda () (asdf:load-system "reverse/json"))))
    (error (condition) (dur "sistem yüklenemedi: ~A" (type-of condition)))))

(defun call-with-paket-hatasi (function)
  "FUNCTION'ı çağırır; paket hatasını yeriyle birlikte tek satırda bildirir."
  (handler-case (funcall function)
    (error (condition)
      (if (typep condition (uiop:find-symbol* '#:json-adapter-error '#:reverse-json))
          (dur "paket geçersiz: ~(~A~), yer: ~{~A~^ / ~}"
               (uiop:symbol-call '#:reverse-json '#:json-adapter-error-code condition)
               (coerce (uiop:symbol-call '#:reverse-json '#:json-adapter-error-path
                                         condition)
                       'list))
          (dur "paket işlenemedi: ~(~A~)" (type-of condition))))))
