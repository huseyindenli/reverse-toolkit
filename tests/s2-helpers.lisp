;;;; tests/s2-helpers.lisp — S2 fixture'ları ve birbirinden bağımsız oracle okuyucuları.

(defpackage #:reverse/tests/s2
  (:use #:cl #:rove)
  (:export #:label-producer-mismatches
           #:production-label-producer
           #:fallback-label-producer
           #:diagnostic-producer-mismatches
           #:production-diagnostic-producer
           #:drop-diagnostic-producer
           #:input-mutation-mismatches
           #:production-validation-producer
           #:mutation-validation-producer))

(defpackage #:reverse/tests/s2-label-fallback-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s2-label-fallback-green
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s2-validator-drop-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s2-validator-drop-green
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s2-input-mutation-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s2-input-mutation-green
  (:use #:cl #:rove))

(in-package #:reverse/tests/s2)

(defun repo-file (relative)
  (uiop:subpathname (asdf:system-source-directory "reverse") relative))

(defun read-lines (pathname)
  (with-open-file (stream pathname :external-format :utf-8)
    (loop for line = (read-line stream nil nil) while line collect line)))

(defun literal-keyword (string table)
  (or (cdr (assoc string table :test #'string=))
      (error "Oracle allowlist dışı değer: ~S" string)))

;;; ---------------------------------------------------------------------------
;;; TSV okuyucusu — kendi literal allowlist'i

(defparameter +tsv-kinds+
  '(("claim-only" . :claim-only) ("observation" . :observation)
    ("test" . :test) ("proof" . :proof)
    ("model-assessment" . :model-assessment)))
(defparameter +tsv-executions+ '(("not-run" . :not-run) ("ran" . :ran)))
(defparameter +tsv-verdicts+
  '(("unresolved" . :unresolved) ("supported" . :supported)
    ("contradicted" . :contradicted) ("inconclusive" . :inconclusive)))
(defparameter +tsv-contexts+
  '(("complete-with-assumptions" . :complete-with-assumptions)
    ("complete-not-applicable" . :complete-not-applicable)
    ("missing-scope" . :missing-scope)
    ("missing-assumptions" . :missing-assumptions)))
(defparameter +tsv-labels+
  '(("observed" . :observed) ("hypothesis" . :hypothesis)
    ("tested" . :tested) ("proved" . :proved)
    ("contradicted" . :contradicted) ("inconclusive" . :inconclusive)
    ("not-run" . :not-run)))
(defparameter +tsv-reasons+
  '(("scope-missing" . :scope-missing)
    ("assumptions-missing" . :assumptions-missing)
    ("not-run-with-verdict" . :not-run-with-verdict)
    ("untrusted-model-verdict" . :untrusted-model-verdict)
    ("proof-context-incomplete" . :proof-context-incomplete)
    ("claim-only-ran" . :claim-only-ran)
    ("claim-only-verdict" . :claim-only-verdict)))

(defun tsv-reason-list (text)
  (if (string= text "-")
      '()
      (mapcar (lambda (item) (literal-keyword item +tsv-reasons+))
              (uiop:split-string text :separator ","))))

(defun read-tsv-oracle ()
  (let ((lines (read-lines (repo-file "tests/fixtures/display-labels-v1.tsv"))))
    (unless (and lines
                 (string= (first lines)
                          (format nil "kind~Cexecution~Cverdict~Ccontext~Coutcome~Creasons"
                                  #\Tab #\Tab #\Tab #\Tab #\Tab)))
      (error "TSV header geçersiz."))
    (mapcar
     (lambda (line)
       (let ((fields (uiop:split-string line :separator (string #\Tab))))
         (unless (= (length fields) 6) (error "TSV satır şekli: ~S" line))
         (destructuring-bind (kind execution verdict context outcome reasons) fields
           (let ((expected
                   (cond ((uiop:string-prefix-p "label:" outcome)
                          (list :label
                                (literal-keyword (subseq outcome 6) +tsv-labels+)))
                         ((string= outcome "condition")
                          (list :condition (tsv-reason-list reasons)))
                         (t (error "TSV outcome: ~S" outcome)))))
             (list (literal-keyword kind +tsv-kinds+)
                   (literal-keyword execution +tsv-executions+)
                   (literal-keyword verdict +tsv-verdicts+)
                   (literal-keyword context +tsv-contexts+)
                   expected)))))
     (rest lines))))

;;; ---------------------------------------------------------------------------
;;; Contract §5.4 Markdown okuyucusu — TSV kodunu/sabitlerini kullanmaz

(defparameter +grid-kinds+
  '(("claim-only" . :claim-only) ("observation" . :observation)
    ("test" . :test) ("proof" . :proof)
    ("model-assessment" . :model-assessment)))
(defparameter +grid-executions+ '(("not-run" . :not-run) ("ran" . :ran)))
(defparameter +grid-verdicts+
  '(("unresolved" . :unresolved) ("supported" . :supported)
    ("contradicted" . :contradicted) ("inconclusive" . :inconclusive)))
(defparameter +grid-context-order+
  '(:complete-with-assumptions :complete-not-applicable :missing-scope
    :missing-assumptions))
(defparameter +grid-labels+
  '(("observed" . :observed) ("hypothesis" . :hypothesis)
    ("tested" . :tested) ("proved" . :proved)
    ("contradicted" . :contradicted) ("inconclusive" . :inconclusive)
    ("not-run" . :not-run)))
(defparameter +grid-reason-abbreviations+
  '(("SM" . :scope-missing) ("AM" . :assumptions-missing)
    ("NV" . :not-run-with-verdict) ("UV" . :untrusted-model-verdict)
    ("PC" . :proof-context-incomplete) ("CR" . :claim-only-ran)
    ("CV" . :claim-only-verdict)))

(defun trim-cell (string)
  (string-trim '(#\Space #\Tab) string))

(defun grid-heading (line)
  (when (uiop:string-prefix-p "**`" line)
    (let ((marker (search "` × `" line)))
      (when marker
        (let* ((kind (subseq line 3 marker))
               (execution-start (+ marker (length "` × `")))
               (execution-end (search "`**" line :start2 execution-start)))
          (list (literal-keyword kind +grid-kinds+)
                (literal-keyword (subseq line execution-start execution-end)
                                 +grid-executions+)))))))

(defun parse-grid-cell (cell)
  (cond ((uiop:string-prefix-p "L:" cell)
         (list :label (literal-keyword (subseq cell 2) +grid-labels+)))
        ((and (uiop:string-prefix-p "C[" cell)
              (char= (char cell (1- (length cell))) #\]))
         (let ((inside (subseq cell 2 (1- (length cell)))))
           (list :condition
                 (if (zerop (length inside))
                     '()
                     (mapcar (lambda (short)
                               (literal-keyword short +grid-reason-abbreviations+))
                             (uiop:split-string inside :separator ","))))))
        (t (error "Grid hücresi: ~S" cell))))

(defun markdown-oracle ()
  (let ((rows '()) (current nil) (inside nil))
    (dolist (line (read-lines (repo-file "contracts/MANUAL-CORE.md")))
      (cond ((string= line "### 5.4 160 tuple'ın ayrıntılı tam tablosu")
             (setf inside t))
            ((and inside (uiop:string-prefix-p "## 6." line))
             (return))
            (inside
             (let ((heading (grid-heading line)))
               (when heading (setf current heading)))
             (when (and current
                        (some (lambda (name)
                                (uiop:string-prefix-p (format nil "| ~A " name) line))
                              '("unresolved" "supported" "contradicted" "inconclusive")))
               (let* ((parts (mapcar #'trim-cell
                                     (uiop:split-string line :separator "|")))
                      (cells (remove "" parts :test #'string=))
                      (verdict (literal-keyword (first cells) +grid-verdicts+)))
                 (unless (= (length cells) 5) (error "Grid satırı: ~S" line))
                 (loop for context in +grid-context-order+
                       for cell in (rest cells)
                       do (push (list (first current) (second current) verdict context
                                      (parse-grid-cell cell))
                                rows)))))))
    (nreverse rows)))

(defun tuple-key (row)
  (subseq row 0 4))

(defun contract-tsv-mismatches ()
  (let ((tsv (read-tsv-oracle)) (grid (markdown-oracle)) (mismatches '()))
    (unless (= (length tsv) 160) (push (list :tsv-count (length tsv)) mismatches))
    (unless (= (length grid) 160) (push (list :grid-count (length grid)) mismatches))
    (dolist (row tsv)
      (let ((other (find (tuple-key row) grid :test #'equal :key #'tuple-key)))
        (unless (and other (equal (fifth row) (fifth other)))
          (push (list :contract-tsv row other) mismatches))))
    (nreverse mismatches)))

;;; ---------------------------------------------------------------------------
;;; Production oracle ve mutant producer

(defun production-label-producer (kind execution verdict context)
  (reverse:derive-display-label kind execution verdict context))

(defun fallback-label-producer (kind execution verdict context)
  (handler-case (reverse:derive-display-label kind execution verdict context)
    (reverse::invalid-display-label-tuple () :hypothesis)))

(defun producer-outcome (producer kind execution verdict context)
  (handler-case
      (list :label (funcall producer kind execution verdict context))
    (reverse::invalid-display-label-tuple (condition)
      (list :condition
            (coerce (reverse::invalid-display-label-tuple-reasons condition) 'list)))))

(defun label-producer-mismatches (producer)
  (let ((rows (read-tsv-oracle)) (mismatches '()))
    (dolist (row rows)
      (let ((actual (apply #'producer-outcome producer (subseq row 0 4))))
        (unless (equal actual (fifth row))
          (push (list :producer row actual) mismatches))))
    (nreverse mismatches)))

;;; ---------------------------------------------------------------------------
;;; Taze evidence fixture'ları ve checker dişleri

(defun fresh-observation (&key
                            (id "E1") (source-kind :human) (source-id "H1")
                            (review-mode :manual) (scope "scope")
                            (assumptions :not-applicable) (claim-id "C1")
                            (kind :observation)
                            (execution :ran) (verdict :supported) (detail "")
                            (artifact-refs (vector (copy-seq "artifacts/o.txt")))
                            (test-id :not-applicable)
                            (verification-run-id :not-applicable)
                            (proof-model :not-applicable)
                            (proof-check-kind :not-applicable)
                            (assessment-stance :not-applicable))
  (reverse::make-evidence-record
   :id id :source-kind source-kind :source-id source-id :review-mode review-mode
   :scope scope :assumptions assumptions :claim-id claim-id :kind kind
   :execution execution :verdict verdict :detail detail :artifact-refs artifact-refs
   :test-id test-id :verification-run-id verification-run-id
   :proof-model proof-model :proof-check-kind proof-check-kind
   :assessment-stance assessment-stance))

(defun fresh-proof (&key
                      (id "P1") (source-kind :tool) (source-id "checker")
                      (review-mode :manual) (scope "scope")
                      (assumptions (vector (copy-seq "A1"))) (claim-id "C1")
                      (execution :ran) (verdict :supported) (detail "proof")
                      (artifact-refs (vector (copy-seq "artifacts/p.txt")))
                      (test-id :not-applicable) (verification-run-id "R1")
                      (proof-model "M") (proof-check-kind :checker-run)
                      (assessment-stance :not-applicable))
  (reverse::make-evidence-record
   :id id :source-kind source-kind :source-id source-id :review-mode review-mode
   :scope scope :assumptions assumptions :claim-id claim-id :kind :proof
   :execution execution :verdict verdict :detail detail :artifact-refs artifact-refs
   :test-id test-id :verification-run-id verification-run-id
   :proof-model proof-model :proof-check-kind proof-check-kind
   :assessment-stance assessment-stance))

(defun diagnostic-signatures (vector)
  (loop for diagnostic across vector
        collect (list (reverse::diagnostic-field diagnostic)
                      (reverse::diagnostic-code diagnostic)
                      (reverse::diagnostic-payload diagnostic))))

(defun missing-source-fixture ()
  (fresh-observation :source-id reverse::+missing+))

(defun production-diagnostic-producer (record)
  (nth-value 1 (reverse:validate-evidence-record record)))

(defun drop-diagnostic-producer (record)
  (let ((diagnostics (production-diagnostic-producer record)))
    (subseq diagnostics (min 1 (length diagnostics)))))

(defun diagnostic-producer-mismatches (producer)
  (let* ((actual (diagnostic-signatures
                  (funcall producer (missing-source-fixture))))
         (expected '((:source-id :missing-source-identity :not-applicable))))
    (unless (equal actual expected)
      (list (list :diagnostic-drop expected actual)))))

(defun deep-snapshot-copy (value)
  (cond ((stringp value) (copy-seq value))
        ((typep value 'simple-vector)
         (map 'vector #'deep-snapshot-copy value))
        ((consp value)
         (cons (deep-snapshot-copy (car value))
               (deep-snapshot-copy (cdr value))))
        (t value)))

(defun exact-snapshot= (left right)
  (cond ((or (stringp left) (stringp right))
         (and (stringp left) (stringp right) (string= left right)))
        ((or (typep left 'simple-vector) (typep right 'simple-vector))
         (and (typep left 'simple-vector) (typep right 'simple-vector)
              (= (length left) (length right))
              (loop for l across left for r across right always (exact-snapshot= l r))))
        ((or (consp left) (consp right))
         (and (consp left) (consp right)
              (exact-snapshot= (car left) (car right))
              (exact-snapshot= (cdr left) (cdr right))))
        (t (eql left right))))

(defun evidence-snapshot (record)
  (deep-snapshot-copy
   (list (reverse::evidence-record-id record)
         (reverse::evidence-record-source-kind record)
         (reverse::evidence-record-source-id record)
         (reverse::evidence-record-review-mode record)
         (reverse::evidence-record-scope record)
         (reverse::evidence-record-assumptions record)
         (reverse::evidence-record-claim-id record)
         (reverse::evidence-record-kind record)
         (reverse::evidence-record-execution record)
         (reverse::evidence-record-verdict record)
         (reverse::evidence-record-detail record)
         (reverse::evidence-record-artifact-refs record)
         (reverse::evidence-record-test-id record)
         (reverse::evidence-record-verification-run-id record)
         (reverse::evidence-record-proof-model record)
         (reverse::evidence-record-proof-check-kind record)
         (reverse::evidence-record-assessment-stance record))))

(defun production-validation-producer (record)
  (reverse:validate-evidence-record record))

(defun mutation-validation-producer (record)
  ;; Fixture taze kurulmuştur; source literal'i değil mutable copy-seq string'i değişir.
  (setf (char (aref (reverse::evidence-record-artifact-refs record) 0) 0) #\X)
  (reverse:validate-evidence-record record))

(defun case-only-mutation-producer (record)
  (let* ((string (aref (reverse::evidence-record-artifact-refs record) 0))
         (first (char string 0)))
    (setf (char string 0) (char-upcase first)))
  (reverse:validate-evidence-record record))

(defun assumptions-mutation-producer (record)
  (let* ((string (aref (reverse::evidence-record-assumptions record) 0))
         (first (char string 0)))
    (setf (char string 0) (if (upper-case-p first)
                              (char-downcase first)
                              (char-upcase first))))
  (reverse:validate-evidence-record record))

(defun record-mutation-mismatches (producer record)
  (let ((before (evidence-snapshot record)))
    (funcall producer record)
    (unless (exact-snapshot= before (evidence-snapshot record))
      (list (list :input-mutated before (evidence-snapshot record))))))

(defun input-mutation-mismatches (producer)
  (record-mutation-mismatches producer (fresh-observation)))
