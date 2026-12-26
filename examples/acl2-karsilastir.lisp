;;;; examples/acl2-karsilastir.lisp — ACL2 modelini gerçek kodla karşılaştırır.
;;;;
;;;; proofs/siniflandirma.lisp'teki model tanımlarını (teoremleri değil) olağan
;;;; Common Lisp olarak yükler; aynı kanıt listelerini modele ve src/'deki
;;;; işlevlere verir.  ACL2 gerekmez.  Bu bir testtir, ispat değildir.
;;;;
;;;; Ayrıca modelin "geçerli kanıt" biçimlerinin gerçek doğrulayıcının kabul
;;;; ettikleriyle aynı olduğunu denetler.
;;;;
;;;;   examples/acl2-ornegi.sh çağırır: ... --end-toplevel-options REPO/ DEPS/ KİTAP

(load (merge-pathnames "../tools/ortak.lisp" *load-truename*))
(setf *komut* "acl2-karsilastir")

;;; Kitabın kullandığı ACL2 adlarının Common Lisp karşılıkları.
(defpackage "ACL2" (:use #:cl))
(defmacro acl2::defconst (name value) `(defparameter ,name ,value))
(defmacro acl2::defthm (&rest ignored) (declare (ignore ignored)) nil)
(defmacro acl2::local (&rest ignored) (declare (ignore ignored)) nil)
(defun acl2::member-equal (x l) (member x l :test #'equal))

(defparameter *seed* 20261225)
(defparameter *contexts* '(:complete-with-assumptions :complete-not-applicable))

(defun gercek (records context)
  "src/'nin tuple'ı ve etiketi; geçersiz tuple condition'ı :INVALID olur."
  (multiple-value-bind (kind execution verdict)
      (uiop:symbol-call '#:reverse '#:select-classification-tuple records)
    (list (list kind execution verdict)
          (handler-case (uiop:symbol-call '#:reverse '#:derive-display-label
                                          kind execution verdict context)
            (error (condition)
              (if (typep condition (uiop:find-symbol* '#:invalid-display-label-tuple
                                                      '#:reverse))
                  :invalid
                  (error condition)))))))

(defun gecerli-p (kind execution verdict)
  "Gerçek doğrulayıcı, diğer alanları geçerli olan bu üçlüyü kabul ediyor mu?"
  (let* ((proof (eq kind :proof)) (ran (eq execution :ran))
         (record (uiop:symbol-call
                  '#:reverse '#:make-evidence-record
                  :id "K" :source-kind (if (eq kind :model-assessment) :model :tool)
                  :source-id "arac" :review-mode :manual :scope "kapsam"
                  :assumptions (if proof (vector "varsayım") :not-applicable)
                  :claim-id "I" :kind kind :execution execution :verdict verdict
                  :detail "ayrıntı" :artifact-refs (vector "a.txt")
                  :test-id (if (eq kind :test) "T" :not-applicable)
                  :verification-run-id (if (and ran (or proof (eq kind :test)))
                                           "R" :not-applicable)
                  :proof-model (if proof "model" :not-applicable)
                  :proof-check-kind (if (and proof ran) :checker-run :not-applicable)
                  :assessment-stance (if (eq kind :model-assessment)
                                         :supports :not-applicable))))
    (zerop (length (nth-value 1 (uiop:symbol-call '#:reverse '#:validate-evidence-record
                                                  record))))))

(defun check-shapes (shapes)
  (dolist (kind '(:observation :test :proof :model-assessment))
    (dolist (execution '(:ran :not-run))
      (dolist (verdict '(:supported :contradicted :inconclusive :unresolved))
        (unless (eq (gecerli-p kind execution verdict)
                    (and (member (list kind execution verdict) shapes :test #'equal) t))
          (format t "FARKLI: geçerli kanıt biçimi: ~S~%" (list kind execution verdict))
          (finish-output)
          (sb-ext:exit :code 3 :abort t))))))

(defun model (shapes context)
  (list (uiop:symbol-call '#:acl2 '#:rv-select shapes)
        (uiop:symbol-call '#:acl2 '#:rv-classify shapes context)))

(let ((repo (second sb-ext:*posix-argv*)) (deps (third sb-ext:*posix-argv*))
      (book (fourth sb-ext:*posix-argv*)) (count 0) (labels '()))
  (yukle repo deps)
  (handler-bind ((warning #'muffle-warning))
    (let ((*package* *package*)) (load book :external-format :utf-8)))
  (let* ((shapes (symbol-value (uiop:find-symbol* '#:*rv-shapes* '#:acl2)))
         (records (mapcar (lambda (shape)
                            (uiop:symbol-call '#:reverse '#:make-evidence-record
                                              :kind (first shape) :execution (second shape)
                                              :verdict (third shape)))
                          shapes))
         (state (sb-ext:seed-random-state *seed*)))
    (check-shapes shapes)
    (flet ((check (indices)
             (let ((s (mapcar (lambda (i) (nth i shapes)) indices))
                   (r (mapcar (lambda (i) (nth i records)) indices)))
               (dolist (context *contexts*)
                 (let ((left (gercek r context)) (right (model s context)))
                   (incf count)
                   (pushnew (second left) labels)
                   (unless (equal left right)
                     (format t "FARKLI (seed ~D, deneme ~D): ~S ~S~%  src:   ~S~%  model: ~S~%"
                             *seed* count s context left right)
                     (finish-output)
                     (sb-ext:exit :code 3 :abort t)))))))
      (labels ((all (length prefix)
                 (if (zerop length)
                     (check prefix)
                     (dotimes (i (length shapes)) (all (1- length) (cons i prefix))))))
        (loop for length from 0 to 4 do (all length '())))
      (loop repeat 20000
            do (check (loop repeat (+ 5 (random 60 state))
                            collect (random (length shapes) state))))))
  (format t "aynı: ~D karşılaştırma (uzunluğu 4'e kadar bütün listeler, 5–64 arası 20000 ~
             rastgele liste, seed ~D); görülen etiketler:~{ ~(~A~)~}~%"
          count *seed* (sort labels #'string<)))
