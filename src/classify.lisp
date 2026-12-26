;;;; src/classify.lisp — `classify-claim` ve S3 condition türleri.
;;;;
;;;; Sözleşme: contracts/MANUAL-CORE.md §3.4, §4.3, §6 ve §7.2. Donmuş
;;;; yorumlar: governance/DECISIONS.md S-0008 + S-0008-A1 (P-0009).
;;;; Kapı adımları (1–10) sırayla, her adımda girdiler kendi sırasıyla ve her
;;;; girdinin bütün kontrolleri sonraki girdiden önce tamamlanır; ilk kusur
;;;; tek condition'ı belirler. Seçim adımları (11–17) condition üretmez.

(in-package #:reverse)

;;; ---------------------------------------------------------------------------
;;; Condition türleri (S-0008 kapsam 4). Hepsi private'tır ve
;;; `manual-contract-error` alt sınıfıdır. Slotlar yalnız reader taşır.
;;; `invalid-record-type` S2'de (src/records.lisp) tanımlıdır.

(define-condition size-limit-exceeded (manual-contract-error)
  ((collection :initarg :collection :reader size-limit-exceeded-collection)))

(define-condition global-id-collision (manual-contract-error)
  ((id :initarg :id :reader global-id-collision-id)))

(define-condition invalid-claim-record (manual-contract-error)
  ((diagnostics :initarg :diagnostics :reader invalid-claim-record-diagnostics)))

(define-condition unknown-evidence-reference (manual-contract-error)
  ((evidence-id :initarg :evidence-id
                :reader unknown-evidence-reference-evidence-id)))

(define-condition evidence-claim-mismatch (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader evidence-claim-mismatch-evidence-id)
   (claim-id :initarg :claim-id :reader evidence-claim-mismatch-claim-id)
   (evidence-claim-id :initarg :evidence-claim-id
                      :reader evidence-claim-mismatch-evidence-claim-id)))

(define-condition invalid-evidence-record (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader invalid-evidence-record-evidence-id)
   (diagnostics :initarg :diagnostics :reader invalid-evidence-record-diagnostics)))

(define-condition incomplete-verification-run (manual-contract-error)
  ((evidence-id :initarg :evidence-id
                :reader incomplete-verification-run-evidence-id)
   (run-id :initarg :run-id :reader incomplete-verification-run-run-id)
   (diagnostics :initarg :diagnostics
                :reader incomplete-verification-run-diagnostics)))

(define-condition malformed-verification-run-stamp (manual-contract-error)
  ((evidence-id :initarg :evidence-id
                :reader malformed-verification-run-stamp-evidence-id)
   (run-id :initarg :run-id :reader malformed-verification-run-stamp-run-id)
   (diagnostics :initarg :diagnostics
                :reader malformed-verification-run-stamp-diagnostics)))

(define-condition invalid-verification-run-record (manual-contract-error)
  ((evidence-id :initarg :evidence-id
                :reader invalid-verification-run-record-evidence-id)
   (run-id :initarg :run-id :reader invalid-verification-run-record-run-id)
   (diagnostics :initarg :diagnostics
                :reader invalid-verification-run-record-diagnostics)))

(define-condition test-run-verdict-mismatch (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader test-run-verdict-mismatch-evidence-id)
   (run-id :initarg :run-id :reader test-run-verdict-mismatch-run-id)
   (verdict :initarg :verdict :reader test-run-verdict-mismatch-verdict)
   (exit-code :initarg :exit-code :reader test-run-verdict-mismatch-exit-code)
   (failure-code :initarg :failure-code
                 :reader test-run-verdict-mismatch-failure-code)))

(define-condition proof-run-verdict-mismatch (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader proof-run-verdict-mismatch-evidence-id)
   (run-id :initarg :run-id :reader proof-run-verdict-mismatch-run-id)
   (verdict :initarg :verdict :reader proof-run-verdict-mismatch-verdict)
   (exit-code :initarg :exit-code :reader proof-run-verdict-mismatch-exit-code)
   (failure-code :initarg :failure-code
                 :reader proof-run-verdict-mismatch-failure-code)))

