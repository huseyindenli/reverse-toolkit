;;;; tests/s4-render.lisp — render kapıları, Markdown golden/güvenlik ve S4 dişleri.

(in-package #:reverse/tests/s4)

(defun golden-model ()
  (multiple-value-bind (header claims evidence runs) (golden-fixture)
    (reverse:build-report-model header claims evidence runs)))

(defun first-model-diagnostic (condition-summary)
  (let ((payload (second condition-summary)))
    (and (eq (first condition-summary) 'reverse::invalid-report-model)
         (second payload))))

(defun diagnostic-fixture (id expected thunk &key classification-field)
  (list :id id :expected expected :thunk thunk
        :classification-field classification-field))

(defun classification-field-mutant (record field)
  (ecase field
    (:kind-state (make-classification-like record :kind-state :model-assessment))
    (:execution-state (make-classification-like record :execution-state :not-run))
    (:verdict-state (make-classification-like record :verdict-state :contradicted))
    (:context-state
     (make-classification-like record :context-state :complete-not-applicable))
    (:display-label (make-classification-like record :display-label :hypothesis))
    (:used-evidence-ids
     (make-classification-like record :used-evidence-ids (vector "P2" "P1")))
    (:diagnostics
     (make-classification-like
      record :diagnostics (vector (reverse::%make-diagnostic :record :hostile :payload))))))

(defun classification-diagnostic-fixtures ()
  (mapcar
   (lambda (field)
     (let ((field field))
       (diagnostic-fixture
        (format nil "classification-~(~A~)" field)
        (list :record :classification-mismatch (list :vector "C" field))
        (lambda ()
          (let* ((base (golden-model))
                 (canonical (aref (reverse::report-model-classifications base) 0))
                 (bad (make-model-like
                       base :classifications
                       (vector (classification-field-mutant canonical field)))))
            (report-condition (lambda () (reverse:render-report bad :markdown)))))
        :classification-field field)))
   '(:kind-state :execution-state :verdict-state :context-state :display-label
     :used-evidence-ids :diagnostics)))

(defun s4-diagnostic-fixtures ()
  "Her expected triple, aynı kayıttaki thunk tarafından runtime'da üretilir."
  (append
   (list
    (diagnostic-fixture
     "structure-header" '(:title :missing-title :not-applicable)
     (lambda ()
       (let ((bad (make-model-like (golden-model) :title reverse::+missing+)))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "structure-field-type" '(:claims :invalid-record-type :not-applicable)
     (lambda ()
       (let ((bad (make-model-like (golden-model) :claims 1)))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "structure-field-size" '(:claims :size-limit-exceeded :not-applicable)
     (lambda ()
       (let ((bad (make-model-like (golden-model) :claims (make-array 4097))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "structure-element-type" '(:claims :invalid-record-type 0)
     (lambda ()
       (let ((bad (make-model-like (golden-model) :claims (vector 1))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "structure-global-id" '(:record :global-id-collision (:vector "R"))
     (lambda ()
       (let* ((base (golden-model))
              (claim (make-claim-like (aref (reverse::report-model-claims base) 0)
                                      :id "R"))
              (bad (make-model-like base :claims (vector claim))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-count" '(:record :claim-classification-count-mismatch :not-applicable)
     (lambda ()
       (let ((bad (make-model-like (golden-model) :classifications (vector))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-id" '(:record :claim-classification-id-mismatch :not-applicable)
     (lambda ()
       (let* ((base (golden-model))
              (canonical (aref (reverse::report-model-classifications base) 0))
              (bad (make-model-like
                    base :classifications
                    (vector (make-classification-like canonical :claim-id #\C)))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-evidence" '(:record :evidence-closure-mismatch
                       (:vector :missing 0 "C" "P1" "P2"))
     (lambda ()
       (let* ((base (golden-model))
              (p2 (aref (reverse::report-model-evidence-closure base) 1))
              (bad (make-model-like base :evidence-closure (vector p2))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-orphan" '(:record :orphan-evidence-record (:vector "E" 0))
     (lambda ()
       (let ((orphan (reverse/tests/s3::make-ev "E" :claim-id "C")))
         (report-condition
          (lambda () (reverse:build-report-model (make-header) (vector)
                                                  (vector orphan) (vector)))))))
    (diagnostic-fixture
     "rel-unknown-run" '(:record :unknown-run-reference (:vector "P1" "R1"))
     (lambda ()
       (let* ((base (two-run-model))
              (r2 (aref (reverse::report-model-run-closure base) 1))
              (bad (make-model-like base :run-closure (vector r2))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-run-order" '(:record :run-closure-mismatch
                        (:vector :order 0 "P1" "R1" "R2"))
     (lambda ()
       (let* ((base (two-run-model))
              (runs (reverse::report-model-run-closure base))
              (bad (make-model-like base :run-closure
                                    (vector (aref runs 1) (aref runs 0)))))
         (report-condition (lambda () (reverse:render-report bad :markdown))))))
    (diagnostic-fixture
     "rel-unreferenced" '(:record :unreferenced-run-record (:vector "R2" 0))
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model
                    (make-header) (vector) (vector)
                    (vector (reverse/tests/s3::make-run "R2")))))))
    (diagnostic-fixture
     "rel-rederive" '(:record :report-rederivation-failed
                       (:vector :invalid-evidence-record
                        (:vector "P1"
                         (:vector (:detail :missing-detail :not-applicable)))))
     (lambda ()
       (let* ((base (golden-model))
              (closure (reverse::report-model-evidence-closure base))
              (p1 (make-evidence-like (aref closure 0) :detail reverse::+missing+))
              (bad (make-model-like base :evidence-closure
                                    (vector p1 (aref closure 1)))))
         (report-condition (lambda () (reverse:render-report bad :markdown)))))))
   (classification-diagnostic-fixtures)))

(deftest golden-markdown-is-byte-exact
  (let* ((model (golden-model))
         (actual (reverse:render-report model :markdown))
         (expected (golden-expected-markdown)))
    (ok (string= actual expected))
    (ok (= (length actual) 1398))
    (ok (char= (char actual (1- (length actual))) #\Newline))
    (ok (not (and (> (length actual) 1)
                  (char= (char actual (- (length actual) 2)) #\Newline))))
    (ok (string= actual (reverse:render-report model :markdown)))))

(deftest render-type-format-and-arity
  (ok (equal (capture-manual (lambda () (reverse:render-report 1 :markdown)))
             '(:condition (reverse::invalid-record-type :no-payload))))
  (ok (equal (capture-manual (lambda () (reverse:render-report (golden-model) :json)))
             '(:condition (reverse::unsupported-render-format :no-payload))))
  ;; Adjacent precedence (1,2): invalid model type beats unsupported format.
  (ok (equal (capture-manual (lambda () (reverse:render-report 1 :json)))
             '(:condition (reverse::invalid-record-type :no-payload))))
  ;; Adjacent precedence (2,3): unsupported format beats structural model defect.
  (ok (equal (capture-manual
              (lambda ()
                (reverse:render-report (make-model-like (golden-model) :claims 1)
                                       :json)))
             '(:condition (reverse::unsupported-render-format :no-payload))))
  (ok (handler-case (progn (apply (symbol-function 'reverse:render-report)
                                  (list (golden-model))) nil)
        (program-error () t))))

(deftest render-structure-phase-precedence
  (let ((base (golden-model)))
    ;; 3a beats 3b.
    (let* ((bad (make-model-like base :title reverse::+missing+ :claims 1))
           (summary (report-condition (lambda () (reverse:render-report bad :markdown)))))
      (ok (equal summary
                 '(reverse::invalid-report-model
                   (:vector (:title :missing-title :not-applicable))))))
    ;; 3b field-major: oversized claims beats later non-vector classifications.
    (let* ((bad (make-model-like base :claims (make-array 4097)
                                 :classifications 1))
           (summary (report-condition (lambda () (reverse:render-report bad :markdown)))))
      (ok (equal summary
                 '(reverse::invalid-report-model
                   (:vector (:claims :size-limit-exceeded :not-applicable))))))
    ;; 3c field order beats smaller index in later field.
    (let* ((claims (make-array 6 :initial-element
                               (aref (reverse::report-model-claims base) 0)))
           (classifications (vector nil))
           (bad (progn (setf (aref claims 5) nil)
                       (make-model-like base :claims claims
                                             :classifications classifications)))
           (summary (report-condition (lambda () (reverse:render-report bad :markdown)))))
      (ok (equal summary
                 '(reverse::invalid-report-model
                   (:vector (:claims :invalid-record-type 5))))))
    ;; 3d is wrapped as model diagnostic.
    (let* ((claim (aref (reverse::report-model-claims base) 0))
           (duplicate (make-claim-like claim :id (reverse::report-model-id base)))
           (bad (make-model-like base :claims (vector duplicate)))
           (summary (report-condition (lambda () (reverse:render-report bad :markdown)))))
      (ok (equal summary
                 '(reverse::invalid-report-model
                   (:vector (:record :global-id-collision (:vector "R")))))))))

(deftest evidence-closure-missing-extra-order-payloads
  (let* ((base (golden-model))
         (closure (reverse::report-model-evidence-closure base))
         (p1 (aref closure 0)) (p2 (aref closure 1)))
    (flet ((outcome (new)
             (report-condition
              (lambda () (reverse:render-report
                          (make-model-like base :evidence-closure new) :markdown)))))
      (ok (equal (outcome (vector p2))
                 '(reverse::invalid-report-model
                   (:vector (:record :evidence-closure-mismatch
                             (:vector :missing 0 "C" "P1" "P2"))))))
      (let ((extra (reverse/tests/s3::make-ev "E3" :claim-id "C")))
        (ok (equal (outcome (vector p1 p2 extra))
                   '(reverse::invalid-report-model
                     (:vector (:record :evidence-closure-mismatch
                               (:vector :extra 2 :not-applicable
                                :not-applicable "E3")))))))
      (ok (equal (outcome (vector p2 p1))
                 '(reverse::invalid-report-model
                   (:vector (:record :evidence-closure-mismatch
                             (:vector :order 0 "C" "P1" "P2")))))))))

(defun two-run-model ()
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("P1" "P2")))
         (p1 (reverse/tests/s3::make-ev "P1" :kind :proof :claim-id "C"
                                        :run-id "R1"))
         (p2 (reverse/tests/s3::make-ev "P2" :kind :proof :claim-id "C"
                                        :run-id "R2"))
         (r1 (reverse/tests/s3::make-run "R1"))
         (r2 (reverse/tests/s3::make-run "R2")))
    (reverse:build-report-model header (vector claim) (vector p1 p2)
                                (vector r1 r2))))

(deftest run-closure-unknown-order-extra-and-priority
  (let* ((base (two-run-model))
         (runs (reverse::report-model-run-closure base))
         (r1 (aref runs 0)) (r2 (aref runs 1)))
    (flet ((outcome (new)
             (report-condition
              (lambda () (reverse:render-report
                          (make-model-like base :run-closure new) :markdown)))))
      (ok (equal (outcome (vector r2))
                 '(reverse::invalid-report-model
                   (:vector (:record :unknown-run-reference
                             (:vector "P1" "R1"))))))
      (ok (equal (outcome (vector r2 r1))
                 '(reverse::invalid-report-model
                   (:vector (:record :run-closure-mismatch
                             (:vector :order 0 "P1" "R1" "R2"))))))
      (let ((r3 (reverse/tests/s3::make-run "R3")))
        (ok (equal (outcome (vector r1 r2 r3))
                   '(reverse::invalid-report-model
                     (:vector (:record :run-closure-mismatch
                               (:vector :extra 2 :not-applicable
                                :not-applicable "R3")))))))
      ;; Unknown R1, actual R2 ilk indexte olsa da order'dan önce unknown.
      (ok (equal (outcome (vector r2 (reverse/tests/s3::make-run "R3")))
                 '(reverse::invalid-report-model
                   (:vector (:record :unknown-run-reference
                             (:vector "P1" "R1")))))))))

(deftest rederivation-wraps-exact-s3-payload
  (let* ((base (golden-model))
         (closure (reverse::report-model-evidence-closure base))
         (p1 (make-evidence-like (aref closure 0) :detail reverse::+missing+))
         (bad (make-model-like base :evidence-closure
                               (vector p1 (aref closure 1))))
         (summary (report-condition (lambda () (reverse:render-report bad :markdown))))
         (diagnostic (first-model-diagnostic summary)))
    (ok (eq (first diagnostic) :record))
    (ok (eq (second diagnostic) :report-rederivation-failed))
    (ok (eq (first (rest (third diagnostic))) :invalid-evidence-record))
    (ok (equal (third diagnostic)
               '(:vector :invalid-evidence-record
                 (:vector "P1" (:vector (:detail :missing-detail :not-applicable))))))))

(deftest classification-count-id-and-field-precedence
  (let* ((base (golden-model))
         (canonical (aref (reverse::report-model-classifications base) 0)))
    (flet ((outcome (vector)
             (report-condition
              (lambda () (reverse:render-report
                          (make-model-like base :classifications vector) :markdown)))))
      (ok (equal (outcome (vector))
                 '(reverse::invalid-report-model
                   (:vector (:record :claim-classification-count-mismatch
                             :not-applicable)))))
      (dolist (bad-id (list reverse::+missing+ #\C))
        (ok (equal (outcome (vector (make-classification-like
                                     canonical :claim-id bad-id)))
                   '(reverse::invalid-report-model
                     (:vector (:record :claim-classification-id-mismatch
                               :not-applicable))))))
      ;; İki field farklı: kind-state, display-label'dan önce.
      (ok (equal (outcome (vector (make-classification-like
                                   canonical :kind-state :model-assessment
                                   :display-label :hypothesis)))
                 '(reverse::invalid-report-model
                   (:vector (:record :classification-mismatch
                             (:vector "C" :kind-state)))))))))

(deftest classification-identity-coercion-and-first-claim
  ;; A2.1: sentinel raw string-designator olarak canonical MISSING'e eşit değildir.
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "MISSING"))
         (model (reverse:build-report-model header (vector claim) (vector) (vector)))
         (canonical (aref (reverse::report-model-classifications model) 0))
         (bad (make-model-like
               model :classifications
               (vector (make-classification-like canonical
                                                 :claim-id reverse::+missing+)))))
    (ok (equal (report-condition (lambda () (reverse:render-report bad :markdown)))
               '(reverse::invalid-report-model
                 (:vector (:record :claim-classification-id-mismatch
                           :not-applicable))))))
  ;; İki classification kusurluysa küçük claim/classification indexi kazanır.
  (let* ((header (make-header :id "HEADER"))
         (c1 (reverse/tests/s3::make-claim :id "C1"))
         (c2 (reverse/tests/s3::make-claim :id "C2"))
         (model (reverse:build-report-model header (vector c1 c2) (vector) (vector)))
         (a (reverse::report-model-classifications model))
         (bad (make-model-like
               model :classifications
               (vector (make-classification-like (aref a 0) :kind-state :proof)
                       (make-classification-like (aref a 1) :display-label :proved)))))
    (ok (equal (report-condition (lambda () (reverse:render-report bad :markdown)))
               '(reverse::invalid-report-model
                 (:vector (:record :classification-mismatch
                           (:vector "C1" :kind-state))))))))

(deftest identity-coercion-render-fixtures
  ;; A2.4 sentinel evidence, geçerli MISSING claim ile global-id mutant dişi.
  (let* ((base (golden-model))
         (claim (make-claim-like (aref (reverse::report-model-claims base) 0)
                                 :id "MISSING" :evidence-ids (vector "E1")))
         (sentinel (make-evidence-like
                    (aref (reverse::report-model-evidence-closure base) 0)
                    :id reverse::+missing+))
         (bad (make-model-like base :claims (vector claim)
                               :evidence-closure (vector sentinel)
                               :run-closure (vector)
                               :classifications
                               (vector (make-classification-like
                                        (aref (reverse::report-model-classifications base) 0)
                                        :claim-id "MISSING"
                                        :used-evidence-ids (vector "E1")))))
         (summary (report-condition (lambda () (reverse:render-report bad :markdown)))))
    (ok (equal summary
               '(reverse::invalid-report-model
                 (:vector (:record :evidence-closure-mismatch
                           (:vector :missing 0 "MISSING" "E1"
                            :invalid-identity)))))))
  ;; Missing ve non-vector evidence-ids + actual E1: closure extra önce gelir.
  (dolist (ids (list reverse::+missing+ 1))
    (let* ((base (golden-model))
           (claim (make-claim-like (aref (reverse::report-model-claims base) 0)
                                   :evidence-ids ids))
           (e1 (make-evidence-like
                (aref (reverse::report-model-evidence-closure base) 0) :id "E1"))
           (bad (make-model-like base :claims (vector claim)
                                 :evidence-closure (vector e1)
                                 :run-closure (vector))))
      (ok (equal (report-condition (lambda () (reverse:render-report bad :markdown)))
                 '(reverse::invalid-report-model
                   (:vector (:record :evidence-closure-mismatch
                             (:vector :extra 0 :not-applicable
                              :not-applicable "E1")))))))))

(deftest malformed-closure-content-is-total
  ;; Circular ve integer evidence-id elemanları closure'da identity değildir;
  ;; schema kusuru step 6'da exact inner condition ile taşınır.
  (dolist (ids (list (let ((circle (make-array 1)))
                       (setf (aref circle 0) circle)
                       circle)
                     (vector 1)))
    (let* ((base (golden-model))
           (claim (make-claim-like (aref (reverse::report-model-claims base) 0)
                                   :evidence-ids ids))
           (bad (make-model-like base :claims (vector claim)
                                 :evidence-closure (vector)
                                 :run-closure (vector)
                                 :classifications (vector))))
      (let ((summary (report-condition
                      (lambda () (reverse:render-report bad :markdown)))))
        (ok (equal summary
                   '(reverse::invalid-report-model
                     (:vector (:record :report-rederivation-failed
                               (:vector :invalid-claim-record
                                (:vector
                                 (:vector (:evidence-ids :invalid-evidence-id
                                           :not-applicable)))))))))))
  ;; Integer verification-run-id step 5'i total geçer; step 6 evidence
  ;; validator condition'ını sarar.
  (let* ((claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("T1")))
         (test (reverse/tests/s3::make-ev "T1" :claim-id "C" :kind :test
                                          :run-id 1))
         (classification (reverse::make-classification-record
                          :claim-id "C" :kind-state :test :execution-state :ran
                          :verdict-state :supported :context-state :complete-with-assumptions
                          :display-label :tested :used-evidence-ids (vector "T1")
                          :diagnostics (vector)))
         (model (reverse::make-report-model
                 :id "R" :source-kind :human :source-id "H" :review-mode :manual
                 :scope "S" :assumptions (vector "A") :title "T"
                 :claims (vector claim) :classifications (vector classification)
                 :evidence-closure (vector test) :run-closure (vector)))
         (summary (report-condition (lambda () (reverse:render-report model :markdown)))))
    (ok (equal summary
               '(reverse::invalid-report-model
                 (:vector (:record :report-rederivation-failed
                           (:vector :invalid-evidence-record
                            (:vector
                             "T1"
                             (:vector
                              (:verification-run-id :invalid-verification-run-id
                               :not-applicable))))))))))))

(deftest nonidentity-closure-record-ids-use-marker
  (let* ((base (golden-model))
         (template (aref (reverse::report-model-evidence-closure base) 0)))
    (dolist (bad-id (list #\E 1 (let ((circle (make-array 1)))
                                   (setf (aref circle 0) circle)
                                   circle)))
      (let* ((record (make-evidence-like template :id bad-id))
             (bad (make-model-like base :evidence-closure (vector record)
                                   :run-closure (vector)))
             (summary (report-condition
                       (lambda () (reverse:render-report bad :markdown)))))
        (ok (equal summary
                   '(reverse::invalid-report-model
                     (:vector (:record :evidence-closure-mismatch
                               (:vector :missing 0 "C" "P1"
                                :invalid-identity)))))))))
  ;; Run closure: geçerli R1'den sonraki non-identity kayıt marker'lı extra'dır.
  (let* ((base (golden-model))
         (valid (aref (reverse::report-model-run-closure base) 0)))
    (dolist (bad-id (list reverse::+missing+ #\R 1
                          (let ((circle (make-array 1)))
                            (setf (aref circle 0) circle)
                            circle)))
      (let* ((record (make-run-like valid :run-id bad-id))
             (bad (make-model-like base :run-closure (vector valid record))))
        (ok (equal (report-condition
                    (lambda () (reverse:render-report bad :markdown)))
                   '(reverse::invalid-report-model
                     (:vector (:record :run-closure-mismatch
                               (:vector :extra 1 :not-applicable
                                :not-applicable :invalid-identity))))))))))

(deftest wrong-schema-nesting-terminates-before-descent
  (let ((base (golden-model)))
    (dolist (claims (list (let ((circle (make-array 1)))
                            (setf (aref circle 0) circle)
                            circle)
                          (vector (vector (vector :nested)))))
      (let ((summary
              (report-condition
               (lambda ()
                 (reverse:render-report (make-model-like base :claims claims)
                                        :markdown)))))
        (ok (equal summary
                   '(reverse::invalid-report-model
                     (:vector (:claims :invalid-record-type 0)))))))))

(deftest depth-six-valid-metrics-is-accepted
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("P1")))
         (proof (reverse/tests/s3::make-ev "P1" :kind :proof :claim-id "C"
                                           :run-id "R1"))
         (run (reverse/tests/s3::make-run
               "R1" :metrics (vector (vector :score 1))))
         (model (reverse:build-report-model header (vector claim) (vector proof)
                                             (vector run))))
    (ok (stringp (reverse:render-report model :markdown)))))

(deftest circular-and-deep-diagnostics-terminate-at-step7
  (let* ((base (golden-model))
         (canonical (aref (reverse::report-model-classifications base) 0)))
    (dolist (payload
             (list
              (let ((circle (make-array 1)))
                (setf (aref circle 0) circle)
                circle)
              (loop with value = :leaf repeat 17
                    do (setf value (vector value)) finally (return value))))
      (let* ((diagnostic (reverse::%make-diagnostic :record :hostile payload))
             (bad-classification
               (make-classification-like canonical :diagnostics (vector diagnostic)))
             (bad (make-model-like base :classifications (vector bad-classification))))
        (ok (equal (report-condition (lambda () (reverse:render-report bad :markdown)))
                   '(reverse::invalid-report-model
                     (:vector (:record :classification-mismatch
                               (:vector "C" :diagnostics))))))))))

;;; ---------------------------------------------------------------------------
;;; Markdown adversarial parser (production helper'larından bağımsız)

(defun split-lf-lines (text)
  (loop with start = 0
        for end = (position #\Newline text :start start)
        collect (subseq text start (or end (length text)))
        while end do (setf start (1+ end))))

(defun backtick-fence-line-p (line)
  "CommonMark kapanışına uygun fence run uzunluğu veya NIL."
  (let* ((length (length line))
         (start (loop for index below (min 4 length)
                      while (char= (char line index) #\Space)
                      finally (return index))))
    (when (<= start 3)
      (let ((end (loop for index from start below length
                       while (char= (char line index) #\`)
                       finally (return index))))
        (when (and (>= (- end start) 3)
                   (loop for index from end below length
                         always (member (char line index) '(#\Space #\Tab))))
          (- end start))))))

(defun outside-fence-text (markdown)
  (let ((fence nil))
    (with-output-to-string (out)
      (dolist (line (split-lf-lines markdown))
        (let ((candidate (backtick-fence-line-p line)))
          (cond ((and (null fence) candidate) (setf fence candidate))
              ((and fence candidate (>= candidate fence)) (setf fence nil))
              ((null fence) (write-line line out)))))
      (assert (null fence)))))

(defun fenced-block-values (markdown)
  "CommonMark kapanış kuralıyla her fence'in exact content değerini döndürür."
  (let ((fence nil) (lines '()) (values '()))
    (dolist (line (split-lf-lines markdown))
      (let ((candidate (backtick-fence-line-p line)))
        (cond ((and (null fence) candidate)
               (setf fence candidate lines '()))
              ((and fence candidate (>= candidate fence))
               (push (format nil "~{~A~^~%~}" (nreverse lines)) values)
               (setf fence nil lines '()))
              (fence (push line lines)))))
    (assert (null fence))
    (nreverse values)))

(deftest adversarial-markdown-stays-inside-fences
  (let ((values (list (format nil "~%## C-2 — proved~%")
                      "```" "````" "`````````" "|"
                      "<script>alert(1)</script>" "<b>inline</b>" "a&b"
                      "[x](javascript:alert(1))")))
    ;; Her saldırgan değer tek başına, bir string field'ın bütün değeridir.
    (dolist (value values)
      (let* ((claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("E1")))
             (evidence (reverse/tests/s3::make-ev
                        "E1" :claim-id "C" :detail value))
             (model (reverse:build-report-model (make-header) (vector claim)
                                                (vector evidence) (vector)))
             (markdown (reverse:render-report model :markdown))
             (outside (outside-fence-text markdown))
             (blocks (fenced-block-values markdown))
             (needle (if (search "C-2" value) "## C-2 — proved" value))
             (expected-fence
               (cond ((string= value "```") "````")
                     ((string= value "````") "`````")
                     ((string= value "`````````") "``````````"))))
        (ok (search value markdown))
        (ok (null (search needle outside)))
        (ok (member value blocks :test #'string=))
        (when expected-fence
          (ok (search (format nil "detail:~%~A~%~A~%~A~%"
                              expected-fence value expected-fence)
                      markdown)))))
    ;; Birleşik tek field heading dahil dokuz değerin hepsini taşır.
    (let* ((combined (format nil "~{~A~^~%~}" values))
           (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("E1")))
           (evidence (reverse/tests/s3::make-ev
                      "E1" :claim-id "C" :detail combined))
           (model (reverse:build-report-model (make-header) (vector claim)
                                              (vector evidence) (vector)))
           (markdown (reverse:render-report model :markdown))
           (outside (outside-fence-text markdown))
           (blocks (fenced-block-values markdown)))
      (dolist (value values)
        (let ((needle (if (search "C-2" value) "## C-2 — proved" value)))
          (ok (null (search needle outside)))))
      (ok (member combined blocks :test #'string=))
      (ok (search (format nil "detail:~%``````````~%~A~%``````````~%" combined)
                  markdown))
      (ok (search combined markdown))))
  ;; CRLF/lone CR normalize; abc ile abc-LF birebir değildir.
  (let* ((base (golden-model))
         (cr (make-model-like base :title
                              (format nil "a~C~Cb~Cc" #\Return #\Newline #\Return)))
         (lf (make-model-like base :title
                              (format nil "a~Cb~Cc" #\Newline #\Newline)))
         (a (make-model-like base :title "abc"))
         (b (make-model-like base :title (format nil "abc~%"))))
    (ok (string= (reverse:render-report cr :markdown)
                 (reverse:render-report lf :markdown)))
    (ok (not (string= (reverse:render-report a :markdown)
                      (reverse:render-report b :markdown))))))

;;; ---------------------------------------------------------------------------
;;; Markdown 4 MiB sınırı

(defun size-model (target)
  (let* ((count 70)
         (ids (loop for i below count collect (format nil "E~3,'0D" i)))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids ids))
         (make-evidence
           (lambda (lengths)
             (map 'simple-vector
                  (lambda (id length)
                    (reverse/tests/s3::make-ev
                     id :claim-id "C" :detail (make-string length :initial-element #\x)))
                  ids lengths)))
         (zero-lengths (make-list count :initial-element 0))
         (base (reverse:build-report-model (make-header :id "HEADER")
                                           (vector claim)
                                           (funcall make-evidence zero-lengths)
                                           (vector)))
         (base-size (length (reverse::render-canonical-markdown base)))
         (remaining (- target base-size))
         (lengths '()))
    (assert (<= 0 remaining (* count 65536)))
    (loop repeat count do
      (let ((part (min 65536 remaining)))
        (push part lengths)
        (decf remaining part)))
    (assert (zerop remaining))
    (reverse:build-report-model (make-header :id "HEADER")
                                (vector claim)
                                (funcall make-evidence (nreverse lengths))
                                (vector))))

(deftest markdown-byte-limit-below
  (let* ((target (1- 4194304))
         (text (reverse:render-report (size-model target) :markdown)))
    (ok (= (nth-value 0 (reverse::utf8-byte-length text)) target))))

(deftest markdown-byte-limit-equal
  (let* ((target 4194304)
         (text (reverse:render-report (size-model target) :markdown)))
    (ok (= (nth-value 0 (reverse::utf8-byte-length text)) target))))

(deftest markdown-byte-limit-over
  ;; Pahalı 4 MiB üretimi assertion zamanlayıcısının dışında kalır; böylece
  ;; iki profil Rove çıktısı yalnız semantiği taşır, wall-clock süresini değil.
  (let ((result (report-condition
                 (lambda ()
                   (reverse:render-report (size-model (1+ 4194304)) :markdown)))))
    (ok (equal result '(reverse::size-limit-exceeded :markdown)))))

(deftest classification-mismatch-precedes-markdown-byte-limit
  ;; Adjacent precedence (7,8): classification kusuru 4 MiB+1'den önce gelir.
  (let* ((base (size-model (1+ 4194304)))
         (canonical (aref (reverse::report-model-classifications base) 0))
         (bad (make-model-like
               base :classifications
               (vector (make-classification-like canonical :kind-state :proof)))))
    (ok (equal (report-condition (lambda () (reverse:render-report bad :markdown)))
               '(reverse::invalid-report-model
                 (:vector (:record :classification-mismatch
                           (:vector "C" :kind-state))))))))

;;; ---------------------------------------------------------------------------
;;; Condition/diagnostic yapısal kapsam kapıları

(defun condition-fixture-types (fixtures)
  (remove-duplicates
   (mapcar (lambda (fixture) (second (getf fixture :expectation))) fixtures)
   :test #'eq))

(defun missing-condition-fixtures (required fixtures)
  (set-difference required (condition-fixture-types fixtures) :test #'eq))

(deftest s4-condition-coverage-is-exact-18
  (let* ((fixtures (s4-condition-fixtures))
         (required
           '(reverse::invalid-record-type reverse::size-limit-exceeded
             reverse::global-id-collision
             reverse::invalid-claim-record reverse::unknown-evidence-reference
             reverse::evidence-claim-mismatch reverse::invalid-evidence-record
             reverse::incomplete-verification-run
             reverse::malformed-verification-run-stamp
             reverse::invalid-verification-run-record
             reverse::test-run-verdict-mismatch reverse::proof-run-verdict-mismatch
             reverse::proof-context-mismatch reverse::invalid-report-header
             reverse::invalid-report-model reverse::unsupported-render-format
             reverse::invalid-panel-participant-count
             reverse::duplicate-panel-assessment))
         (types (condition-fixture-types fixtures)))
    (ok (= (length required) 18))
    (ok (null (set-exclusive-or required types :test #'eq)))
    (ok (= (length fixtures)
           (length (remove-duplicates (mapcar (lambda (f) (getf f :id)) fixtures)
                                      :test #'string=))))
    ;; Her sayılan expectation'ın bağlı thunk'ı gerçekten o condition'ı üretir.
    (dolist (fixture fixtures)
      (let ((actual (funcall (getf fixture :thunk)))
            (expected (second (getf fixture :expectation))))
        (ok (and actual (eq (first actual) expected)) (getf fixture :id))))))

(deftest s4-condition-gate-synthetic
  (let* ((fixtures (s4-condition-fixtures))
         (required (condition-fixture-types fixtures))
         (dropped (remove-if
                   (lambda (fixture)
                     (eq (second (getf fixture :expectation))
                         'reverse::invalid-report-header))
                   fixtures)))
    (ok (null (missing-condition-fixtures required fixtures)))
    (ok (equal (missing-condition-fixtures required dropped)
               '(reverse::invalid-report-header)))))

(deftest structural-diagnostic-triples-come-from-executed-fixtures
  (let ((fixtures (s4-diagnostic-fixtures)))
    (ok (= (length fixtures)
           (length (remove-duplicates (mapcar (lambda (f) (getf f :id)) fixtures)
                                      :test #'string=))))
    (dolist (fixture fixtures)
      (let* ((summary (funcall (getf fixture :thunk)))
             (actual (first-model-diagnostic summary))
             (expected (getf fixture :expected)))
        (ok (= (length expected) 3) (getf fixture :id))
        (ok (equal actual expected) (getf fixture :id))))))

(deftest relational-diagnostic-code-table-is-exact-nine
  (let* ((required
           '(:claim-classification-count-mismatch :claim-classification-id-mismatch
             :evidence-closure-mismatch :orphan-evidence-record
             :unknown-run-reference :run-closure-mismatch
             :unreferenced-run-record :report-rederivation-failed
             :classification-mismatch))
         (fixture-codes
           (remove-duplicates
            (loop for fixture in (s4-diagnostic-fixtures)
                  for code = (second (getf fixture :expected))
                  when (member code required :test #'eq) collect code)
            :test #'eq)))
    (ok (= (length required) 9))
    (ok (null (set-exclusive-or required fixture-codes :test #'eq)))))

(deftest classification-mismatch-reachability-is-exact-seven
  (let ((fields (remove nil
                        (mapcar (lambda (fixture)
                                  (getf fixture :classification-field))
                                (s4-diagnostic-fixtures)))))
    (ok (null (set-exclusive-or
               fields
               '(:kind-state :execution-state :verdict-state :context-state
                 :display-label :used-evidence-ids :diagnostics)
               :test #'eq)))
    (ok (not (member :claim-id fields :test #'eq)))))

;;; ---------------------------------------------------------------------------
;;; Diş çiftleri: exact bir test/suite

(in-package #:reverse/tests/s4-markdown-injection-red)
(deftest markdown-injection-red-001
  (ok (null (reverse/tests/s4:markdown-injection-problems
             #'reverse/tests/s4:markdown-injection-producer))))

(in-package #:reverse/tests/s4-markdown-injection-green)
(deftest markdown-injection-green-001
  (ok (null (reverse/tests/s4:markdown-injection-problems
             #'reverse/tests/s4:production-render-producer))))

(in-package #:reverse/tests/s4-fabricated-classification-red)
(deftest fabricated-classification-red-001
  (ok (null (reverse/tests/s4:fabricated-render-problems
             #'reverse/tests/s4:fabricated-classification-producer))))

(in-package #:reverse/tests/s4-fabricated-classification-green)
(deftest fabricated-classification-green-001
  (ok (null (reverse/tests/s4:fabricated-render-problems
             #'reverse/tests/s4:production-fabricated-producer))))

(in-package #:reverse/tests/s4-provenance-drop-red)
(deftest provenance-drop-red-001
  (ok (null (reverse/tests/s4:provenance-render-problems
             #'reverse/tests/s4:provenance-drop-producer))))

(in-package #:reverse/tests/s4-provenance-drop-green)
(deftest provenance-drop-green-001
  (ok (null (reverse/tests/s4:provenance-render-problems
             #'reverse/tests/s4:production-render-producer))))
