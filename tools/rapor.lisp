;;;; tools/rapor.lisp — tools/rapor.sh'in Lisp tarafı.  Yalnız public API
;;;; kullanır.  Rapor bellekte tamamlanır, dosya ancak ondan sonra açılır;
;;;; bu yüzden hatalı paket yarım rapor bırakmaz.

(load (merge-pathnames "ortak.lisp" *load-truename*))
(setf *komut* "rapor")

(destructuring-bind (repo deps input output)
    (rest sb-ext:*posix-argv*)         ; SBCL kendi seçeneklerini çıkarmıştır
  (yukle repo deps)
  (let ((report
          (call-with-paket-hatasi
           (lambda ()
             (multiple-value-bind (header claims evidence runs)
                 (uiop:symbol-call '#:reverse-json '#:read-review-package-file
                                   (sb-ext:parse-native-namestring input))
               (uiop:symbol-call
                '#:reverse '#:render-report
                (uiop:symbol-call '#:reverse '#:build-report-model
                                  header claims evidence runs)
                :markdown))))))
    (handler-case
        (with-open-file (stream (sb-ext:parse-native-namestring output)
                                :direction :output :if-exists :error
                                :external-format :utf-8)
          (write-string report stream))
      (error (condition) (dur "rapor yazılamadı: ~(~A~)" (type-of condition)))))
  (format t "rapor yazıldı: ~A~%" (tek-satir output)))
