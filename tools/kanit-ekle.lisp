;;;; tools/kanit-ekle.lisp — tools/kanit-ekle.sh'in Lisp tarafı.
;;;;
;;;; Paketi JSON ağacı olarak genişletir.  Eski ve yeni hâl public decoder'dan
;;;; geçer; yeni dosyayı public yazıcı yazar.  Kayıtların geçerliliğine bu
;;;; dosya karar vermez.

(load (merge-pathnames "ortak.lisp" *load-truename*))
(setf *komut* "kanit-ekle")

(defun nesne (&rest plist)
  (let ((table (make-hash-table :test #'equal)))
    (loop for (key value) on plist by #'cddr do (setf (gethash key table) value))
    table))

(defun ortak-alanlar (id kind source scope)
  (list "id" id "source-kind" kind "source-id" source "review-mode" "manual"
        "scope" scope "assumptions" :null))

(defun bos-paket (name kind source)
  (nesne "format" "reverse-review-package/1"
         "header" (apply #'nesne "title" (format nil "İnceleme: ~A" name)
                         (ortak-alanlar "RAPOR" kind source name))
         "claims" #() "evidence" #() "runs" #()))

(defun octets (text) (sb-ext:string-to-octets text :external-format :utf-8))

(defun coz (octets)
  (uiop:symbol-call '#:reverse-json '#:decode-review-package octets))

(defun agac (octets)
  "COZ'den geçmiş OCTETS'in JSON ağacı."
  (uiop:symbol-call '#:shasht '#:read-json*
                    :stream (sb-ext:octets-to-string octets :external-format :utf-8)
                    :single-value t :null-value :null
                    :array-format :vector :object-format :hash-table))

(defun yeni-id (prefix used)
  (loop for n from 1
        for id = (format nil "~A-~D" prefix n)
        unless (member id used :test #'string=) return id))

(defun ekle (tree path sha256 size tool verdict statement kind source)
  "TREE'ye kanıtı ekler; yeni iddianın sahibi KIND ve SOURCE'tur.  İddia ve kanıt kimliklerini döndürür."
  (flet ((field (name object) (gethash name object))
         (add (name object value)
           (setf (gethash name object)
                 (concatenate 'vector (gethash name object) (list value)))))
    (let* ((claims (field "claims" tree))
           (evidence (field "evidence" tree))
           ;; Kimlikler rapor başlığı, iddia, kanıt ve koşumlar arasında tektir.
           (used (append (list (field "id" (field "header" tree)))
                         (map 'list (lambda (x) (field "id" x)) claims)
                         (map 'list (lambda (x) (field "id" x)) evidence)
                         (map 'list (lambda (x) (field "run-id" x)) (field "runs" tree))))
           (claim (find statement claims :test #'string=
                                         :key (lambda (x) (field "statement" x))))
           (evidence-id (yeni-id "KANIT" used))
           (detail (format nil "araç=~A; bayt=~A; sha256=~A" tool size sha256)))
      (when (and claim
                 (find-if (lambda (x)
                            (and (string= (field "claim-id" x) (field "id" claim))
                                 (string= (field "detail" x) detail)
                                 (equalp (field "artifact-refs" x) (vector path))))
                          evidence))
        (dur "bu dosya bu iddiaya zaten eklenmiş: ~A" path))
      (unless claim
        (setf claim (apply #'nesne "statement" statement "evidence-ids" #()
                           (ortak-alanlar (yeni-id "IDDIA" used) kind source
                                          (field "scope" (field "header" tree)))))
        (add "claims" tree claim))
      (add "evidence-ids" claim evidence-id)
      (add "evidence" tree
           (apply #'nesne "claim-id" (field "id" claim) "kind" "observation"
                  "execution" "ran" "verdict" verdict "detail" detail
                  "artifact-refs" (vector path) "test-id" :null
                  "verification-run-id" :null "proof-model" :null
                  "proof-check-kind" :null "assessment-stance" :null
                  (ortak-alanlar evidence-id "tool" tool path)))
      (values (field "id" claim) evidence-id))))

(destructuring-bind (repo deps package output path sha256 size tool verdict statement
                     kind source)
    (rest sb-ext:*posix-argv*)
  (yukle repo deps)
  (call-with-paket-hatasi
   (lambda ()
     (let ((tree (if (probe-file (sb-ext:parse-native-namestring package))
                     (let ((octets (uiop:with-input-file
                                       (in (sb-ext:parse-native-namestring package)
                                           :element-type '(unsigned-byte 8))
                                     (let ((v (make-array (file-length in)
                                                          :element-type '(unsigned-byte 8))))
                                       (read-sequence v in)
                                       v))))
                       (coz octets)
                       (agac octets))
                     (bos-paket (file-namestring package) kind source))))
       (multiple-value-bind (claim-id evidence-id)
           (ekle tree path sha256 size tool verdict statement kind source)
         (multiple-value-call
             (lambda (&rest records)
               ;; Rapor kurulamayan paket yazılmaz.
               (apply #'uiop:symbol-call '#:reverse '#:build-report-model records)
               (apply #'uiop:symbol-call '#:reverse-json '#:write-review-package-file
                      (sb-ext:parse-native-namestring output) records))
           (coz (octets (uiop:symbol-call '#:shasht '#:write-json* tree
                                          :stream nil :pretty nil :null-values '(:null)))))
         (format t "eklendi: ~A, ~A (~A)~%" claim-id evidence-id
                 (tek-satir path)))))))