(define-condition proof-context-mismatch (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader proof-context-mismatch-evidence-id)
   (context-state :initarg :context-state
                  :reader proof-context-mismatch-context-state)))

;;; ---------------------------------------------------------------------------
;;; Sabitler

(defparameter +collection-limit+ 4096
  "Contract §2.4: bir koleksiyondaki en çok eleman sayısı.")

(defparameter +run-stamp-missing-codes+
  '(:missing-exact-commit :missing-sbcl-version :missing-platform
    :missing-profile :missing-fasl-cache-directory)
  "Beş koşum damgasının eksik kodları (contract §3.4, §4.2).")

(defparameter +run-stamp-malformed-codes+
  '(:malformed-exact-commit :malformed-sbcl-version :malformed-platform
    :malformed-profile :malformed-fasl-cache-directory)
  "Beş koşum damgasının bozuk kodları (contract §3.4, §4.2).")

;;; ---------------------------------------------------------------------------
;;; Kapı adımları 1–4: argüman ve koleksiyon yapısı

(defun check-argument-types (claim evidence runs)
  "Adım 1: sırasıyla claim türü, evidence vektörü, run vektörü."
  (unless (claim-record-p claim) (error 'invalid-record-type))
  (unless (typep evidence 'vector) (error 'invalid-record-type))
  (unless (typep runs 'vector) (error 'invalid-record-type)))

(defun check-collection-sizes (evidence runs)
  "Adım 2: önce evidence, sonra run vektörü."
  (when (> (length evidence) +collection-limit+)
    (error 'size-limit-exceeded :collection :evidence))
  (when (> (length runs) +collection-limit+)
    (error 'size-limit-exceeded :collection :runs)))

(defun check-element-types (evidence runs)
  "Adım 3: evidence elemanları vektör sırasıyla, sonra run elemanları."
  (loop for item across evidence
        unless (evidence-record-p item) do (error 'invalid-record-type))
  (loop for item across runs
        unless (verification-run-record-p item) do (error 'invalid-record-type)))

(defun check-global-ids (claim evidence runs)
  "Adım 4: claim `id`, evidence `id`'leri, run `run-id`'leri; yalnız geçerli
kimlikler katılır. Kendinden önceki bir kimliğe eşit ilk kimlik sinyallenir.
EQUAL hash testi string'lerde karakter-karakter karşılaştırmadır (`string=`)."
  (let ((seen (make-hash-table :test 'equal)))
    (flet ((visit (id)
             (when (id-p id)
               (when (gethash id seen)
                 (error 'global-id-collision :id (copy-seq id)))
               (setf (gethash id seen) t))))
      (visit (claim-record-id claim))
      (loop for record across evidence do (visit (evidence-record-id record)))
      (loop for run across runs do (visit (verification-run-record-run-id run))))))

;;; ---------------------------------------------------------------------------
;;; Kapı adımları 5–7: claim, referanslar, bağlı evidence

(defun check-claim (claim)
  "Adım 5: claim tanı vektörü boş değilse tek `invalid-claim-record`."
  (let ((diagnostics (nth-value 1 (validate-claim-record claim))))
    (when (plusp (length diagnostics))
      (error 'invalid-claim-record :diagnostics diagnostics))))

(defun claim-context-state (claim)
  "Adım 5 sonrası context: assumptions `not-applicable` ya da geçerli vektördür."
  (if (eq (claim-record-assumptions claim) :not-applicable)
      :complete-not-applicable
      :complete-with-assumptions))

(defun find-evidence (evidence reference)
  (find-if (lambda (record)
             (let ((id (evidence-record-id record)))
               (and (stringp id) (string= id reference))))
           evidence))

(defun resolve-references (claim evidence)
  "Adım 6: `evidence-ids` sırasıyla her referans için önce varlık, sonra bağ.
Bağlı evidence kayıtlarını aynı sırayla liste olarak döndürür."
  (let ((claim-id (claim-record-id claim)))
    (loop for reference across (claim-record-evidence-ids claim)
          collect (let ((record (find-evidence evidence reference)))
                    (unless record
                      (error 'unknown-evidence-reference
                             :evidence-id (copy-seq reference)))
                    (let ((evidence-claim-id (evidence-record-claim-id record)))
                      (when (and (id-p evidence-claim-id)
                                 (not (string= evidence-claim-id claim-id)))
                        (error 'evidence-claim-mismatch
                               :evidence-id (copy-seq reference)
                               :claim-id (copy-seq claim-id)
                               :evidence-claim-id (copy-seq evidence-claim-id))))
                    record))))

(defun check-bound-evidence (bound)
  "Adım 7: bağlı evidence `evidence-ids` sırasıyla doğrulanır."
  (dolist (record bound)
    (let ((diagnostics (nth-value 1 (validate-evidence-record record))))
      (when (plusp (length diagnostics))
        (error 'invalid-evidence-record
               :evidence-id (copy-seq (evidence-record-id record))
               :diagnostics diagnostics)))))

;;; ---------------------------------------------------------------------------
;;; Kapı adımları 8–10: run kapısı, run–hüküm tutarlılığı, proof context

(defun run-bearing-p (record)
  "Run kimliği taşıyan bağlı evidence: çalışmış test ve checker-run proof."
  (and (eq (evidence-record-execution record) :ran)
       (or (eq (evidence-record-kind record) :test)
           (and (eq (evidence-record-kind record) :proof)
                (eq (evidence-record-proof-check-kind record) :checker-run)))))

(defun find-run (runs run-id)
  (find-if (lambda (run)
             (let ((id (verification-run-record-run-id run)))
               (and (stringp id) (string= id run-id))))
           runs))

(defun diagnostics-contain-code-p (diagnostics codes)
  (some (lambda (diagnostic) (member-eq-p (diagnostic-code diagnostic) codes))
        diagnostics))

(defun gate-referenced-runs (bound runs)
  "Adım 8: run taşıyan bağlı evidence sırasıyla §3.4 run kapısı.
Geçen (evidence . run) çiftlerini aynı sırayla döndürür."
  (loop for record in bound
        when (run-bearing-p record)
          collect (let* ((run-id (evidence-record-verification-run-id record))
                         (run (find-run runs run-id)))
                    (flet ((fail (type diagnostics)
                             (error type
                                    :evidence-id (copy-seq (evidence-record-id record))
                                    :run-id (copy-seq run-id)
                                    :diagnostics diagnostics)))
                      (unless run
                        (fail 'incomplete-verification-run (make-array 0)))
                      (let ((diagnostics (nth-value 1 (validate-run-record run))))
                        (cond ((diagnostics-contain-code-p diagnostics
                                                           +run-stamp-missing-codes+)
                               (fail 'incomplete-verification-run diagnostics))
                              ((diagnostics-contain-code-p diagnostics
                                                           +run-stamp-malformed-codes+)
                               (fail 'malformed-verification-run-stamp diagnostics))
                              ((plusp (length diagnostics))
                               (fail 'invalid-verification-run-record diagnostics))))
                      (cons record run)))))

(defun run-verdict-consistent-p (verdict run)
  "Contract §3.4 eşlemesi. Run kapısından geçmiş run'da exit-code tamsayı,
failure-code keyword'dür; çalışmış test/proof verdict'i üç değerden biridir."
  (let ((exit-code (verification-run-record-exit-code run))
        (failure-code (verification-run-record-failure-code run)))
    (ecase verdict
      (:supported (and (zerop exit-code) (eq failure-code :not-applicable)))
      (:contradicted (and (not (zerop exit-code))
                          (not (eq failure-code :not-applicable))))
      (:inconclusive t))))

(defun check-run-verdicts (pairs)
  "Adım 9: adım 8 ile aynı sıra."
  (loop for (record . run) in pairs
        unless (run-verdict-consistent-p (evidence-record-verdict record) run)
          do (error (if (eq (evidence-record-kind record) :test)
                        'test-run-verdict-mismatch
                        'proof-run-verdict-mismatch)
                    :evidence-id (copy-seq (evidence-record-id record))
                    :run-id (copy-seq (verification-run-record-run-id run))
                    :verdict (evidence-record-verdict record)
                    :exit-code (verification-run-record-exit-code run)
                    :failure-code (verification-run-record-failure-code run))))

(defun supported-ran-proof-p (record)
  (and (eq (evidence-record-kind record) :proof)
       (eq (evidence-record-execution record) :ran)
       (eq (evidence-record-verdict record) :supported)))

(defun check-proof-context (bound context-state)
  "Adım 10: payload `evidence-ids` sırasındaki ilk proof/ran/supported'dır."
  (unless (eq context-state :complete-with-assumptions)
    (let ((proof (find-if #'supported-ran-proof-p bound)))
      (when proof
        (error 'proof-context-mismatch
               :evidence-id (copy-seq (evidence-record-id proof))
               :context-state context-state)))))

;;; ---------------------------------------------------------------------------
;;; Seçim adımları 12–17

(defun first-kind-by-priority (records priority)
  "PRIORITY sırasında RECORDS içinde bulunan ilk evidence türü."
  (find-if (lambda (kind) (find kind records :key #'evidence-record-kind :test #'eq))
           priority))

(defun select-classification-tuple (bound)
  "Adım 12–17: (values kind-state execution-state verdict-state)."
  (flet ((technical-p (record)
           (member-eq-p (evidence-record-kind record) '(:observation :test :proof)))
         (ran-p (record)
           (eq (evidence-record-execution record) :ran)))
    (let* ((ran-technical (remove-if-not (lambda (record)
                                           (and (technical-p record) (ran-p record)))
                                         bound))
           (contradicted (remove :contradicted ran-technical
                                 :key #'evidence-record-verdict :test-not #'eq))
           (supported (remove :supported ran-technical
                              :key #'evidence-record-verdict :test-not #'eq))
           (ran-model-p (find-if (lambda (record)
                                   (and (eq (evidence-record-kind record)
                                            :model-assessment)
                                        (ran-p record)))
                                 bound))
           (not-run-technical (remove-if-not (lambda (record)
                                               (and (technical-p record)
                                                    (not (ran-p record))))
                                             bound)))
      (cond (contradicted
             (values (first-kind-by-priority contradicted '(:proof :test :observation))
                     :ran :contradicted))
            (supported
             (values (first-kind-by-priority supported '(:proof :test :observation))
                     :ran :supported))
            (ran-technical
             (values (first-kind-by-priority ran-technical '(:proof :test :observation))
                     :ran :inconclusive))
            (ran-model-p
             (values :model-assessment :ran :inconclusive))
            (not-run-technical
             (values (first-kind-by-priority not-run-technical '(:proof :test))
                     :not-run :unresolved))
            ((null bound)
             (values :claim-only :not-run :unresolved))
            ;; Adım 7'den geçmiş her bağlı evidence yukarıdaki sınıflardan
            ;; birindedir; bu dal fallback değil, iç invariant korumasıdır.
            (t (error "Contract §6 iç invariantı: seçim satırı bulunamadı."))))))

;;; ---------------------------------------------------------------------------
;;; Public işlev

(defun classify-claim (claim evidence runs)
  "Contract §6 adım 1–18 ve §7.2: CLAIM'i EVIDENCE ve RUNS vektörlerinden
sınıflandırır. Ya fresh bir `classification-record` döndürür ya da kapı
adımlarından tam bir condition sinyaller. Argümanları değiştirmez."
  (check-argument-types claim evidence runs)
  (check-collection-sizes evidence runs)
  (check-element-types evidence runs)
  (check-global-ids claim evidence runs)
  (check-claim claim)
  (let* ((context-state (claim-context-state claim))
         (bound (resolve-references claim evidence)))
    (check-bound-evidence bound)
    (check-run-verdicts (gate-referenced-runs bound runs))
    (check-proof-context bound context-state)
    (multiple-value-bind (kind-state execution-state verdict-state)
        (select-classification-tuple bound)
      ;; Adım 18: tam bir çağrı; condition değiştirilmeden iletilir.
      (let ((display-label (derive-display-label kind-state execution-state
                                                 verdict-state context-state)))
        (make-classification-record
         :claim-id (copy-seq (claim-record-id claim))
         :kind-state kind-state
         :execution-state execution-state
         :verdict-state verdict-state
         :context-state context-state
         :display-label display-label
         :used-evidence-ids (map 'simple-vector #'copy-seq
                                 (claim-record-evidence-ids claim))
         :diagnostics (make-array 0))))))
