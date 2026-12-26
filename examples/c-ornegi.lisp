;;;; examples/c-ornegi.lisp — examples/c-ornegi.sh'in Lisp tarafı.
;;;;
;;;; DIZIN/yakalama/ altındaki araç çıktılarını okur, public API ile çapraz
;;;; kontrol eder; DIZIN/sonuc.txt (ayrıntılı sonuç) ile DIZIN/paket.json'u
;;;; (inceleme paketi) yazar.  Hiçbir araç çalıştırmaz.

(require :asdf)

(defun bitir (condition)
  "Beklenmeyen her hata (ör. bozuk yakalama) tek satırla ve paket yazmadan biter."
  (flet ((reader (name)
           (ignore-errors
            (uiop:symbol-call '#:reverse-binutils name condition))))
    (format *error-output* "c-ornegi: ~(~A~)~@[: ~(~A~)~]~@[, alan: ~(~A~)~]~%"
            (type-of condition)
            (reader '#:binutils-adapter-error-code)
            (reader '#:binutils-adapter-error-field)))
  (finish-output *error-output*)
  (sb-ext:exit :code 1 :abort t))

(defvar *repo*)
(defvar *fasl*                          ; SBCL sürümleri FASL paylaşamaz
  (format nil "build/fasl/usage-~A/" (lisp-implementation-version)))
(defvar *dir*)                          ; repo köküne göre, sonunda / yok

(destructuring-bind (repo deps dir) (rest sb-ext:*posix-argv*)
  (setf *repo* repo *dir* dir)
  (asdf:initialize-source-registry
   `(:source-registry (:directory ,repo) (:tree ,deps)
                      :ignore-inherited-configuration))
  (asdf:initialize-output-translations
   `(:output-translations
     (t (,(uiop:subpathname repo *fasl*) :**/ :*.*.*))
     :ignore-inherited-configuration))
  (let ((*standard-output* (make-broadcast-stream))
        (*error-output* (make-broadcast-stream)))
    (asdf:load-system "reverse/json")
    (asdf:load-system "reverse/tool-evidence")))

(defun file-path (control &rest arguments)
  (sb-ext:parse-native-namestring
   (format nil "~A~A/~?" *repo* *dir* control arguments)))

(defun octets (control &rest arguments)
  (with-open-file (in (apply #'file-path control arguments)
                      :element-type '(unsigned-byte 8))
    (let ((result (make-array (file-length in)
                              :element-type '(unsigned-byte 8))))
      (read-sequence result in)
      result)))

(defun raw-sections ()
  "#(#(bölüm-adı ham-baytlar) ...)"
  (map 'vector
       (lambda (path)
         (let ((name (subseq (sb-ext:native-namestring path)
                             (length (sb-ext:native-namestring
                                      (file-path "yakalama/bolum/"))))))
           (vector name (octets "yakalama/bolum/~A" name))))
       (directory (merge-pathnames (make-pathname :name :wild :type :wild)
                                   (file-path "yakalama/bolum/"))
                  :resolve-symlinks nil)))

(defun header ()
  "Rapor başlığı.  Çekirdekte public başlık kurucusu yoktur; boş bir paketten okunur."
  (values
   (reverse-json:decode-review-package
    (sb-ext:string-to-octets
     "{\"format\":\"reverse-review-package/1\",
       \"header\":{\"id\":\"RAPOR-C-ORNEGI\",\"source-kind\":\"tool\",
         \"source-id\":\"examples/c-ornegi.sh\",\"review-mode\":\"manual\",
         \"scope\":\"examples/ornek.c\",\"assumptions\":null,
         \"title\":\"C örneği: derleyici ve binutils çıktılarının iç tutarlılığı\"},
       \"claims\":[],\"evidence\":[],\"runs\":[]}"
     :external-format :utf-8))))

(handler-bind ((serious-condition #'bitir))
  (destructuring-bind (optimization commit tree source-sha256 object-sha256)
      (uiop:read-file-lines (file-path "yakalama/kimlik.txt"))
    (let* ((run-id (format nil "KOSUM-C-ORNEGI-~A" optimization))
           (object-name "ornek.o")
           (level (if (string= optimization "O0") :o0 :o2))
           (toolchain "gnu-binutils-2.42-4ubuntu2.12+gcc-13.3.0-6ubuntu2~24.04.2+x86_64-linux-gnu")
           (inputs (list (octets "yakalama/objdump-d.txt")
                         (octets "yakalama/objdump-r.txt")
                         (octets "yakalama/readelf-S.txt")
                         (octets "yakalama/readelf-s.txt")
                         (octets "yakalama/nm-S.txt")
                         (raw-sections)
                         (octets "yakalama/ornek.s")))
           (result (apply #'reverse-binutils:analyze-binutils-bundle
                          (append inputs
                                  (list :run-id run-id
                                        :source-id "examples/ornek.c"
                                        :source-sha256 source-sha256
                                        :object-name object-name
                                        :object-sha256 object-sha256
                                        :optimization level
                                        :material-origin :first-party
                                        :toolchain-id toolchain))))
           (consistent (eq (getf result :status) :consistent))
           (context
             (map 'vector (lambda (entry) (coerce entry 'simple-vector))
                  `((:format "reverse-tool-evidence-binutils-context/1")
                    (:claim-id "IDDIA-1")
                    (:evidence-id "KANIT-1")
                    (:test-id "TEST-1")
                    (:review-mode :manual)
                    (:scope "examples/ornek.c")
                    (:assumptions
                     ,(vector "Araç çıktıları examples/c-ornegi.sh tarafından yakalandı."
                              (if (string= tree "temiz")
                                  "Yakalama sırasında çalışma ağacı temizdi."
                                  "Yakalama sırasında çalışma ağacında commit edilmemiş değişiklik vardı.")))
                    (:artifact-refs ,(vector (format nil "~A/yakalama" *dir*)
                                             (format nil "~A/sonuc.txt" *dir*)))
                    (:adapter-run-id ,run-id)
                    (:verification-run-id ,run-id)
                    (:exact-commit ,commit)
                    (:sbcl-version ,(lisp-implementation-version))
                    (:platform "x86-64-linux")
                    (:profile :correctness)
                    (:fasl-cache-directory ,*fasl*)
                    (:seed :not-applicable)
                    (:input-version "reverse-binutils-cross-check/1")
                    (:configuration-id "reverse-tool-evidence-binutils/1")
                    (:metrics :not-applicable)
                    (:exit-code ,(if consistent 0 1))
                    (:failure-code ,(if consistent
                                        :not-applicable
                                        :binutils-inconsistent))
                    (:source-id "examples/ornek.c")
                    (:source-sha256 ,source-sha256)
                    (:object-name ,object-name)
                    (:object-sha256 ,object-sha256)
                    (:optimization ,level)
                    (:material-origin :first-party)
                    (:toolchain-id ,toolchain)
                    (:reserved :not-applicable)))))
      (with-open-file (out (file-path "sonuc.txt") :direction :output
                                                   :if-exists :error
                                                   :external-format :utf-8)
        (with-standard-io-syntax
          (let ((*print-pretty* t) (*print-readably* nil) (*print-right-margin* 100))
            (format out "~S~%" result))))
      (multiple-value-bind (claims evidence runs)
          (apply #'reverse-tool-evidence:map-binutils-evidence
                 (append inputs (list context)))
        (reverse-json:write-review-package-file
         (file-path "paket.json") (header) claims evidence runs))
      (format t "~:[TUTARSIZ~;tutarlı~]: ~A, ~D bölüm, ~D işlev~%"
              consistent optimization
              (length (getf result :sections)) (length (getf result :functions)))
      (unless consistent
        (loop for finding across (getf result :findings)
              do (format t "  bulgu: ~(~A~) ~A ~A~%" (getf finding :check)
                         (getf finding :section) (getf finding :name))))
      (finish-output)
      (sb-ext:exit :code (if consistent 0 3) :abort t))))
