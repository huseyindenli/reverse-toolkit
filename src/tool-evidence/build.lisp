(in-package "REVERSE-TOOL-EVIDENCE")

;;; contracts/TOOL-EVIDENCE.md section 5 records and details, section 4.2 K6
;;; and the K7 self-gate.  Every string placed in a record is a fresh copy and
;;; every vector is a new simple-vector (section 5.3); the context, the raw
;;; inputs and the envelope are never stored in a record.

;;; ---------------------------------------------------------------------------
;;; Fresh values

(defun %text (context field kind)
  (copy-seq (%field-value context field kind)))

(defun %fresh-assumptions (context kind)
  (let ((value (%field-value context :assumptions kind)))
    (if (eq value :not-applicable)
        :not-applicable
        (map 'simple-vector (function copy-seq) value))))

(defun %fresh-refs (context kind)
  (let ((refs (%field-value context :artifact-refs kind)))
    (vector (copy-seq (svref refs 0)) (copy-seq (svref refs 1)))))

;;; ---------------------------------------------------------------------------
;;; Fixed texts

(defun %parse-statement ()
  ;; MUTANT-ANCHOR M21
  (copy-seq "The caller-captured trace is parseable under reverse-sbcl-trace/1."))

(defun %anomaly-statement ()
  (copy-seq
   "The caller-captured trace has no reverse-sbcl-trace/1 structural anomalies."))

(defun %binutils-statement ()
  (copy-seq
   "The caller-captured bundle is suite-internally consistent under reverse-binutils-cross-check/1."))

;;; ---------------------------------------------------------------------------
;;; Record constructors

(defun %claim (context kind id-field evidence-field source-id statement)
  (reverse::make-claim-record
   :id (%text context id-field kind)
   :source-kind :tool
   :source-id (copy-seq source-id)
   :review-mode (%field-value context :review-mode kind)
   :scope (%text context :scope kind)
   :assumptions (%fresh-assumptions context kind)
   :statement statement
   :evidence-ids (vector (%text context evidence-field kind))))

(defun %evidence (context kind &key id-field claim-field source-id evidence-kind
                                    verdict detail refs test-id run-id)
  (reverse::make-evidence-record
   :id (%text context id-field kind)
   :source-kind :tool
   :source-id (copy-seq source-id)
   :review-mode (%field-value context :review-mode kind)
   :scope (%text context :scope kind)
   :assumptions (%fresh-assumptions context kind)
   :claim-id (%text context claim-field kind)
   :kind evidence-kind
   :execution :ran
   :verdict verdict
   :detail detail
   :artifact-refs refs
   :test-id test-id
   :verification-run-id run-id
   :proof-model :not-applicable
   :proof-check-kind :not-applicable
   :assessment-stance :not-applicable))

(defun %run (context kind)
  "The single core run: the context run fields; after K3/K6 the context
exit/failure pair is the mapped pair."
  (reverse::make-verification-run-record
   :run-id (%text context :verification-run-id kind)
   :exact-commit (%text context :exact-commit kind)
   :sbcl-version (%text context :sbcl-version kind)
   :platform (%text context :platform kind)
   :profile (%field-value context :profile kind)
   :fasl-cache-directory (%text context :fasl-cache-directory kind)
   :seed (%field-value context :seed kind)
   :input-version (%text context :input-version kind)
   :configuration-id (%text context :configuration-id kind)
   :metrics :not-applicable
   :exit-code (%field-value context :exit-code kind)
   :failure-code (%field-value context :failure-code kind)))

;;; ---------------------------------------------------------------------------
;;; Details (canonical decimal counts from the authoritative envelope)

(defun %anomaly-count (anomalies code)
  (count code anomalies :key (lambda (anomaly) (getf anomaly :code))))

(defun %parse-detail (envelope)
  (format nil "format=reverse-sbcl-trace/1;parse=supported;trace-octets=~D;trace-sha256=~A"
          (getf envelope :trace-octets)
          (getf envelope :trace-sha256)))

(defun %anomaly-detail (envelope)
  (let* ((anomalies (getf envelope :anomalies))
         ;; MUTANT-ANCHOR M17
         (leading-text (%anomaly-count anomalies :leading-text))
         (empty-page (%anomaly-count anomalies :empty-page))
         (unknown-section (%anomaly-count anomalies :unknown-section))
         (component-name-not-available
           (%anomaly-count anomalies :component-name-not-available))
         (ungrouped-page (%anomaly-count anomalies :ungrouped-page))
         (missing-final-newline (%anomaly-count anomalies :missing-final-newline)))
    (format nil "format=reverse-sbcl-trace/1;structure=~A;anomalies=~D;leading-text=~D;empty-page=~D;unknown-section=~D;component-name-not-available=~D;ungrouped-page=~D;missing-final-newline=~D"
            (if (eq (getf envelope :structure) :complete) "complete" "irregular")
            (length anomalies)
            leading-text empty-page unknown-section component-name-not-available
            ungrouped-page missing-final-newline)))

(defun %failed-gates (envelope)
  "G: checks with role :gate and status :fail; report-only C12 is excluded."
  (count-if (lambda (check)
              ;; MUTANT-ANCHOR M20
              (and (eq (getf check :role) :gate)
                   (eq (getf check :status) :fail)))
            (getf envelope :checks)))

(defun %binutils-detail (envelope)
  (format nil "format=reverse-binutils-cross-check/1;status=~A;failed-gates=~D;findings=~D"
          (if (eq (getf envelope :status) :consistent) "consistent" "inconsistent")
          (%failed-gates envelope)
          (length (getf envelope :findings))))

;;; ---------------------------------------------------------------------------
;;; K6: semantic mapping

(defun %binutils-mapping (status)
  "Section 5.2: (values verdict exit-code failure-code) for STATUS."
  (if (eq status :consistent)
      (values :supported 0 :not-applicable)
      ;; MUTANT-ANCHOR M14
      (values :contradicted 1 :binutils-inconsistent)))

(defun %check-binutils-verdict (context envelope)
  "K6: the context exit/failure pair must be the section 5.2 pair; the
exit-code is checked before the failure-code."
  (multiple-value-bind (verdict exit-code failure-code)
      (%binutils-mapping (getf envelope :status))
    (declare (ignore verdict))
    ;; MUTANT-ANCHOR M15
    (unless (eql (%field-value context :exit-code :binutils) exit-code)
      (%bridge-error :run-verdict-mismatch :exit-code))
    (unless (eq (%field-value context :failure-code :binutils) failure-code)
      (%bridge-error :run-verdict-mismatch :failure-code))))

;;; ---------------------------------------------------------------------------
;;; K7: core self-gate

(defun %self-gate (claims evidence runs labels)
  "K7: every built evidence passes the public evidence validator, every claim
and run its private shape validator, and every claim classifies with the
call's evidence and runs to the label LABELS derives from the authoritative
envelope.  A core error or a mismatch is internal-core-rejection."
  (let ((accepted
          (handler-case
              (and (every (lambda (record)
                            (eq (reverse:validate-evidence-record record) t))
                          evidence)
                   (every (lambda (record)
                            (eq (reverse::validate-claim-record record) t))
                          claims)
                   (every (lambda (record)
                            (eq (reverse::validate-run-record record) t))
                          runs)
                   (every (lambda (claim label)
                            (eq (reverse::classification-record-display-label
                                 (reverse:classify-claim claim evidence runs))
                                label))
                          claims labels))
            (error () nil))))
    (unless accepted
      (%bridge-error :internal-core-rejection nil))))

;;; ---------------------------------------------------------------------------
;;; Section 5.1 and 5.2 composites

(defun %trace-records (context envelope)
  "Section 5.1: (values claims evidence runs) for a trace envelope."
  (let* ((kind :sbcl-trace)
         (anomalies (getf envelope :anomalies))
         (parse-refs (%fresh-refs context kind))
         ;; MUTANT-ANCHOR M19
         (anomaly-refs (%fresh-refs context kind))
         (claims
           (vector (%claim context kind :claim-id :evidence-id
                           "reverse-sbcl-trace/1" (%parse-statement))
                   (%claim context kind :anomaly-claim-id :anomaly-evidence-id
                           "reverse-sbcl-trace/1" (%anomaly-statement))))
         (evidence
           (vector (%evidence context kind
                              :id-field :evidence-id
                              :claim-field :claim-id
                              :source-id "reverse-sbcl-trace/1"
                              :evidence-kind :test
                              :verdict :supported
                              :detail (%parse-detail envelope)
                              :refs parse-refs
                              :test-id (%text context :test-id kind)
                              :run-id (%text context :verification-run-id kind))
                   (%evidence context kind
                              :id-field :anomaly-evidence-id
                              :claim-field :anomaly-claim-id
                              :source-id "reverse-sbcl-trace/1"
                              :evidence-kind :observation
                              ;; MUTANT-ANCHOR M16
                              :verdict (if (zerop (length anomalies))
                                           :supported
                                           :contradicted)
                              :detail (%anomaly-detail envelope)
                              :refs anomaly-refs
                              :test-id :not-applicable
                              ;; MUTANT-ANCHOR M18
                              :run-id :not-applicable)))
         (runs (vector (%run context kind))))
    (%self-gate claims evidence runs
                (list :tested
                      (if (zerop (length anomalies)) :observed :contradicted)))
    (values claims evidence runs)))

(defun %binutils-records (context envelope)
  "Section 5.2: (values claims evidence runs) for a K6-checked envelope."
  (let* ((kind :binutils)
         (status (getf envelope :status))
         (claims
           (vector (%claim context kind :claim-id :evidence-id
                           "reverse-binutils-cross-check/1"
                           (%binutils-statement))))
         (evidence
           (vector (%evidence context kind
                              :id-field :evidence-id
                              :claim-field :claim-id
                              :source-id "reverse-binutils-cross-check/1"
                              :evidence-kind :test
                              :verdict (nth-value 0 (%binutils-mapping status))
                              :detail (%binutils-detail envelope)
                              :refs (%fresh-refs context kind)
                              :test-id (%text context :test-id kind)
                              :run-id (%text context :verification-run-id kind))))
         (runs (vector (%run context kind))))
    (%self-gate claims evidence runs
                (list (if (eq status :consistent) :tested :contradicted)))
    (values claims evidence runs)))
