;;;; src/records.lisp — MANUAL çekirdek kayıtları ve S2 doğrulayıcıları.

(in-package #:reverse)

;;; ---------------------------------------------------------------------------
;;; Temel temsil

(defparameter +missing+ (make-symbol "MISSING")
  "Bir alanın verilmediğini gösteren private, NIL/NA dışı sentinel.")

(defconstant +not-applicable+ :not-applicable)

(defstruct (diagnostic (:constructor %make-diagnostic (field code payload)))
  (field nil :read-only t)
  (code nil :read-only t)
  (payload :not-applicable :read-only t))

(defstruct (evidence-record
            (:constructor make-evidence-record
                (&key (id +missing+) (source-kind +missing+) (source-id +missing+)
                      (review-mode +missing+) (scope +missing+) (assumptions +missing+)
                      (claim-id +missing+) (kind +missing+) (execution +missing+)
                      (verdict +missing+) (detail +missing+) (artifact-refs +missing+)
                      (test-id +missing+) (verification-run-id +missing+)
                      (proof-model +missing+) (proof-check-kind +missing+)
                      (assessment-stance +missing+))))
  (id +missing+ :read-only t)
  (source-kind +missing+ :read-only t)
  (source-id +missing+ :read-only t)
  (review-mode +missing+ :read-only t)
  (scope +missing+ :read-only t)
  (assumptions +missing+ :read-only t)
  (claim-id +missing+ :read-only t)
  (kind +missing+ :read-only t)
  (execution +missing+ :read-only t)
  (verdict +missing+ :read-only t)
  (detail +missing+ :read-only t)
  (artifact-refs +missing+ :read-only t)
  (test-id +missing+ :read-only t)
  (verification-run-id +missing+ :read-only t)
  (proof-model +missing+ :read-only t)
  (proof-check-kind +missing+ :read-only t)
  (assessment-stance +missing+ :read-only t))

(defstruct (claim-record
            (:constructor make-claim-record
                (&key (id +missing+) (source-kind +missing+) (source-id +missing+)
                      (review-mode +missing+) (scope +missing+) (assumptions +missing+)
                      (statement +missing+) (evidence-ids +missing+))))
  (id +missing+ :read-only t)
  (source-kind +missing+ :read-only t)
  (source-id +missing+ :read-only t)
  (review-mode +missing+ :read-only t)
  (scope +missing+ :read-only t)
  (assumptions +missing+ :read-only t)
  (statement +missing+ :read-only t)
  (evidence-ids +missing+ :read-only t))

(defstruct (verification-run-record
            (:constructor make-verification-run-record
                (&key (run-id +missing+) (exact-commit +missing+)
                      (sbcl-version +missing+) (platform +missing+)
                      (profile +missing+) (fasl-cache-directory +missing+)
                      (seed +missing+) (input-version +missing+)
                      (configuration-id +missing+) (metrics +missing+)
                      (exit-code +missing+) (failure-code +missing+))))
  (run-id +missing+ :read-only t)
  (exact-commit +missing+ :read-only t)
  (sbcl-version +missing+ :read-only t)
  (platform +missing+ :read-only t)
  (profile +missing+ :read-only t)
  (fasl-cache-directory +missing+ :read-only t)
  (seed +missing+ :read-only t)
  (input-version +missing+ :read-only t)
  (configuration-id +missing+ :read-only t)
  (metrics +missing+ :read-only t)
  (exit-code +missing+ :read-only t)
  (failure-code +missing+ :read-only t))

(defstruct (classification-record
            (:constructor make-classification-record
                (&key (claim-id +missing+) (kind-state +missing+)
                      (execution-state +missing+) (verdict-state +missing+)
                      (context-state +missing+) (display-label +missing+)
                      (used-evidence-ids +missing+) (diagnostics +missing+))))
  (claim-id +missing+ :read-only t)
  (kind-state +missing+ :read-only t)
  (execution-state +missing+ :read-only t)
  (verdict-state +missing+ :read-only t)
  (context-state +missing+ :read-only t)
  (display-label +missing+ :read-only t)
  (used-evidence-ids +missing+ :read-only t)
  (diagnostics +missing+ :read-only t))

(defstruct (report-header
            (:constructor make-report-header
                (&key (id +missing+) (source-kind +missing+) (source-id +missing+)
                      (review-mode +missing+) (scope +missing+) (assumptions +missing+)
                      (title +missing+))))
  (id +missing+ :read-only t)
  (source-kind +missing+ :read-only t)
  (source-id +missing+ :read-only t)
  (review-mode +missing+ :read-only t)
  (scope +missing+ :read-only t)
  (assumptions +missing+ :read-only t)
  (title +missing+ :read-only t))

(defstruct (report-model
            (:constructor make-report-model
                (&key (id +missing+) (source-kind +missing+) (source-id +missing+)
                      (review-mode +missing+) (scope +missing+) (assumptions +missing+)
                      (title +missing+) (claims +missing+) (classifications +missing+)
                      (evidence-closure +missing+) (run-closure +missing+))))
  (id +missing+ :read-only t)
  (source-kind +missing+ :read-only t)
  (source-id +missing+ :read-only t)
  (review-mode +missing+ :read-only t)
  (scope +missing+ :read-only t)
  (assumptions +missing+ :read-only t)
  (title +missing+ :read-only t)
  (claims +missing+ :read-only t)
  (classifications +missing+ :read-only t)
  (evidence-closure +missing+ :read-only t)
  (run-closure +missing+ :read-only t))

(define-condition manual-contract-error (error) ())
(define-condition invalid-record-type (manual-contract-error) ())
(define-condition invalid-display-label-tuple (manual-contract-error)
  ((reasons :initarg :reasons :reader invalid-display-label-tuple-reasons)
   (dimension :initarg :dimension :reader invalid-display-label-tuple-dimension)))

;;; ---------------------------------------------------------------------------
;;; Domain yardımcıları

(defparameter +source-kinds+ '(:human :model :tool :system))
(defparameter +review-modes+ '(:manual :single :panel)
  "Desteklenen review-mode'lar (B10 S2); üçü de desteklenir.")
(defparameter +evidence-kinds+ '(:observation :test :proof :model-assessment))
(defparameter +execution-states+ '(:not-run :ran))
(defparameter +verdict-states+ '(:unresolved :supported :contradicted :inconclusive))
(defparameter +assessment-stances+ '(:supports :contradicts :uncertain :not-applicable))
(defparameter +proof-check-kinds+ '(:checker-run :human-check :not-applicable))
(defparameter +profiles+ '(:correctness :measurement))
(defparameter +kind-states+ '(:claim-only :observation :test :proof :model-assessment))
(defparameter +context-states+
  '(:complete-with-assumptions :complete-not-applicable :missing-scope
    :missing-assumptions))

(defun missingp (value)
  (eq value +missing+))

(defun member-eq-p (value set)
  (not (null (member value set :test #'eq))))

(defun utf8-byte-length (value)
  "VALUE UTF-8'e kodlanabiliyorsa (values uzunluk T), değilse (nil nil)."
  (if (stringp value)
      (handler-case
          (values (length (sb-ext:string-to-octets value :external-format :utf-8)) t)
        (error () (values nil nil)))
      (values nil nil)))

(defun bounded-string-p (value minimum maximum)
  (multiple-value-bind (length encodable-p) (utf8-byte-length value)
    (and encodable-p (<= minimum length maximum))))

(defun id-p (value)
  (bounded-string-p value 1 256))

(defun text+-p (value)
  (bounded-string-p value 1 65536))

(defun text*-p (value)
  (bounded-string-p value 0 65536))

(defun lowercase-hex40-p (value)
  (and (stringp value) (= (length value) 40)
       (every (lambda (character) (find character "0123456789abcdef")) value)))

(defun split-path-components (value)
  "VALUE'yu slash component'lerine ayırır; baş/son/çift slash boş component üretir."
  (loop with start = 0
        with length = (length value)
        for slash = (position #\/ value :start start)
        collect (subseq value start (or slash length))
        while slash
        do (setf start (1+ slash))))

(defun path-p (value)
  "A1 F2'nin filesystem'e dokunmayan repo-relative PATH grameri."
  (and (bounded-string-p value 1 4096)
       (not (find #\Null value))
       (not (char= (char value 0) #\/))
       (let ((components (split-path-components value)))
         (and (every (lambda (component)
                       (and (> (length component) 0)
                            (not (string= component "."))
                            (not (string= component ".."))))
                     components)))))

(defun directory-path-p (value)
  "A3: run FASL dizini için PATH veya PATH + tam bir terminal slash."
  (or (path-p value)
      (and (bounded-string-p value 1 4096)
           (> (length value) 1)
           (char= (char value (1- (length value))) #\/)
           (not (char= (char value (- (length value) 2)) #\/))
           (path-p (subseq value 0 (1- (length value)))))))

(defun bounded-simple-vector-p (value)
  (and (typep value 'simple-vector) (<= (length value) 4096)))

(defun vector-elements-p (value predicate &key (allow-empty t))
  (and (bounded-simple-vector-p value)
       (or allow-empty (> (length value) 0))
       ;; Yalnız beklenen element türü denenir; nested/circular vector'a inilmez.
       (every predicate value)))

(defun assumptions-vector-p (value)
  (vector-elements-p value #'text+-p :allow-empty nil))

(defun artifact-vector-p (value &key (allow-empty t))
  (vector-elements-p value #'path-p :allow-empty allow-empty))

(defun id-vector-p (value &key (allow-empty t))
  (vector-elements-p value #'id-p :allow-empty allow-empty))

(defun duplicate-string-p (vector)
  (and (typep vector 'simple-vector)
       (loop with seen = '()
             for value across vector
             when (and (id-p value)
                       (member value seen :test #'string=))
               do (return t)
             when (id-p value) do (push value seen)
             finally (return nil))))

(defun metric-number-p (value)
  ;; SBCL 2.6.3'te (= NaN NaN) varsayılan trap ile condition üretir.
  ;; FLOAT-NAN-P trap'sizdir; P-0006 uygulama notu runtime doğrulandı.
  (and (realp value)
       (or (not (floatp value)) (not (sb-ext:float-nan-p value)))))

(defun metrics-p (value)
  (and (bounded-simple-vector-p value)
       (loop with keys = '()
             for entry across value
             always (and (typep entry 'simple-vector)
                         (= (length entry) 2)
                         (keywordp (aref entry 0))
                         (not (member (aref entry 0) keys :test #'eq))
                         (progn (push (aref entry 0) keys) t)
                         (metric-number-p (aref entry 1))))))

(defun fresh-vector (list)
  (make-array (length list) :initial-contents list))

(defun diagnostic-entry= (left right)
  (and (eq (first left) (first right)) (eq (second left) (second right))))

(defun add-diagnostic-entry (entries field code)
  (if (find (list field code) entries :test #'diagnostic-entry=)
      entries
      (cons (list field code) entries)))

(defun make-diagnostics (entries field-order)
  "ENTRIES'i canonical alan, sonra code adına göre sıralayan fresh vector."
  (let ((sorted
          (sort (copy-list entries)
                (lambda (left right)
                  (let* ((left-code (second left)) (right-code (second right))
                         (left-rank (if (eq left-code :size-limit-exceeded)
                                        most-positive-fixnum
                                        (or (position (first left) field-order) 9998)))
                         (right-rank (if (eq right-code :size-limit-exceeded)
                                         most-positive-fixnum
                                         (or (position (first right) field-order) 9998))))
                    (or (< left-rank right-rank)
                        (and (= left-rank right-rank)
                             (string< (symbol-name left-code)
                                      (symbol-name right-code)))))))))
    (fresh-vector
     (mapcar (lambda (entry)
               (%make-diagnostic (first entry) (second entry) :not-applicable))
             sorted))))

(defparameter +common-fields+ '(:id :source-kind :source-id :review-mode :scope :assumptions))
(defparameter +evidence-field-order+
  '(:id :source-kind :source-id :review-mode :scope :assumptions
    :claim-id :kind :execution :verdict :detail :artifact-refs :test-id
    :verification-run-id :proof-model :proof-check-kind :assessment-stance :record))

(defun common-values (record)
  (etypecase record
    (evidence-record
     (list (evidence-record-id record) (evidence-record-source-kind record)
           (evidence-record-source-id record) (evidence-record-review-mode record)
           (evidence-record-scope record) (evidence-record-assumptions record)))
    (claim-record
     (list (claim-record-id record) (claim-record-source-kind record)
           (claim-record-source-id record) (claim-record-review-mode record)
           (claim-record-scope record) (claim-record-assumptions record)))
    (report-header
     (list (report-header-id record) (report-header-source-kind record)
           (report-header-source-id record) (report-header-review-mode record)
           (report-header-scope record) (report-header-assumptions record)))
    (report-model
     (list (report-model-id record) (report-model-source-kind record)
           (report-model-source-id record) (report-model-review-mode record)
           (report-model-scope record) (report-model-assumptions record)))))

(defun collect-common-diagnostics (record entries)
  (destructuring-bind (id source-kind source-id review-mode scope assumptions)
      (common-values record)
    (labels ((add (field code)
               (setf entries (add-diagnostic-entry entries field code))))
      (cond ((missingp id) (add :id :missing-record-id))
            ((not (id-p id)) (add :id :invalid-record-id)))
      (cond ((missingp source-kind) (add :source-kind :missing-source-kind))
            ((not (member-eq-p source-kind +source-kinds+))
             (add :source-kind :invalid-source-kind)))
      (cond ((missingp source-id) (add :source-id :missing-source-identity))
            ((not (id-p source-id)) (add :source-id :invalid-source-identity)))
      (cond ((missingp review-mode) (add :review-mode :missing-review-mode))
            ((not (member-eq-p review-mode +review-modes+))
             (add :review-mode :invalid-review-mode)))
      (cond ((missingp scope) (add :scope :missing-scope))
            ((not (text+-p scope)) (add :scope :invalid-scope)))
      (cond ((missingp assumptions) (add :assumptions :missing-assumptions))
            ((eq assumptions :not-applicable))
            ((not (assumptions-vector-p assumptions))
             (add :assumptions :invalid-assumptions))))
    entries))

(defun valid-string-length (value predicate)
  (when (funcall predicate value)
    (nth-value 0 (utf8-byte-length value))))

(defun add-vector-text-lengths (value predicate)
  (if (and (bounded-simple-vector-p value)
           (every predicate value))
      (loop for item across value sum (nth-value 0 (utf8-byte-length item)))
      0))

(defun common-text-total (record)
  (destructuring-bind (id source-kind source-id review-mode scope assumptions)
      (common-values record)
    (declare (ignore source-kind review-mode))
    (+ (or (valid-string-length id #'id-p) 0)
       (or (valid-string-length source-id #'id-p) 0)
       (or (valid-string-length scope #'text+-p) 0)
       (if (assumptions-vector-p assumptions)
           (add-vector-text-lengths assumptions #'text+-p)
           0))))

(defun evidence-text-total (record)
  (+ (common-text-total record)
     (or (valid-string-length (evidence-record-claim-id record) #'id-p) 0)
     (or (valid-string-length (evidence-record-detail record) #'text*-p) 0)
     (if (artifact-vector-p (evidence-record-artifact-refs record))
         (add-vector-text-lengths (evidence-record-artifact-refs record) #'path-p) 0)
     (or (valid-string-length (evidence-record-test-id record) #'id-p) 0)
     (or (valid-string-length (evidence-record-verification-run-id record) #'id-p) 0)
     (or (valid-string-length (evidence-record-proof-model record) #'text+-p) 0)))

;;; ---------------------------------------------------------------------------
;;; Evidence validator

(defun validate-evidence-record (record)
  (unless (evidence-record-p record)
    (error 'invalid-record-type))
  (let ((entries '()))
    (labels ((add (field code)
               (setf entries (add-diagnostic-entry entries field code)))
             (required-id (value field required invalid)
               (cond ((or (missingp value) (eq value :not-applicable)
                          (and (stringp value) (zerop (length value))))
                      (add field required))
                     ((not (id-p value)) (add field invalid))))
             (required-text (value field required invalid)
               (cond ((or (missingp value) (eq value :not-applicable)
                          (and (stringp value) (zerop (length value))))
                      (add field required))
                     ((not (text+-p value)) (add field invalid))))
             (must-be-na (value field)
               (unless (eq value :not-applicable)
                 (add field :field-must-be-not-applicable)))
             (required-artifacts (value)
               (cond ((or (missingp value) (eq value :not-applicable)
                          (and (typep value 'simple-vector) (zerop (length value))))
                      (add :artifact-refs :artifact-refs-required))
                     ((not (artifact-vector-p value :allow-empty nil))
                      (add :artifact-refs :invalid-artifact-ref))))
             (optional-artifacts (value)
               (unless (or (missingp value) (artifact-vector-p value))
                 (add :artifact-refs :invalid-artifact-ref)))
             (required-proof-check (value)
               (cond ((or (missingp value) (eq value :not-applicable))
                      (add :proof-check-kind :proof-check-kind-required))
                     ((not (member-eq-p value '(:checker-run :human-check)))
                      (add :proof-check-kind :invalid-proof-check-kind))))
             (required-assessment (value)
               (cond ((or (missingp value) (eq value :not-applicable))
                      (add :assessment-stance :assessment-stance-required))
                     ((not (member-eq-p value '(:supports :contradicts :uncertain)))
                      (add :assessment-stance :invalid-assessment-stance)))))
      (setf entries (collect-common-diagnostics record entries))
      (let* ((claim-id (evidence-record-claim-id record))
             (kind (evidence-record-kind record))
             (execution (evidence-record-execution record))
             (verdict (evidence-record-verdict record))
             (detail (evidence-record-detail record))
             (artifacts (evidence-record-artifact-refs record))
             (test-id (evidence-record-test-id record))
             (run-id (evidence-record-verification-run-id record))
             (proof-model (evidence-record-proof-model record))
             (check-kind (evidence-record-proof-check-kind record))
             (stance (evidence-record-assessment-stance record))
             (kind-valid (member-eq-p kind +evidence-kinds+))
             (execution-valid (member-eq-p execution +execution-states+))
             (verdict-valid (member-eq-p verdict +verdict-states+)))
        ;; Koşulsuz alanlar.
        (cond ((missingp claim-id) (add :claim-id :missing-claim-id))
              ((not (id-p claim-id)) (add :claim-id :invalid-claim-id)))
        (cond ((missingp kind) (add :kind :missing-evidence-kind))
              ((not kind-valid) (add :kind :invalid-evidence-kind)))
        (cond ((missingp execution) (add :execution :missing-execution))
              ((not execution-valid) (add :execution :invalid-execution)))
        (cond ((missingp verdict) (add :verdict :missing-verdict))
              ((not verdict-valid) (add :verdict :invalid-verdict)))
        (cond ((missingp detail) (add :detail :missing-detail))
              ((not (text*-p detail)) (add :detail :invalid-detail)))

        ;; §3.2 matrisi. Kind belirlenemiyorsa bütün kind-bağımlı hücreler susar.
        (when kind-valid
          ;; artifact-refs: execution yalnız proof için determinanttır.
          (case kind
            (:observation (required-artifacts artifacts))
            ((:test :model-assessment) (optional-artifacts artifacts))
            (:proof
             (when execution-valid
               (if (eq execution :ran)
                   (required-artifacts artifacts)
                   (optional-artifacts artifacts)))))
          ;; test-id
          (if (eq kind :test)
              (required-id test-id :test-id :test-id-required :invalid-test-id)
              (must-be-na test-id :test-id))
          ;; proof-model
          (if (eq kind :proof)
              (required-text proof-model :proof-model :proof-model-required
                             :invalid-proof-model)
              (must-be-na proof-model :proof-model))
          ;; proof-check-kind: execution yalnız proof için determinanttır.
          (if (eq kind :proof)
              (when execution-valid
                (if (eq execution :ran)
                    (required-proof-check check-kind)
                    (must-be-na check-kind :proof-check-kind)))
              (must-be-na check-kind :proof-check-kind))
          ;; assessment-stance
          (if (eq kind :model-assessment)
              (required-assessment stance)
              (must-be-na stance :assessment-stance))
          ;; verification-run-id
          (case kind
            ((:observation :model-assessment)
             (must-be-na run-id :verification-run-id))
            (:test
             (when execution-valid
               (if (eq execution :ran)
                   (required-id run-id :verification-run-id
                                :verification-run-id-required
                                :invalid-verification-run-id)
                   (must-be-na run-id :verification-run-id))))
            (:proof
             (when execution-valid
               (if (eq execution :not-run)
                   (must-be-na run-id :verification-run-id)
                   (when (member-eq-p check-kind '(:checker-run :human-check))
                     (if (eq check-kind :checker-run)
                         (required-id run-id :verification-run-id
                                      :verification-run-id-required
                                      :invalid-verification-run-id)
                         (must-be-na run-id :verification-run-id))))))))

        ;; A2 R2: çapraz kurallar kendi exact precondition'larıyla bağımsızdır.
        (when (eq kind :observation)
          (unless (eq execution :ran) (add :record :observation-must-be-ran)))
        (when (and (eq kind :test) execution-valid verdict-valid)
          (if (eq execution :not-run)
              (unless (member-eq-p verdict '(:unresolved :inconclusive))
                (add :record :test-not-run-verdict-invalid))
              (unless (member-eq-p verdict '(:supported :contradicted :inconclusive))
                (add :record :test-ran-verdict-invalid))))
        (when (and (eq kind :proof) execution-valid verdict-valid)
          (if (eq execution :not-run)
              (unless (member-eq-p verdict '(:unresolved :inconclusive))
                (add :record :proof-not-run-verdict-invalid))
              (unless (member-eq-p verdict '(:supported :contradicted :inconclusive))
                (add :record :proof-ran-verdict-invalid))))
        (when (and (eq kind :proof) (eq execution :ran) (eq verdict :supported)
                   (not (assumptions-vector-p (evidence-record-assumptions record))))
          (add :record :proof-assumptions-required))
        (when (and (eq kind :proof) (eq execution :ran))
          (let* ((artifact-ok (artifact-vector-p artifacts :allow-empty nil))
                 (checker-ok (and (eq check-kind :checker-run) (id-p run-id)))
                 (human-ok (and (eq check-kind :human-check)
                                (eq (evidence-record-source-kind record) :human))))
            (unless (and artifact-ok (or checker-ok human-ok))
              (add :record :proof-run-provenance-missing))))
        (when (eq kind :model-assessment)
          (unless (eq (evidence-record-source-kind record) :model)
            (add :record :model-source-kind-required))
          (unless (eq execution :ran) (add :record :model-must-be-ran))
          (unless (member-eq-p verdict '(:unresolved :inconclusive))
            (add :record :model-verdict-invalid)))
        (when (> (evidence-text-total record) 1048576)
          (add :record :size-limit-exceeded))))
    (let ((diagnostics (make-diagnostics entries +evidence-field-order+)))
      (values (if (zerop (length diagnostics)) t nil) diagnostics))))

;;; ---------------------------------------------------------------------------
;;; S2 private shape validator'ları

(defun finalize-private-validation (entries field-order)
  (let ((diagnostics (make-diagnostics entries field-order)))
    (values (if (zerop (length diagnostics)) t nil) diagnostics)))

(defun validate-claim-record (record)
  (unless (claim-record-p record) (error 'invalid-record-type))
  (let ((entries (collect-common-diagnostics record '())))
    (labels ((add (field code)
               (setf entries (add-diagnostic-entry entries field code))))
      (let ((statement (claim-record-statement record))
            (ids (claim-record-evidence-ids record)))
        (cond ((missingp statement) (add :statement :missing-statement))
              ((not (text+-p statement)) (add :statement :invalid-statement)))
        (if (missingp ids)
            (add :evidence-ids :missing-evidence-ids)
            (progn
              (unless (id-vector-p ids)
                (add :evidence-ids :invalid-evidence-id))
              (when (duplicate-string-p ids)
                (add :evidence-ids :duplicate-evidence-id))))
        (let ((total (+ (common-text-total record)
                        (or (valid-string-length statement #'text+-p) 0)
                        (if (id-vector-p ids) (add-vector-text-lengths ids #'id-p) 0))))
          (when (> total 1048576) (add :record :size-limit-exceeded))))
      (finalize-private-validation
       entries '(:id :source-kind :source-id :review-mode :scope :assumptions
                 :statement :evidence-ids :record)))))

(defun validate-run-record (record)
  (unless (verification-run-record-p record) (error 'invalid-record-type))
  (let ((entries '()))
    (labels ((add (field code)
               (setf entries (add-diagnostic-entry entries field code)))
             (required (value field predicate missing-code invalid-code)
               (cond ((missingp value) (add field missing-code))
                     ((not (funcall predicate value)) (add field invalid-code)))))
      (required (verification-run-record-run-id record) :run-id #'id-p
                :missing-run-id :invalid-run-id)
      (required (verification-run-record-exact-commit record) :exact-commit
                #'lowercase-hex40-p :missing-exact-commit :malformed-exact-commit)
      (required (verification-run-record-sbcl-version record) :sbcl-version
                #'text+-p :missing-sbcl-version :malformed-sbcl-version)
      (required (verification-run-record-platform record) :platform
                #'text+-p :missing-platform :malformed-platform)
      (required (verification-run-record-profile record) :profile
                (lambda (v) (member-eq-p v +profiles+))
                :missing-profile :malformed-profile)
      (required (verification-run-record-fasl-cache-directory record)
                :fasl-cache-directory #'directory-path-p
                :missing-fasl-cache-directory :malformed-fasl-cache-directory)
      (let ((seed (verification-run-record-seed record)))
        (cond ((missingp seed) (add :seed :missing-seed))
              ((not (or (integerp seed) (eq seed :not-applicable)))
               (add :seed :invalid-seed))))
      (required (verification-run-record-input-version record) :input-version
                #'text+-p :missing-input-version :invalid-input-version)
      (required (verification-run-record-configuration-id record) :configuration-id
                #'text+-p :missing-configuration-id :invalid-configuration-id)
      (let ((metrics (verification-run-record-metrics record)))
        (cond ((missingp metrics) (add :metrics :missing-metrics))
              ((not (or (eq metrics :not-applicable) (metrics-p metrics)))
               (add :metrics :invalid-metrics))))
      (required (verification-run-record-exit-code record) :exit-code #'integerp
                :missing-exit-code :invalid-exit-code)
      (required (verification-run-record-failure-code record) :failure-code #'keywordp
                :missing-failure-code :invalid-failure-code)
      (let ((total
              (+ (or (valid-string-length (verification-run-record-run-id record)
                                          #'id-p) 0)
                 (or (valid-string-length (verification-run-record-exact-commit record)
                                          #'lowercase-hex40-p) 0)
                 (or (valid-string-length (verification-run-record-sbcl-version record)
                                          #'text+-p) 0)
                 (or (valid-string-length (verification-run-record-platform record)
                                          #'text+-p) 0)
                 (or (valid-string-length
                      (verification-run-record-fasl-cache-directory record)
                      #'directory-path-p) 0)
                 (or (valid-string-length (verification-run-record-input-version record)
                                          #'text+-p) 0)
                 (or (valid-string-length (verification-run-record-configuration-id record)
                                          #'text+-p) 0))))
        (when (> total 1048576)
          (add :record :size-limit-exceeded)))
      (finalize-private-validation
       entries '(:run-id :exact-commit :sbcl-version :platform :profile
                 :fasl-cache-directory :seed :input-version :configuration-id
                 :metrics :exit-code :failure-code :record)))))

(defun validate-report-header (record)
  (unless (report-header-p record) (error 'invalid-record-type))
  (let ((entries (collect-common-diagnostics record '())))
    (labels ((add (field code)
               (setf entries (add-diagnostic-entry entries field code))))
      (let ((title (report-header-title record)))
        (cond ((missingp title) (add :title :missing-title))
              ((not (text+-p title)) (add :title :invalid-title)))
        (when (> (+ (common-text-total record)
                    (or (valid-string-length title #'text+-p) 0))
                 1048576)
          (add :record :size-limit-exceeded)))
      (finalize-private-validation
       entries '(:id :source-kind :source-id :review-mode :scope :assumptions
                 :title :record)))))
