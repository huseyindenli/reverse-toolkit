;;;; src/report.lisp — MANUAL report-model kurulumu ve Markdown renderer.
;;;;
;;;; Sözleşme: contracts/MANUAL-CORE.md §3.6, §4.2–4.3, §7.4–7.5, §11–12.
;;;; Donmuş yorum: governance/DECISIONS.md S-0009 + A1 + A2 (P-0010).
;;;; Hiçbir public işlev girdisini değiştirmez; renderer yalnız canonical,
;;;; yeniden türetilmiş modelden byte üretir.

(in-package #:reverse)

;;; ---------------------------------------------------------------------------
;;; S4 condition türleri

(define-condition invalid-report-header (manual-contract-error)
  ((diagnostics :initarg :diagnostics :reader invalid-report-header-diagnostics)))

(define-condition invalid-report-model (manual-contract-error)
  ((diagnostics :initarg :diagnostics :reader invalid-report-model-diagnostics)))

(define-condition unsupported-render-format (manual-contract-error) ())

;;; B10 S2 (contract §4.3, §7.4 adım 8–9): PANEL composition condition'ları.

(define-condition invalid-panel-participant-count (manual-contract-error)
  ((actual-count :initarg :actual-count
                 :reader invalid-panel-participant-count-actual-count)))

(define-condition duplicate-panel-assessment (manual-contract-error)
  ((evidence-id :initarg :evidence-id :reader duplicate-panel-assessment-evidence-id)
   (claim-id :initarg :claim-id :reader duplicate-panel-assessment-claim-id)
   (source-id :initarg :source-id :reader duplicate-panel-assessment-source-id)))

(defconstant +markdown-byte-limit+ 4194304)

;;; ---------------------------------------------------------------------------
;;; Taze kopyalar ve diagnostic yardımcıları

(defun copy-contract-value (value &optional memo)
  "String/vector/diagnostic değerini taze ve cycle-safe kopyalar; atom aynıdır."
  (let ((memo (or memo (make-hash-table :test #'eq))))
    (labels ((copy-one (item)
               (cond
                 ((stringp item) (copy-seq item))
                 ((vectorp item)
                  (or (gethash item memo)
                      (let ((copy (make-array (length item))))
                        (setf (gethash item memo) copy)
                        (loop for index below (length item)
                              do (setf (aref copy index) (copy-one (aref item index))))
                        copy)))
                 ((diagnostic-p item)
                  (%make-diagnostic (diagnostic-field item)
                                    (diagnostic-code item)
                                    (copy-one (diagnostic-payload item))))
                 (t item))))
      (copy-one value))))

(defun copy-diagnostics (diagnostics)
  (copy-contract-value diagnostics))

(defun report-diagnostic (field code payload)
  (%make-diagnostic field code (copy-contract-value payload)))

(defun signal-invalid-report-model (code payload)
  (error 'invalid-report-model
         :diagnostics (vector (report-diagnostic :record code payload))))

(defun copy-common-arguments (record)
  (list :id (copy-contract-value (slot-value record 'id))
        :source-kind (slot-value record 'source-kind)
        :source-id (copy-contract-value (slot-value record 'source-id))
        :review-mode (slot-value record 'review-mode)
        :scope (copy-contract-value (slot-value record 'scope))
        :assumptions (copy-contract-value (slot-value record 'assumptions))))

(defun copy-claim (record)
  (apply #'make-claim-record
         (append (copy-common-arguments record)
                 (list :statement (copy-contract-value (claim-record-statement record))
                       :evidence-ids
                       (copy-contract-value (claim-record-evidence-ids record))))))

(defun copy-evidence (record)
  (apply #'make-evidence-record
         (append
          (copy-common-arguments record)
          (list :claim-id (copy-contract-value (evidence-record-claim-id record))
                :kind (evidence-record-kind record)
                :execution (evidence-record-execution record)
                :verdict (evidence-record-verdict record)
                :detail (copy-contract-value (evidence-record-detail record))
                :artifact-refs (copy-contract-value (evidence-record-artifact-refs record))
                :test-id (copy-contract-value (evidence-record-test-id record))
                :verification-run-id
                (copy-contract-value (evidence-record-verification-run-id record))
                :proof-model (copy-contract-value (evidence-record-proof-model record))
                :proof-check-kind (evidence-record-proof-check-kind record)
                :assessment-stance (evidence-record-assessment-stance record)))))

(defun copy-run (record)
  (make-verification-run-record
   :run-id (copy-contract-value (verification-run-record-run-id record))
   :exact-commit (copy-contract-value (verification-run-record-exact-commit record))
   :sbcl-version (copy-contract-value (verification-run-record-sbcl-version record))
   :platform (copy-contract-value (verification-run-record-platform record))
   :profile (verification-run-record-profile record)
   :fasl-cache-directory
   (copy-contract-value (verification-run-record-fasl-cache-directory record))
   :seed (verification-run-record-seed record)
   :input-version (copy-contract-value (verification-run-record-input-version record))
   :configuration-id
   (copy-contract-value (verification-run-record-configuration-id record))
   :metrics (copy-contract-value (verification-run-record-metrics record))
   :exit-code (verification-run-record-exit-code record)
   :failure-code (verification-run-record-failure-code record)))

(defun copy-classification (record)
  (make-classification-record
   :claim-id (copy-contract-value (classification-record-claim-id record))
   :kind-state (classification-record-kind-state record)
   :execution-state (classification-record-execution-state record)
   :verdict-state (classification-record-verdict-state record)
   :context-state (classification-record-context-state record)
   :display-label (classification-record-display-label record)
   :used-evidence-ids
   (copy-contract-value (classification-record-used-evidence-ids record))
   :diagnostics (copy-contract-value (classification-record-diagnostics record))))

(defun header-from-model (model)
  (make-report-header
   :id (report-model-id model)
   :source-kind (report-model-source-kind model)
   :source-id (report-model-source-id model)
   :review-mode (report-model-review-mode model)
   :scope (report-model-scope model)
   :assumptions (report-model-assumptions model)
   :title (report-model-title model)))

;;; ---------------------------------------------------------------------------
;;; Guard'lı identity ve güvenli equality

(defun identity= (left right)
  (and (id-p left) (id-p right) (string= left right)))

(defun identity-or-marker (value)
  (if (id-p value) (copy-seq value) :invalid-identity))

(defun identity-member-p (identity sequence)
  (and (id-p identity)
       (find-if (lambda (item) (identity= identity item)) sequence)))

(defun record-values-for-equality (record)
  (typecase record
    (diagnostic
     (list (diagnostic-field record) (diagnostic-code record)
           (diagnostic-payload record)))
    (classification-record
     (list (classification-record-claim-id record)
           (classification-record-kind-state record)
           (classification-record-execution-state record)
           (classification-record-verdict-state record)
           (classification-record-context-state record)
           (classification-record-display-label record)
           (classification-record-used-evidence-ids record)
           (classification-record-diagnostics record)))
    (claim-record
     (append (common-values record)
             (list (claim-record-statement record)
                   (claim-record-evidence-ids record))))
    (evidence-record
     (append (common-values record)
             (list (evidence-record-claim-id record) (evidence-record-kind record)
                   (evidence-record-execution record) (evidence-record-verdict record)
                   (evidence-record-detail record) (evidence-record-artifact-refs record)
                   (evidence-record-test-id record)
                   (evidence-record-verification-run-id record)
                   (evidence-record-proof-model record)
                   (evidence-record-proof-check-kind record)
                   (evidence-record-assessment-stance record))))
    (verification-run-record
     (list (verification-run-record-run-id record)
           (verification-run-record-exact-commit record)
           (verification-run-record-sbcl-version record)
           (verification-run-record-platform record)
           (verification-run-record-profile record)
           (verification-run-record-fasl-cache-directory record)
           (verification-run-record-seed record)
           (verification-run-record-input-version record)
           (verification-run-record-configuration-id record)
           (verification-run-record-metrics record)
           (verification-run-record-exit-code record)
           (verification-run-record-failure-code record)))
    (report-header
     (append (common-values record) (list (report-header-title record))))
    (report-model
     (append (common-values record)
             (list (report-model-title record) (report-model-claims record)
                   (report-model-classifications record)
                   (report-model-evidence-closure record)
                   (report-model-run-closure record))))
    (t nil)))

(defun contract-value= (left right)
  "A1.1'in type-guard'lı, vector/record için cycle-safe exact eşitliği."
  (let ((visited (make-hash-table :test #'eq)))
    (labels ((seen-p (a b)
               (let ((rights (gethash a visited)))
                 (and rights (gethash b rights))))
             (mark (a b)
               (let ((rights (or (gethash a visited)
                                 (setf (gethash a visited)
                                       (make-hash-table :test #'eq)))))
                 (setf (gethash b rights) t)))
             (same (a b)
               (cond
                 ((and (stringp a) (stringp b)) (string= a b))
                 ((or (stringp a) (stringp b)) nil)
                 ((and (numberp a) (numberp b)) (= a b))
                 ((or (numberp a) (numberp b)) nil)
                 ((and (keywordp a) (keywordp b)) (eq a b))
                 ((or (keywordp a) (keywordp b)) nil)
                 ((and (vectorp a) (not (stringp a))
                       (vectorp b) (not (stringp b)))
                  (cond ((/= (length a) (length b)) nil)
                        ((seen-p a b) t)
                        (t (mark a b)
                           (loop for index below (length a)
                                 always (same (aref a index) (aref b index))))))
                 ((or (and (vectorp a) (not (stringp a)))
                      (and (vectorp b) (not (stringp b)))) nil)
                 ((and (typep a 'structure-object) (typep b 'structure-object)
                       (eq (type-of a) (type-of b)))
                  (cond ((seen-p a b) t)
                        (t (mark a b)
                           (let ((av (record-values-for-equality a))
                                 (bv (record-values-for-equality b)))
                             (and av bv (= (length av) (length bv))
                                  (every #'same av bv))))))
                 ((or (typep a 'structure-object) (typep b 'structure-object)) nil)
                 (t (eql a b)))))
      (same left right))))

;;; ---------------------------------------------------------------------------
;;; Ortak global-id ve lookup yardımcıları

(defun first-global-collision (header claims evidence runs)
  "Header, claims, evidence, runs sırasında ikinci occurrence'ı ilk görülen id."
  (let ((seen (make-hash-table :test #'equal)))
    (labels ((visit (id)
               (when (id-p id)
                 (when (gethash id seen) (return-from first-global-collision id))
                 (setf (gethash id seen) t))))
      (visit (report-header-id header))
      (loop for record across claims do (visit (claim-record-id record)))
      (loop for record across evidence do (visit (evidence-record-id record)))
      (loop for record across runs do (visit (verification-run-record-run-id record))))
    nil))

(defun find-evidence-by-identity (evidence identity)
  (and (id-p identity)
       (find-if (lambda (record) (identity= (evidence-record-id record) identity))
                evidence)))

(defun find-run-by-identity (runs identity)
  (and (id-p identity)
       (find-if (lambda (record)
                  (identity= (verification-run-record-run-id record) identity))
                runs)))

;;; ---------------------------------------------------------------------------
;;; `build-report-model` kapıları ve closure kurulumu

(defun build-check-types (header claims evidence runs)
  (unless (report-header-p header) (error 'invalid-record-type))
  (unless (vectorp claims) (error 'invalid-record-type))
  (unless (vectorp evidence) (error 'invalid-record-type))
  (unless (vectorp runs) (error 'invalid-record-type)))

(defun build-check-sizes (claims evidence runs)
  (when (> (length claims) +collection-limit+)
    (error 'size-limit-exceeded :collection :claims))
  (when (> (length evidence) +collection-limit+)
    (error 'size-limit-exceeded :collection :evidence))
  (when (> (length runs) +collection-limit+)
    (error 'size-limit-exceeded :collection :runs)))

(defun build-check-elements (claims evidence runs)
  (loop for item across claims
        unless (claim-record-p item) do (error 'invalid-record-type))
  (loop for item across evidence
        unless (evidence-record-p item) do (error 'invalid-record-type))
  (loop for item across runs
        unless (verification-run-record-p item) do (error 'invalid-record-type)))

(defun build-check-global-ids (header claims evidence runs)
  (let ((id (first-global-collision header claims evidence runs)))
    (when id (error 'global-id-collision :id (copy-seq id)))))

(defun build-check-header (header)
  (let ((diagnostics (nth-value 1 (validate-report-header header))))
    (when (plusp (length diagnostics))
      (error 'invalid-report-header :diagnostics (copy-diagnostics diagnostics)))))

(defun original-evidence-closure (claims evidence)
  (let ((closure '()))
    (loop for claim across claims do
      (let ((ids (claim-record-evidence-ids claim)))
        (when (vectorp ids)
          (loop for identity across ids
                when (id-p identity)
                  do (let ((record (find-evidence-by-identity evidence identity)))
                       (when (and record (not (member record closure :test #'eq)))
                         (setf closure (nconc closure (list record)))))))))
    closure))

(defun original-run-closure (evidence-closure runs)
  (let ((closure '()))
    (dolist (record evidence-closure)
      (let ((identity (evidence-record-verification-run-id record)))
        (when (id-p identity)
          (let ((run (find-run-by-identity runs identity)))
            (when (and run (not (member run closure :test #'eq)))
              (setf closure (nconc closure (list run))))))))
    closure))

;;; PANEL composition (contract §2.1.2, §3.6, §7.4 adım 8–9). Closure liste
;;; veya vektör olabilir; sıra closure sırasıdır.

(defun panel-participants (closure)
  "Closure'daki model-assessment source-id'leri; exact string, ilk-görünüm sırası."
  (let ((participants '()))
    (map nil (lambda (record)
               (when (eq (evidence-record-kind record) :model-assessment)
                 (let ((source-id (evidence-record-source-id record)))
                   (unless (member source-id participants :test #'string=)
                     (setf participants (nconc participants (list source-id)))))))
         closure)
    participants))

(defun claim-panel-assessments (classification closure)
  "Claim `used-evidence-ids` sırasındaki model-assessment kayıtları."
  (loop for identity across (classification-record-used-evidence-ids classification)
        for record = (find-evidence-by-identity closure identity)
        when (eq (evidence-record-kind record) :model-assessment)
          collect record))

(defun build-check-panel-participants (header closure)
  "Adım 8: header `panel` ise distinct participant sayısı 1 veya 2."
  (when (eq (report-header-review-mode header) :panel)
    (let ((count (length (panel-participants closure))))
      (unless (<= 1 count 2)
        (error 'invalid-panel-participant-count :actual-count count)))))

(defun build-check-panel-duplicates (header claims classifications closure)
  "Adım 9: header `panel` ise aynı claim/source-id için ikinci assessment."
  (when (eq (report-header-review-mode header) :panel)
    (loop for claim across claims
          for classification across classifications do
      (let ((seen '()))
        (dolist (record (claim-panel-assessments classification closure))
          (let ((source-id (evidence-record-source-id record)))
            (when (member source-id seen :test #'string=)
              (error 'duplicate-panel-assessment
                     :evidence-id (copy-seq (evidence-record-id record))
                     :claim-id (copy-seq (claim-record-id claim))
                     :source-id (copy-seq source-id)))
            (push source-id seen)))))))

(defun first-record-not-in-closure (input closure)
  (loop for record across input
        for index from 0
        unless (member record closure :test #'eq)
          do (return (values record index))))

(defun build-report-model (report-header claims evidence runs)
  "Contract §7.4: canonical report-model'i kurar; caller classification almaz."
  (build-check-types report-header claims evidence runs)
  (build-check-sizes claims evidence runs)
  (build-check-elements claims evidence runs)
  (build-check-global-ids report-header claims evidence runs)
  (build-check-header report-header)
  (let ((classifications
          (map 'simple-vector
               (lambda (claim) (classify-claim claim evidence runs))
               claims)))
    (let ((evidence-closure (original-evidence-closure claims evidence)))
      (multiple-value-bind (orphan orphan-index)
          (first-record-not-in-closure evidence evidence-closure)
        (when orphan
          (signal-invalid-report-model
           :orphan-evidence-record
           (vector (identity-or-marker (evidence-record-id orphan)) orphan-index))))
      (build-check-panel-participants report-header evidence-closure)
      (build-check-panel-duplicates report-header claims classifications
                                    evidence-closure)
      (let ((run-closure (original-run-closure evidence-closure runs)))
        (multiple-value-bind (unreferenced run-index)
            (first-record-not-in-closure runs run-closure)
          (when unreferenced
            (signal-invalid-report-model
             :unreferenced-run-record
             (vector (identity-or-marker
                      (verification-run-record-run-id unreferenced))
                     run-index))))
        (apply #'make-report-model
               (append (copy-common-arguments report-header)
                       (list :title (copy-contract-value
                                     (report-header-title report-header))
                             :claims (map 'simple-vector #'copy-claim claims)
                             :classifications
                             (map 'simple-vector #'copy-classification classifications)
                             :evidence-closure
                             (map 'simple-vector #'copy-evidence evidence-closure)
                             :run-closure
                             (map 'simple-vector #'copy-run run-closure))))))))

;;; ---------------------------------------------------------------------------
;;; Render adım 3: model yapısı

(defun render-shape-diagnostic (field code payload)
  (error 'invalid-report-model
         :diagnostics (vector (report-diagnostic field code payload))))

(defun render-check-structure (model)
  ;; 3a: başlık
  (let ((diagnostics (nth-value 1 (validate-report-header (header-from-model model)))))
    (when (plusp (length diagnostics))
      (error 'invalid-report-model :diagnostics (copy-diagnostics diagnostics))))
  ;; 3b: field-major, type then limit
  (dolist (entry (list (cons :claims (report-model-claims model))
                       (cons :classifications (report-model-classifications model))
                       (cons :evidence-closure (report-model-evidence-closure model))
                       (cons :run-closure (report-model-run-closure model))))
    (unless (vectorp (cdr entry))
      (render-shape-diagnostic (car entry) :invalid-record-type :not-applicable))
    (when (> (length (cdr entry)) +collection-limit+)
      (render-shape-diagnostic (car entry) :size-limit-exceeded :not-applicable)))
  ;; 3c: field then input index
  (dolist (entry (list (list :claims (report-model-claims model) #'claim-record-p)
                       (list :classifications (report-model-classifications model)
                             #'classification-record-p)
                       (list :evidence-closure (report-model-evidence-closure model)
                             #'evidence-record-p)
                       (list :run-closure (report-model-run-closure model)
                             #'verification-run-record-p)))
    (loop for item across (second entry)
          for index from 0
          unless (funcall (third entry) item)
            do (render-shape-diagnostic (first entry) :invalid-record-type index)))
  ;; 3d: global ids; non-identity değerler katılmaz
  (let ((id (first-global-collision (header-from-model model)
                                    (report-model-claims model)
                                    (report-model-evidence-closure model)
                                    (report-model-run-closure model))))
    (when id
      (render-shape-diagnostic :record :global-id-collision (vector id)))))

;;; ---------------------------------------------------------------------------
;;; Render adım 4–5: closure doğrulaması

(defun append-unique-identity-entry (entries identity metadata)
  (if (or (not (id-p identity))
          (find-if (lambda (entry) (identity= (first entry) identity)) entries))
      entries
      (nconc entries (list (list (copy-seq identity) metadata)))))

(defun expected-evidence-entries (claims)
  (let ((entries '()))
    (loop for claim across claims do
      (let ((ids (claim-record-evidence-ids claim)))
        (when (vectorp ids)
          (loop for identity across ids
                when (id-p identity)
                  do (setf entries
                           (append-unique-identity-entry
                            entries identity
                            (identity-or-marker (claim-record-id claim))))))))
    entries))

(defun actual-identity-sequence (records accessor)
  (loop for record across records collect (identity-or-marker (funcall accessor record))))

(defun closure-first-difference (expected actual)
  "Evidence için (values reason index expected-entry actual-id), yoksa NIL."
  (loop for index from 0 below (max (length expected) (length actual))
        for expected-entry = (nth index expected)
        for actual-id = (nth index actual)
        do (cond
             ((null expected-entry)
              (return (values :extra index nil actual-id)))
             ((null actual-id)
              (return (values :missing index expected-entry :not-applicable)))
             ((identity= (first expected-entry) actual-id))
             ((not (identity-member-p (first expected-entry) actual))
              (return (values :missing index expected-entry actual-id)))
             (t (return (values :order index expected-entry actual-id))))))

(defun render-check-evidence-closure (model)
  (let ((expected (expected-evidence-entries (report-model-claims model)))
        (actual (actual-identity-sequence (report-model-evidence-closure model)
                                          #'evidence-record-id)))
    (multiple-value-bind (reason index expected-entry actual-id)
        (closure-first-difference expected actual)
      (when reason
        (signal-invalid-report-model
         :evidence-closure-mismatch
         (vector reason index
                 (if expected-entry (second expected-entry) :not-applicable)
                 (if expected-entry (first expected-entry) :not-applicable)
                 actual-id))))))

(defun expected-run-entries (evidence-closure)
  (let ((entries '()))
    (loop for evidence across evidence-closure do
      (let ((run-id (evidence-record-verification-run-id evidence)))
        (when (id-p run-id)
          (setf entries
                (append-unique-identity-entry
                 entries run-id (identity-or-marker (evidence-record-id evidence)))))))
    entries))

(defun render-check-run-closure (model)
  (let* ((expected (expected-run-entries (report-model-evidence-closure model)))
         (actual (actual-identity-sequence (report-model-run-closure model)
                                           #'verification-run-record-run-id)))
    ;; Unknown her order mismatch'ten önce gelir.
    (dolist (entry expected)
      (unless (identity-member-p (first entry) actual)
        (signal-invalid-report-model
         :unknown-run-reference (vector (second entry) (first entry)))))
    (loop for index from 0 below (max (length expected) (length actual))
          for expected-entry = (nth index expected)
          for actual-id = (nth index actual)
          do (cond
               ((null expected-entry)
                (signal-invalid-report-model
                 :run-closure-mismatch
                 (vector :extra index :not-applicable :not-applicable actual-id)))
               ((identity= (first expected-entry) actual-id))
               (t
                (signal-invalid-report-model
                 :run-closure-mismatch
                 (vector :order index (second expected-entry)
                         (first expected-entry) actual-id)))))))

;;; ---------------------------------------------------------------------------
;;; Render adım 6–7: re-derivation ve classification karşılaştırma

(defun condition-payload-vector (condition)
  "S-0008 slot tablosunun exact sırası; erişilebilir 13 S3 condition ve iki
PANEL composition condition'ı (contract §7.5 adım 6, 15 kod)."
  (typecase condition
    (invalid-record-type (make-array 0))
    (size-limit-exceeded
     (vector (size-limit-exceeded-collection condition)))
    (global-id-collision
     (vector (copy-contract-value (global-id-collision-id condition))))
    (invalid-claim-record
     (vector (copy-diagnostics (invalid-claim-record-diagnostics condition))))
    (unknown-evidence-reference
     (vector (copy-contract-value
              (unknown-evidence-reference-evidence-id condition))))
    (evidence-claim-mismatch
     (vector (copy-contract-value (evidence-claim-mismatch-evidence-id condition))
             (copy-contract-value (evidence-claim-mismatch-claim-id condition))
             (copy-contract-value
              (evidence-claim-mismatch-evidence-claim-id condition))))
    (invalid-evidence-record
     (vector (copy-contract-value (invalid-evidence-record-evidence-id condition))
             (copy-diagnostics (invalid-evidence-record-diagnostics condition))))
    (incomplete-verification-run
     (vector (copy-contract-value (incomplete-verification-run-evidence-id condition))
             (copy-contract-value (incomplete-verification-run-run-id condition))
             (copy-diagnostics (incomplete-verification-run-diagnostics condition))))
    (malformed-verification-run-stamp
     (vector (copy-contract-value
              (malformed-verification-run-stamp-evidence-id condition))
             (copy-contract-value (malformed-verification-run-stamp-run-id condition))
             (copy-diagnostics
              (malformed-verification-run-stamp-diagnostics condition))))
    (invalid-verification-run-record
     (vector (copy-contract-value
              (invalid-verification-run-record-evidence-id condition))
             (copy-contract-value (invalid-verification-run-record-run-id condition))
             (copy-diagnostics
              (invalid-verification-run-record-diagnostics condition))))
    (test-run-verdict-mismatch
     (vector (copy-contract-value (test-run-verdict-mismatch-evidence-id condition))
             (copy-contract-value (test-run-verdict-mismatch-run-id condition))
             (test-run-verdict-mismatch-verdict condition)
             (test-run-verdict-mismatch-exit-code condition)
             (test-run-verdict-mismatch-failure-code condition)))
    (proof-run-verdict-mismatch
     (vector (copy-contract-value (proof-run-verdict-mismatch-evidence-id condition))
             (copy-contract-value (proof-run-verdict-mismatch-run-id condition))
             (proof-run-verdict-mismatch-verdict condition)
             (proof-run-verdict-mismatch-exit-code condition)
             (proof-run-verdict-mismatch-failure-code condition)))
    (proof-context-mismatch
     (vector (copy-contract-value (proof-context-mismatch-evidence-id condition))
             (proof-context-mismatch-context-state condition)))
    (invalid-panel-participant-count
     (vector (invalid-panel-participant-count-actual-count condition)))
    (duplicate-panel-assessment
     (vector (copy-contract-value (duplicate-panel-assessment-evidence-id condition))
             (copy-contract-value (duplicate-panel-assessment-claim-id condition))
             (copy-contract-value (duplicate-panel-assessment-source-id condition))))
    (t (error "Erişilemez render re-derivation condition'ı: ~S" (type-of condition)))))

(defun rederivation-condition-code (condition)
  "Contract §7.5 adım 6: iç condition'ın sabit allowlist'teki kararlı kodu.
Tablo literaldir (S-0010 K2); sınıf sembolü veya çalışma zamanında üretilmiş
sembol tanı verisine girmez."
  (typecase condition
    (invalid-record-type :invalid-record-type)
    (size-limit-exceeded :size-limit-exceeded)
    (global-id-collision :global-id-collision)
    (invalid-claim-record :invalid-claim-record)
    (unknown-evidence-reference :unknown-evidence-reference)
    (evidence-claim-mismatch :evidence-claim-mismatch)
    (invalid-evidence-record :invalid-evidence-record)
    (incomplete-verification-run :incomplete-verification-run)
    (malformed-verification-run-stamp :malformed-verification-run-stamp)
    (invalid-verification-run-record :invalid-verification-run-record)
    (test-run-verdict-mismatch :test-run-verdict-mismatch)
    (proof-run-verdict-mismatch :proof-run-verdict-mismatch)
    (proof-context-mismatch :proof-context-mismatch)
    (invalid-panel-participant-count :invalid-panel-participant-count)
    (duplicate-panel-assessment :duplicate-panel-assessment)
    (t (error "Erişilemez render re-derivation condition'ı: ~S" (type-of condition)))))

(defun render-canonical-model (model)
  (handler-case
      (build-report-model (header-from-model model)
                          (report-model-claims model)
                          (report-model-evidence-closure model)
                          (report-model-run-closure model))
    (manual-contract-error (condition)
      (signal-invalid-report-model
       :report-rederivation-failed
       (vector (rederivation-condition-code condition)
               (condition-payload-vector condition))))))

(defparameter +classification-fields+
  '(:claim-id :kind-state :execution-state :verdict-state :context-state
    :display-label :used-evidence-ids :diagnostics))

(defun classification-field-value (record field)
  (ecase field
    (:claim-id (classification-record-claim-id record))
    (:kind-state (classification-record-kind-state record))
    (:execution-state (classification-record-execution-state record))
    (:verdict-state (classification-record-verdict-state record))
    (:context-state (classification-record-context-state record))
    (:display-label (classification-record-display-label record))
    (:used-evidence-ids (classification-record-used-evidence-ids record))
    (:diagnostics (classification-record-diagnostics record))))

(defun render-check-classifications (model canonical)
  (let ((actual (report-model-classifications model))
        (expected (report-model-classifications canonical)))
    (unless (= (length actual) (length expected))
      (signal-invalid-report-model :claim-classification-count-mismatch
                                   :not-applicable))
    ;; Claim-id sıra kapısı.
    (loop for actual-record across actual
          for expected-record across expected
          unless (identity= (classification-record-claim-id actual-record)
                            (classification-record-claim-id expected-record))
            do (signal-invalid-report-model :claim-classification-id-mismatch
                                            :not-applicable))
    ;; Alan karşılaştırması; :claim-id bu kapıdan sonra erişilemez mismatch'tir.
    (loop for actual-record across actual
          for expected-record across expected do
      (dolist (field +classification-fields+)
        (unless (contract-value= (classification-field-value actual-record field)
                                 (classification-field-value expected-record field))
          (signal-invalid-report-model
           :classification-mismatch
           (vector (copy-seq (classification-record-claim-id expected-record)) field)))))))

;;; ---------------------------------------------------------------------------
;;; Markdown writer

(defun normalize-render-string (value)
  (with-output-to-string (out)
    (loop with length = (length value)
          for index from 0 below length
          for character = (char value index)
          do (if (char= character #\Return)
                 (progn
                   (write-char #\Newline out)
                   (when (and (< (1+ index) length)
                              (char= (char value (1+ index)) #\Newline))
                     (incf index)))
                 (write-char character out)))))

(defun fence-for (value)
  (let ((maximum 0) (current 0))
    (loop for character across value
          do (if (char= character #\`)
                 (setf current (1+ current) maximum (max maximum current))
                 (setf current 0)))
    (make-string (max 3 (1+ maximum)) :initial-element #\`)))

(defun emit-heading (stream text)
  (write-string text stream)
  (write-char #\Newline stream)
  (write-char #\Newline stream))

(defun emit-string-field (stream name value)
  (let* ((normalized (normalize-render-string value))
         (fence (fence-for normalized)))
    (format stream "~A:~%~A~%" name fence)
    (write-string normalized stream)
    (write-char #\Newline stream)
    (write-string fence stream)
    (write-char #\Newline stream)
    (write-char #\Newline stream)))

(defun emit-enum-field (stream name value)
  (format stream "~A: `~(~A~)`~%~%" name (symbol-name value)))

(defun emit-assumptions (stream value)
  (if (eq value :not-applicable)
      (emit-enum-field stream "assumptions" value)
      (loop for assumption across value
            for index from 1
            do (emit-string-field stream (format nil "assumption[~D]" index)
                                  assumption))))

(defun render-common-fields (stream record)
  (emit-string-field stream "id" (slot-value record 'id))
  (emit-enum-field stream "source-kind" (slot-value record 'source-kind))
  (emit-string-field stream "source-id" (slot-value record 'source-id))
  (emit-enum-field stream "review-mode" (slot-value record 'review-mode))
  (emit-string-field stream "scope" (slot-value record 'scope))
  (emit-assumptions stream (slot-value record 'assumptions)))

(defun render-classification-fields (stream record)
  (emit-enum-field stream "kind-state" (classification-record-kind-state record))
  (emit-enum-field stream "execution-state"
                   (classification-record-execution-state record))
  (emit-enum-field stream "verdict-state" (classification-record-verdict-state record))
  (emit-enum-field stream "context-state" (classification-record-context-state record))
  (emit-enum-field stream "display-label" (classification-record-display-label record)))

(defun emit-evidence (stream evidence model)
  ;; S-0009 §5 exact sırası.
  (emit-string-field stream "id" (evidence-record-id evidence))
  (emit-string-field stream "claim-id" (evidence-record-claim-id evidence))
  (emit-enum-field stream "kind" (evidence-record-kind evidence))
  (emit-enum-field stream "source-kind" (evidence-record-source-kind evidence))
  (emit-string-field stream "source-id" (evidence-record-source-id evidence))
  (emit-enum-field stream "review-mode" (evidence-record-review-mode evidence))
  (emit-string-field stream "scope" (evidence-record-scope evidence))
  (emit-assumptions stream (evidence-record-assumptions evidence))
  (emit-enum-field stream "execution" (evidence-record-execution evidence))
  (emit-enum-field stream "verdict" (evidence-record-verdict evidence))
  (emit-string-field stream "detail" (evidence-record-detail evidence))
  (let ((artifacts (evidence-record-artifact-refs evidence)))
    (when (vectorp artifacts)
      (loop for artifact across artifacts for index from 1
            do (emit-string-field stream (format nil "artifact-ref[~D]" index)
                                  artifact))))
  (case (evidence-record-kind evidence)
    (:test
     (emit-string-field stream "test-id" (evidence-record-test-id evidence))
     (when (eq (evidence-record-execution evidence) :ran)
       (emit-string-field stream "verification-run-id"
                          (evidence-record-verification-run-id evidence))))
    (:proof
     (emit-string-field stream "proof-model" (evidence-record-proof-model evidence))
     (emit-enum-field stream "proof-check-kind"
                      (evidence-record-proof-check-kind evidence))
     (when (eq (evidence-record-proof-check-kind evidence) :checker-run)
       (let* ((run-id (evidence-record-verification-run-id evidence))
              (run (find-run-by-identity (report-model-run-closure model) run-id)))
         (emit-string-field stream "verification-run-id" run-id)
         (emit-string-field stream "run-exact-commit"
                            (verification-run-record-exact-commit run))
         (emit-string-field stream "run-sbcl-version"
                            (verification-run-record-sbcl-version run))
         (emit-string-field stream "run-platform"
                            (verification-run-record-platform run))
         (emit-enum-field stream "run-profile" (verification-run-record-profile run))
         (emit-string-field stream "run-fasl-cache-directory"
                            (verification-run-record-fasl-cache-directory run)))))
    (:model-assessment
     (emit-enum-field stream "assessment-stance"
                      (evidence-record-assessment-stance evidence)))))

(defun panel-technical-relation (stance verdict-state)
  "Contract §2.1.2: stance ile teknik claim verdict-state'inden türetilen ilişki."
  (cond ((or (and (eq stance :supports) (eq verdict-state :contradicted))
             (and (eq stance :contradicts) (eq verdict-state :supported)))
         :conflicts)
        ((or (and (eq stance :supports) (eq verdict-state :supported))
             (and (eq stance :contradicts) (eq verdict-state :contradicted)))
         :consistent)
        (t :no-technical-verdict)))

(defun panel-claim-state (assessments)
  "Contract §3.6: claim'in assessment listesinden türetilen PANEL state."
  (ecase (length assessments)
    (0 :no-assessment)
    (1 :single-review)
    (2 (if (eq (evidence-record-assessment-stance (first assessments))
               (evidence-record-assessment-stance (second assessments)))
           :agreement
           :disagreement))))

(defun emit-panel-section (stream model)
  (let ((participants (panel-participants (report-model-evidence-closure model))))
    (emit-heading stream "## Panel")
    (emit-enum-field stream "panel-state"
                     (ecase (length participants) (1 :single-review) (2 :two-review)))
    (loop for participant in participants
          for index from 1
          do (emit-string-field stream (format nil "panel-participant[~D]" index)
                                participant))))

(defun emit-panel-assessment (stream classification model)
  (let ((assessments (claim-panel-assessments
                      classification (report-model-evidence-closure model))))
    (emit-heading stream "### Panel assessment")
    (emit-enum-field stream "panel-claim-state" (panel-claim-state assessments))
    (loop for record in assessments
          for index from 1
          for stance = (evidence-record-assessment-stance record)
          do (emit-string-field stream
                                (format nil "panel-assessment[~D]-source-id" index)
                                (evidence-record-source-id record))
             (emit-enum-field stream (format nil "panel-assessment[~D]-stance" index)
                              stance)
             (emit-enum-field stream
                              (format nil "panel-assessment[~D]-technical-relation"
                                      index)
                              (panel-technical-relation
                               stance
                               (classification-record-verdict-state classification))))))

(defun render-canonical-markdown (model)
  "MODEL canonical olmak zorundadır; public kapılar `render-report`tedir."
  (let ((raw
          (with-output-to-string (stream)
            (emit-heading stream (if (eq (report-model-review-mode model) :panel)
                                     "# reverse PANEL report"
                                     "# reverse MANUAL report"))
            (emit-heading stream "## Report")
            (render-common-fields stream model)
            (emit-string-field stream "title" (report-model-title model))
            (when (eq (report-model-review-mode model) :panel)
              (emit-panel-section stream model))
            (loop for claim across (report-model-claims model)
                  for classification across (report-model-classifications model)
                  for claim-index from 1 do
              (emit-heading stream (format nil "## Claim ~D" claim-index))
              (render-common-fields stream claim)
              (emit-string-field stream "statement" (claim-record-statement claim))
              (emit-heading stream "### Classification")
              (render-classification-fields stream classification)
              (when (eq (report-model-review-mode model) :panel)
                (emit-panel-assessment stream classification model))
              (loop for evidence-id across
                    (classification-record-used-evidence-ids classification)
                    for evidence-index from 1
                    for evidence = (find-evidence-by-identity
                                    (report-model-evidence-closure model) evidence-id)
                    do (emit-heading stream (format nil "### Evidence ~D" evidence-index))
                       (emit-evidence stream evidence model))))))
    ;; Bütün field/heading helper'ları iki LF ile biter; final blank LF kaldırılır.
    (subseq raw 0 (1- (length raw)))))

;;; ---------------------------------------------------------------------------
;;; Public renderer

(defun render-report (report-model format)
  "Contract §7.5: modeli doğrular, canonical yeniden kurar ve Markdown döndürür."
  (unless (report-model-p report-model) (error 'invalid-record-type))
  (unless (eq format :markdown) (error 'unsupported-render-format))
  (render-check-structure report-model)
  (render-check-evidence-closure report-model)
  (render-check-run-closure report-model)
  (let ((canonical (render-canonical-model report-model)))
    (render-check-classifications report-model canonical)
    (let ((markdown (render-canonical-markdown canonical)))
      (when (> (nth-value 0 (utf8-byte-length markdown)) +markdown-byte-limit+)
        (error 'size-limit-exceeded :collection :markdown))
      markdown)))
