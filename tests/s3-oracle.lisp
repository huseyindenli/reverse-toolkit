;;;; tests/s3-oracle.lisp — 23 atomik şekil üzerinde kapsamlı, production'dan
;;;; bağımsız oracle (S-0008 kapsam 6.4 + S-0008-A1 F1) ve
;;;; MODEL-CONSENSUS-UPGRADE diş çifti.
;;;;
;;;; Oracle contract §6 adım 10–17'yi tek geçişli sıra-puanıyla yeniden yazar;
;;;; production'ın filtre/öncelik yardımcılarını kullanmaz. Etiket production
;;;; `derive-display-label`'dan değil, S2 TSV fixture'ından okunur.

(in-package #:reverse/tests/s3)

;;; Şekil: (kind execution verdict check-kind stance). NIL = not-applicable.
(defparameter +atomic-shapes+
  (append
   (loop for verdict in '(:supported :contradicted :inconclusive :unresolved)
         collect (list :observation :ran verdict nil nil))
   (loop for verdict in '(:supported :contradicted :inconclusive)
         collect (list :test :ran verdict nil nil))
   (loop for verdict in '(:unresolved :inconclusive)
         collect (list :test :not-run verdict nil nil))
   (loop for verdict in '(:supported :contradicted :inconclusive)
         collect (list :proof :ran verdict :checker-run nil))
   (loop for verdict in '(:supported :contradicted :inconclusive)
         collect (list :proof :ran verdict :human-check nil))
   (loop for verdict in '(:unresolved :inconclusive)
         collect (list :proof :not-run verdict nil nil))
   (loop for verdict in '(:unresolved :inconclusive)
         nconc (loop for stance in '(:supports :contradicts :uncertain)
                     collect (list :model-assessment :ran verdict nil stance))))
  "S-0008-A1 F1'in donmuş 23 atomik geçerli bağlı-evidence şekli.")

(defparameter +oracle-contexts+ '(:complete-with-assumptions :complete-not-applicable))

(defun shape-record (shape id)
  (destructuring-bind (kind execution verdict check stance) shape
    (make-ev id :kind kind :execution execution :verdict verdict
                :check (or check :not-applicable)
                :stance (or stance :not-applicable)
                :run-id (if (run-bearing-shape-p kind execution check)
                            (concatenate 'string "R" (subseq id 1))
                            :not-applicable))))

(defun shape-case-inputs (shapes context)
  "Her örnek ayrı kimlik (E1, E2, …) alır; run taşıyanın run'ı R<n>'dir ve
run vektörüne örnek sırasıyla eklenir."
  (let* ((ids (loop for index from 1 to (length shapes)
                    collect (format nil "E~D" index)))
         (records (loop for shape in shapes for id in ids
                        collect (shape-record shape id)))
         (runs (loop for shape in shapes for id in ids
                     when (destructuring-bind (kind execution verdict check stance) shape
                            (declare (ignore verdict stance))
                            (run-bearing-shape-p kind execution check))
                       collect (run-for-verdict (concatenate 'string "R" (subseq id 1))
                                                (third shape)))))
    (values (make-claim :assumptions (if (eq context :complete-with-assumptions)
                                         :with
                                         :not-applicable)
                        :evidence-ids ids)
            (coerce records 'simple-vector)
            (coerce runs 'simple-vector)
            ids)))

;;; ---------------------------------------------------------------------------
;;; Bağımsız oracle

(defparameter +oracle-rank+ '((:observation . 1) (:test . 2) (:proof . 3))
  "Teknik tür önceliği sayısal sıra olarak: büyük olan seçilir.")

(defun rank-kind (rank)
  (car (rassoc rank +oracle-rank+)))

(defun oracle-tuple (shapes)
  "Adım 12–17 tek geçişte: her sınıf için görülen en yüksek teknik sıra."
  (let ((contradicted 0) (supported 0) (ran 0) (not-run 0) (model nil))
    (dolist (shape shapes)
      (destructuring-bind (kind execution verdict check stance) shape
        (declare (ignore check stance))
        (let ((rank (or (cdr (assoc kind +oracle-rank+)) 0)))
          (cond ((zerop rank) (when (eq execution :ran) (setf model t)))
                ((eq execution :ran)
                 (setf ran (max ran rank))
                 (when (eq verdict :contradicted) (setf contradicted (max contradicted rank)))
                 (when (eq verdict :supported) (setf supported (max supported rank))))
                (t (setf not-run (max not-run rank)))))))
    (cond ((plusp contradicted) (list (rank-kind contradicted) :ran :contradicted))
          ((plusp supported) (list (rank-kind supported) :ran :supported))
          ((plusp ran) (list (rank-kind ran) :ran :inconclusive))
          (model (list :model-assessment :ran :inconclusive))
          ((plusp not-run) (list (rank-kind not-run) :not-run :unresolved))
          (t (list :claim-only :not-run :unresolved)))))

(defun tsv-label-table ()
  (let ((table (make-hash-table :test 'equal)))
    (dolist (row (reverse/tests/s2::read-tsv-oracle) table)
      (setf (gethash (subseq row 0 4) table) (fifth row)))))

(defun oracle-expected (shapes context ids labels)
  "Adım 10, sonra seçim; etiket TSV'den. TSV o tuple için condition verirse
oracle kendi tutarsızlığını :oracle-tsv-condition olarak işaretler."
  (let ((proof (position-if (lambda (shape)
                              (and (eq (first shape) :proof) (eq (second shape) :ran)
                                   (eq (third shape) :supported)))
                            shapes)))
    (if (and proof (not (eq context :complete-with-assumptions)))
        (list :signals 'reverse::proof-context-mismatch
              (list :evidence-id (nth proof ids) :context-state context))
        (destructuring-bind (kind execution verdict) (oracle-tuple shapes)
          (let ((outcome (gethash (list kind execution verdict context) labels)))
            (if (eq (first outcome) :label)
                (list :classification
                      (list "C" kind execution verdict context (second outcome)
                            (cons :vector (copy-list ids)) (list :vector)))
                (list :oracle-tsv-condition kind execution verdict context)))))))

(defun shape-sequences (length)
  "+ATOMIC-SHAPES+ üzerinde tekrar içeren bütün sıralı LENGTH-uzunluklu diziler."
  (if (zerop length)
      (list '())
      (loop for tail in (shape-sequences (1- length))
            nconc (loop for shape in +atomic-shapes+ collect (cons shape tail)))))

(defun oracle-summary (producer &key (sample-limit 3))
  "Kapsamlı alan: uzunluk 0–3 diziler × iki context. (values vaka-sayısı
uyuşmazlık-sayısı ilk-uyuşmazlıklar)."
  (let ((labels (tsv-label-table)) (cases 0) (mismatches 0) (sample '()))
    (dolist (length '(0 1 2 3))
      (dolist (shapes (shape-sequences length))
        (dolist (context +oracle-contexts+)
          (incf cases)
          (multiple-value-bind (claim evidence runs ids) (shape-case-inputs shapes context)
            (let ((problems (check-case producer (list shapes context) claim evidence runs
                                        (oracle-expected shapes context ids labels))))
              (when problems
                (incf mismatches)
                (when (< (length sample) sample-limit)
                  (push (first problems) sample))))))))
    (values cases mismatches (nreverse sample))))

;;; ---------------------------------------------------------------------------
;;; Testler

(deftest atomic-shape-domain-is-exact-and-valid
  (ok (= (length +atomic-shapes+) 23))
  (ok (= (length (remove-duplicates +atomic-shapes+ :test #'equal)) 23))
  (dolist (expected '((:observation . 4) (:test . 5) (:proof . 8) (:model-assessment . 6)))
    (ok (= (count (car expected) +atomic-shapes+ :key #'first) (cdr expected))))
  ;; Oracle girdileri production'dan önce S2 validator'larıyla geçerli olmalıdır.
  (let ((invalid '()))
    (dolist (shape +atomic-shapes+)
      (multiple-value-bind (claim evidence runs) (shape-case-inputs (list shape)
                                                                    :complete-with-assumptions)
        (declare (ignore claim))
        (unless (and (zerop (length (nth-value 1 (reverse:validate-evidence-record
                                                  (aref evidence 0)))))
                     (every (lambda (run)
                              (zerop (length (nth-value 1 (reverse::validate-run-record run)))))
                            runs))
          (push shape invalid))))
    (ok (null invalid))))

(deftest exhaustive-oracle-matches-production
  (multiple-value-bind (cases mismatches sample) (oracle-summary #'production-producer)
    (ok (= cases 25440))
    (ok (= mismatches 0))
    (ok (null sample))))

(in-package #:reverse/tests/s3-model-consensus-red)
(deftest model-consensus-upgrade-red-001
  (multiple-value-bind (cases mismatches)
      (reverse/tests/s3:oracle-summary #'reverse/tests/s3:model-consensus-upgrade-producer)
    (ok (and (= cases 25440) (= mismatches 0)))))

(in-package #:reverse/tests/s3-model-consensus-green)
(deftest model-consensus-upgrade-green-001
  (multiple-value-bind (cases mismatches)
      (reverse/tests/s3:oracle-summary #'reverse/tests/s3:production-producer)
    (ok (and (= cases 25440) (= mismatches 0)))))
