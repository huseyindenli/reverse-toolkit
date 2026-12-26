;;;; tests/s4-report.lisp — `build-report-model` exact kapıları ve closure.

(in-package #:reverse/tests/s4)

(defun report-condition (thunk)
  (let ((result (capture-manual thunk)))
    (and (eq (first result) :condition) (second result))))

(defun condition-type= (condition type)
  (and condition (eq (first condition) type)))

(defun one-claim-inputs (&key (kind :observation) (run-p nil))
  (let* ((claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("E1")))
         (evidence (reverse/tests/s3::make-ev
                    "E1" :claim-id "C" :kind kind
                    :run-id (if run-p "R1" :default)))
         (runs (if run-p (vector (reverse/tests/s3::make-run "R1")) (vector))))
    (values (make-header :id "HEADER") (vector claim) (vector evidence) runs)))

(deftest build-basic-order-copy-and-signature
  (let* ((header (make-header :id "HEADER"))
         (c1 (reverse/tests/s3::make-claim :id "C1" :evidence-ids '("E1")))
         (c2 (reverse/tests/s3::make-claim :id "C2" :evidence-ids '("E2")))
         (e1 (reverse/tests/s3::make-ev "E1" :claim-id "C1"))
         (e2 (reverse/tests/s3::make-ev "E2" :claim-id "C2"))
         (claims (vector c1 c2)) (evidence (vector e2 e1)) (runs (vector))
         (before (reverse/tests/s3::deep-snapshot (list header claims evidence runs)))
         (input-table (reverse/tests/s3::reachable-objects
                       (list header claims evidence runs)))
         (model (reverse:build-report-model header claims evidence runs)))
    (ok (= (length (reverse::report-model-classifications model)) 2))
    (ok (equal (map 'list #'reverse::evidence-record-id
                    (reverse::report-model-evidence-closure model))
               '("E1" "E2")))
    (loop for claim across claims
          for classification across (reverse::report-model-classifications model)
          do (ok (equal (reverse/tests/s3::classification-fields classification)
                        (reverse/tests/s3::classification-fields
                         (reverse:classify-claim claim evidence runs)))))
    (ok (equal before (reverse/tests/s3::deep-snapshot
                       (list header claims evidence runs))))
    (ok (notany (lambda (object) (gethash object input-table))
                (nth-value 1 (reverse/tests/s3::reachable-objects model))))
    (ok (handler-case
            (progn (apply (symbol-function 'reverse:build-report-model)
                          (list header claims evidence runs (vector))) nil)
          (program-error () t)))))

(deftest build-calls-classify-exactly-once-per-claim
  (let ((calls 0)
        (tag 'reverse/tests/s4::count-build-classifications))
    (unwind-protect
         (progn
           (sb-int:encapsulate
            'reverse:classify-claim tag
            (lambda (original claim evidence runs)
              (incf calls)
              (funcall original claim evidence runs)))
           (let* ((header (make-header :id "HEADER"))
                  (c1 (reverse/tests/s3::make-claim :id "C1"))
                  (c2 (reverse/tests/s3::make-claim :id "C2"))
                  (model (reverse:build-report-model
                          header (vector c1 c2) (vector) (vector))))
             (ok (= calls 2))
             (ok (= (length (reverse::report-model-classifications model)) 2))))
      (sb-int:unencapsulate 'reverse:classify-claim tag))))

(deftest build-propagates-all-step6-s3-conditions
  ;; İlk üç condition build'in kendi phase 1/2/4 kapılarında ayrıca sınanır.
  (dolist (name (set-difference reverse/tests/s3::+s3-condition-names+
                                '("invalid-record-type" "size-limit-exceeded"
                                  "global-id-collision")
                                :test #'string=))
    (let* ((type (find-symbol (string-upcase name) "REVERSE"))
           (fixture (first (reverse/tests/s3:fixtures-expecting
                            type (reverse/tests/s3:all-fixtures)))))
      (ok fixture name)
      (multiple-value-bind (claim evidence runs) (funcall (second fixture))
        (let ((direct (report-condition
                       (lambda () (reverse:classify-claim claim evidence runs))))
              (through-build
                (report-condition
                 (lambda ()
                   (reverse:build-report-model
                    (make-header :id "HEADER-UNIQUE-S4")
                    (vector claim) evidence runs)))))
          (ok (equal direct through-build) name))))))

(deftest build-orphan-and-unreferenced-payloads
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("E1")))
         (e1 (reverse/tests/s3::make-ev "E1" :claim-id "C"))
         (e2 (reverse/tests/s3::make-ev "E2" :claim-id "C"))
         (orphan (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector claim) (vector e1 e2) (vector))))))
    (ok (equal orphan
               '(reverse::invalid-report-model
                 (:vector (:record :orphan-evidence-record (:vector "E2" 1)))))))
  (multiple-value-bind (header claims evidence runs) (one-claim-inputs)
    (declare (ignore runs))
    (let ((condition
            (report-condition
             (lambda ()
               (reverse:build-report-model
                header claims evidence (vector (reverse/tests/s3::make-run "R2")))))))
      (ok (equal condition
                 '(reverse::invalid-report-model
                   (:vector (:record :unreferenced-run-record (:vector "R2" 0)))))))))

(deftest build-size-limit-payloads-and-precedence
  (let ((header (make-header :id "HEADER"))
        (big (make-array 4097)))
    (dolist (case `((:claims ,big ,(vector) ,(vector))
                    (:evidence ,(vector) ,big ,(vector))
                    (:runs ,(vector) ,(vector) ,big)))
      (destructuring-bind (expected claims evidence runs) case
        (let ((condition (report-condition
                          (lambda () (reverse:build-report-model
                                      header claims evidence runs)))))
          (ok (equal condition (list 'reverse::size-limit-exceeded expected))))))
    ;; Claims ve evidence birlikte oversized: claims kazanır.
    (ok (equal (report-condition
                (lambda () (reverse:build-report-model header big big (vector))))
               '(reverse::size-limit-exceeded :claims)))))

(deftest build-global-id-order-and-duplicate-claim
  (let ((header (make-header :id "HEADER")))
    ;; [X,Y,Y,X]: ikinci occurrence'ı önce görülen Y.
    (let ((claims (map 'simple-vector
                       (lambda (id) (reverse/tests/s3::make-claim :id id))
                       '("X" "Y" "Y" "X"))))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header claims (vector) (vector))))
                 '(reverse::global-id-collision "Y"))))
    ;; Tek global seen set: claim X, evidence X; evidence Y,Y daha sonra.
    (let* ((claim (reverse/tests/s3::make-claim :id "X"))
           (e1 (reverse/tests/s3::make-ev "X" :claim-id "OTHER"))
           (e2 (reverse/tests/s3::make-ev "Y" :claim-id "OTHER"))
           (e3 (reverse/tests/s3::make-ev "Y" :claim-id "OTHER")))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector claim) (vector e1 e2 e3) (vector))))
                 '(reverse::global-id-collision "X"))))
    ;; Header/run collision daha geçtir; duplicate claim önce kazanır.
    (let ((c1 (reverse/tests/s3::make-claim :id "X"))
          (c2 (reverse/tests/s3::make-claim :id "X"))
          (run (reverse/tests/s3::make-run "HEADER")))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector c1 c2) (vector) (vector run))))
                 '(reverse::global-id-collision "X"))))
    ;; §12.16f.
    (let ((c1 (reverse/tests/s3::make-claim :id "C"))
          (c2 (reverse/tests/s3::make-claim :id "C")))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector c1 c2) (vector) (vector))))
                 '(reverse::global-id-collision "C"))))))

(deftest build-within-phase-first-defect
  (let ((header (make-header :id "HEADER")))
    ;; Phase 6: first claim's diagnostics.
    (let* ((c1 (reverse/tests/s3::make-claim :id "C1"
                                             :statement reverse::+missing+))
           (c2 (reverse/tests/s3::make-claim :id "C2"
                                             :evidence-ids reverse::+missing+))
           (condition (report-condition
                       (lambda () (reverse:build-report-model
                                   header (vector c1 c2) (vector) (vector))))))
      (ok (eq (first condition) 'reverse::invalid-claim-record))
      (ok (equal (second condition)
                 '(:diagnostics (:vector (:statement :missing-statement
                                          :not-applicable))))))
    ;; Phase 7 input order: closure E1, sonra input orphan E2, E3.
    (let* ((claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("E1")))
           (e1 (reverse/tests/s3::make-ev "E1" :claim-id "C"))
           (e2 (reverse/tests/s3::make-ev "E2" :claim-id "C"))
           (e3 (reverse/tests/s3::make-ev "E3" :claim-id "C")))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector claim) (vector e1 e2 e3) (vector))))
                 '(reverse::invalid-report-model
                   (:vector (:record :orphan-evidence-record (:vector "E2" 1)))))))
    ;; Phase 8 input order: R1 referenced; R2 then R3 are unreferenced.
    (let* ((claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("T1")))
           (test (reverse/tests/s3::make-ev "T1" :claim-id "C" :kind :test
                                            :run-id "R1"))
           (r2 (reverse/tests/s3::make-run "R2"))
           (r1 (reverse/tests/s3::make-run "R1"))
           (r3 (reverse/tests/s3::make-run "R3")))
      (ok (equal (report-condition
                  (lambda () (reverse:build-report-model
                              header (vector claim) (vector test)
                              (vector r2 r1 r3))))
                 '(reverse::invalid-report-model
                   (:vector (:record :unreferenced-run-record (:vector "R2" 0)))))))))

(deftest build-identity-coercion-fixtures
  ;; A2.3: valid MISSING run + sentinel run.
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("T1")))
         (test (reverse/tests/s3::make-ev "T1" :claim-id "C" :kind :test
                                          :run-id "MISSING"))
         (valid (reverse/tests/s3::make-run "MISSING"))
         (sentinel (reverse/tests/s3::make-run reverse::+missing+)))
    (ok (equal
         (report-condition
          (lambda () (reverse:build-report-model
                      header (vector claim) (vector test) (vector valid sentinel))))
         '(reverse::invalid-report-model
           (:vector (:record :unreferenced-run-record
                     (:vector :invalid-identity 1)))))))
  ;; A1.1 fixture 1: valid MISSING evidence + sentinel orphan.
  (let* ((header (make-header :id "HEADER"))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids '("MISSING")))
         (valid (reverse/tests/s3::make-ev "MISSING" :claim-id "C"))
         (sentinel (reverse/tests/s3::make-ev reverse::+missing+ :claim-id "C")))
    (ok (equal
         (report-condition
          (lambda () (reverse:build-report-model
                      header (vector claim) (vector valid sentinel) (vector))))
         '(reverse::invalid-report-model
           (:vector (:record :orphan-evidence-record
                     (:vector :invalid-identity 1))))))))

(defun condition-fixture (id type thunk)
  "Coverage verisi ile gerçekten çalıştırılan fixture'ı aynı kayıtta bağlar."
  (list :id id :expectation (list :signals type) :thunk thunk))

(defun step6-condition-fixture (name)
  (let* ((type (find-symbol (string-upcase name) "REVERSE"))
         (fixture (first (reverse/tests/s3:fixtures-expecting
                          type (reverse/tests/s3:all-fixtures)))))
    (assert fixture)
    (condition-fixture
     (format nil "build-step6-~A" name) type
     (lambda ()
       (multiple-value-bind (claim evidence runs) (funcall (second fixture))
         (report-condition
          (lambda ()
            (reverse:build-report-model (make-header :id "HEADER-UNIQUE-S4")
                                        (vector claim) evidence runs))))))))

(defun s4-condition-fixtures ()
  "Taze, executable S4 condition fixture kayıtları; kapılar bu listeyi sayar."
  (append
   (list
    (condition-fixture
     "build-step1-header" 'reverse::invalid-record-type
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model 1 (vector) (vector) (vector))))))
    (condition-fixture
     "build-step2-claims" 'reverse::size-limit-exceeded
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model (make-header) (make-array 4097)
                                                (vector) (vector))))))
    (condition-fixture
     "build-step3-claim-element" 'reverse::invalid-record-type
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model (make-header) (vector 1)
                                                (vector) (vector))))))
    (condition-fixture
     "build-step4-global-id" 'reverse::global-id-collision
     (lambda ()
       (let ((claim (reverse/tests/s3::make-claim :id "R")))
         (report-condition
          (lambda () (reverse:build-report-model (make-header :id "R")
                                                  (vector claim) (vector) (vector)))))))
    (condition-fixture
     "build-step5-header" 'reverse::invalid-report-header
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model (make-header :title reverse::+missing+)
                                                (vector) (vector) (vector))))))
    (condition-fixture
     "build-step5-header-multiple" 'reverse::invalid-report-header
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model
                    (make-header :review-mode :bogus :title "")
                    (vector) (vector) (vector))))))
    (condition-fixture
     "build-step7-orphan" 'reverse::invalid-report-model
     (lambda ()
       (let ((orphan (reverse/tests/s3::make-ev "E" :claim-id "C")))
         (report-condition
          (lambda () (reverse:build-report-model (make-header) (vector)
                                                  (vector orphan) (vector)))))))
    (condition-fixture
     "build-step8-panel-count" 'reverse::invalid-panel-participant-count
     (lambda ()
       (report-condition
        (lambda () (reverse:build-report-model (make-header :review-mode :panel)
                                                (vector) (vector) (vector))))))
    (condition-fixture
     "build-step9-panel-duplicate" 'reverse::duplicate-panel-assessment
     (lambda ()
       (multiple-value-bind (claims evidence)
           (panel-records '(("C1" ("M1" "a" :supports) ("M2" "a" :contradicts))))
         (report-condition
          (lambda () (reverse:build-report-model (make-header :review-mode :panel)
                                                  claims evidence (vector)))))))
    (condition-fixture
     "render-step2-format" 'reverse::unsupported-render-format
     (lambda ()
       (report-condition (lambda () (reverse:render-report (golden-model) :json)))))
    )
   (mapcar #'step6-condition-fixture
           '("invalid-claim-record" "unknown-evidence-reference"
             "evidence-claim-mismatch" "invalid-evidence-record"
             "incomplete-verification-run" "malformed-verification-run-stamp"
             "invalid-verification-run-record" "test-run-verdict-mismatch"
             "proof-run-verdict-mismatch" "proof-context-mismatch"))))

(deftest build-phase-1-3-5-fixtures-are-exact
  (ok (equal (report-condition
              (lambda () (reverse:build-report-model 1 (vector) (vector) (vector))))
             '(reverse::invalid-record-type :no-payload)))
  (ok (equal (report-condition
              (lambda () (reverse:build-report-model (make-header) (vector 1)
                                                      (vector) (vector))))
             '(reverse::invalid-record-type :no-payload)))
  ;; B10 S2 (S-0028): eski PANEL redleri yerine kapalı enum negatifi ve
  ;; MANUAL §7.4 adım 5–10 composition ilk-kusur vakaları.
  (ok (equal (report-condition
              (lambda () (reverse:build-report-model
                          (make-header :review-mode :bogus :title "")
                          (vector) (vector) (vector))))
             '(reverse::invalid-report-header
               (:vector (:review-mode :invalid-review-mode :not-applicable)
                        (:title :invalid-title :not-applicable)))))
  (flet ((build (mode specs &key orphan runs)
           (multiple-value-bind (claims evidence) (panel-records specs)
             (report-condition
              (lambda ()
                (reverse:build-report-model
                 (make-header :review-mode mode) claims
                 (if orphan (concatenate 'simple-vector evidence (vector orphan)) evidence)
                 (or runs (vector))))))))
    (ok (equal (build :panel '())
               '(reverse::invalid-panel-participant-count (:actual-count 0))))
    (ok (equal (build :panel '(("C1" ("M1" "a" :supports) ("M2" "b" :supports)
                                ("M3" "c" :supports))))
               '(reverse::invalid-panel-participant-count (:actual-count 3))))
    (ok (equal (build :panel '(("C1" ("M1" "a" :supports) ("M2" "b" :supports)
                                ("M3" "b" :uncertain))
                               ("C2" ("M4" "a" :supports) ("M5" "a" :supports))))
               '(reverse::duplicate-panel-assessment
                 (:evidence-id "M3" :claim-id "C1" :source-id "b"))))
    ;; adım 8 adım 9'dan önce: üç participant ve duplicate birlikte.
    (ok (equal (build :panel '(("C1" ("M1" "a" :supports) ("M2" "a" :supports))
                               ("C2" ("M3" "b" :supports) ("M4" "c" :supports))))
               '(reverse::invalid-panel-participant-count (:actual-count 3))))
    ;; adım 7 adım 8'den önce: orphan model-assessment, sıfır participant.
    (ok (equal (build :panel '()
                      :orphan (panel-assessment "M9" "a" :supports :claim-id "C9"))
               '(reverse::invalid-report-model
                 (:vector (:record :orphan-evidence-record (:vector "M9" 0))))))
    ;; adım 9 adım 10'dan önce: duplicate ve başvurulmayan run.
    (ok (equal (build :panel '(("C1" ("M1" "a" :supports) ("M2" "a" :supports)))
                      :runs (vector (reverse/tests/s3::make-run "RX")))
               '(reverse::duplicate-panel-assessment
                 (:evidence-id "M2" :claim-id "C1" :source-id "a"))))
    ;; Başka claim veya başka source-id duplicate değildir.
    (ok (eq (first (capture-manual
                    (lambda ()
                      (multiple-value-bind (claims evidence)
                          (panel-records '(("C1" ("M1" "a" :supports))
                                           ("C2" ("M2" "a" :contradicts))))
                        (reverse:build-report-model (make-header :review-mode :panel)
                                                    claims evidence (vector))))))
            :value))
    ;; Aynı kayıtlar manual/single header altında composition kapısına girmez.
    (dolist (mode '(:manual :single))
      (ok (null (build mode '())))
      (ok (null (build mode '(("C1" ("M1" "a" :supports) ("M2" "a" :supports))
                              ("C2" ("M3" "b" :supports) ("M4" "c" :supports)))))))))

;;; ---------------------------------------------------------------------------
;;; B09 S2 (S-0026): SINGLE ve karışık mod report build/render

(defun mode-golden-markdown (modes)
  "Golden Markdown; dört `review-mode` satırı sırasıyla MODES ile."
  (let ((remaining modes))
    (with-output-to-string (out)
      (dolist (line +golden-lines+)
        (write-string (if (string= line "review-mode: `manual`")
                          (format nil "review-mode: `~(~A~)`" (pop remaining))
                          line)
                      out)
        (write-char #\Newline out)))))

(deftest single-and-mixed-review-modes-build-and-render
  ;; Header, claim ve iki evidence'ın 16 manual/single birleşimi kabul edilir;
  ;; kayıt modları miras/coercion olmadan korunur; Markdown yalnız review-mode
  ;; satırlarında golden'dan ayrılır, classification aynı kalır.
  (let ((count 0) (problems '()))
    (dolist (h '(:manual :single))
      (dolist (c '(:manual :single))
        (dolist (e1 '(:manual :single))
          (dolist (e2 '(:manual :single))
            (incf count)
            (multiple-value-bind (header claims evidence runs) (golden-fixture)
              (let* ((modes (list h c e1 e2))
                     (header (reverse/tests/s3::with-review-mode header :manual h))
                     (claims (vector (reverse/tests/s3::with-review-mode
                                      (aref claims 0) :manual c)))
                     (evidence (vector (reverse/tests/s3::with-review-mode
                                        (aref evidence 0) :manual e1)
                                       (reverse/tests/s3::with-review-mode
                                        (aref evidence 1) :manual e2)))
                     (outcome (capture-manual
                               (lambda () (reverse:build-report-model
                                           header claims evidence runs)))))
                (if (not (eq (first outcome) :value))
                    (push (list modes :build (second outcome)) problems)
                    (let* ((model (second outcome))
                           (closure (reverse::report-model-evidence-closure model))
                           (actual (list (reverse::report-model-review-mode model)
                                         (reverse::claim-record-review-mode
                                          (aref (reverse::report-model-claims model) 0))
                                         (reverse::evidence-record-review-mode (aref closure 0))
                                         (reverse::evidence-record-review-mode (aref closure 1)))))
                      (unless (equal actual modes)
                        (push (list modes :model actual) problems))
                      (unless (equal (capture-manual
                                      (lambda () (reverse:render-report model :markdown)))
                                     (list :value (mode-golden-markdown modes)))
                        (push (list modes :markdown) problems))))))))))
    (ok (= count 16))
    (ok (= (count "review-mode: `manual`" +golden-lines+ :test #'string=) 4))
    (ok (null problems))))

(deftest new-condition-classes-are-private-read-only
  (dolist (symbol '(reverse::invalid-report-header reverse::invalid-report-model
                    reverse::unsupported-render-format
                    reverse::invalid-panel-participant-count
                    reverse::duplicate-panel-assessment))
    (ok (eq (nth-value 1 (find-symbol (symbol-name symbol) "REVERSE")) :internal))
    (ok (subtypep symbol 'reverse::manual-contract-error))
    (dolist (slot (sb-mop:class-direct-slots (find-class symbol)))
      (ok (= (length (sb-mop:slot-definition-readers slot)) 1))
      (ok (null (sb-mop:slot-definition-writers slot))))))

;;; ---------------------------------------------------------------------------
;;; B10 S2 (S-0028): PANEL composition ve Markdown

(defun panel-assessment (id source-id stance &key (claim-id "C") (detail "D")
                                                 (review-mode :manual))
  "Geçerli model-assessment/ran/inconclusive evidence kaydı."
  (reverse/tests/s3::make-ev id :kind :model-assessment :verdict :inconclusive
                                :stance stance :source-id source-id :claim-id claim-id
                                :detail detail :scope "S" :review-mode review-mode))

(defun panel-records (specs)
  "SPECS: her claim için (claim-id (evidence-id source-id stance) ...).
(values claims evidence) taze simple-vector'leri."
  (let ((claims '()) (evidence '()))
    (dolist (spec specs)
      (destructuring-bind (claim-id &rest items) spec
        (push (reverse/tests/s3::make-claim :id claim-id :evidence-ids (mapcar #'first items))
              claims)
        (dolist (item items)
          (destructuring-bind (id source-id stance) item
            (push (panel-assessment id source-id stance :claim-id claim-id) evidence)))))
    (values (coerce (nreverse claims) 'simple-vector)
            (coerce (nreverse evidence) 'simple-vector))))

(defun panel-golden-fixture (&key (header-mode :panel))
  "S4 golden fixture'ı; claim C'ye M1 (model-a supports) ve M2 (model-b
contradicts) eklenir."
  (multiple-value-bind (header claims evidence runs) (golden-fixture)
    (declare (ignore claims))
    (values (reverse/tests/s3::with-review-mode header :manual header-mode)
            (vector (reverse/tests/s3::make-claim
                     :id "C" :source-id "H" :scope "S"
                     :assumptions (vector (fresh "A")) :statement "Q"
                     :evidence-ids '("P1" "P2" "M1" "M2")))
            (concatenate 'simple-vector evidence
                         (vector (panel-assessment "M1" "model-a" :supports :detail "D3")
                                 (panel-assessment "M2" "model-b" :contradicts
                                                   :detail "D4")))
            runs)))

(defparameter +panel-section-lines+
  '("## Panel" "" "panel-state: `two-review`" ""
    "panel-participant[1]:" "```" "model-a" "```" ""
    "panel-participant[2]:" "```" "model-b" "```" ""))

(defparameter +panel-assessment-lines+
  '("### Panel assessment" "" "panel-claim-state: `disagreement`" ""
    "panel-assessment[1]-source-id:" "```" "model-a" "```" ""
    "panel-assessment[1]-stance: `supports`" ""
    "panel-assessment[1]-technical-relation: `consistent`" ""
    "panel-assessment[2]-source-id:" "```" "model-b" "```" ""
    "panel-assessment[2]-stance: `contradicts`" ""
    "panel-assessment[2]-technical-relation: `conflicts`" ""))

(defun assessment-evidence-lines (index id source-id stance detail)
  (list "" (format nil "### Evidence ~D" index) ""
        "id:" "```" id "```" "" "claim-id:" "```" "C" "```" ""
        "kind: `model-assessment`" "" "source-kind: `model`" ""
        "source-id:" "```" source-id "```" "" "review-mode: `manual`" ""
        "scope:" "```" "S" "```" "" "assumptions: `not-applicable`" ""
        "execution: `ran`" "" "verdict: `inconclusive`" ""
        "detail:" "```" detail "```" ""
        (format nil "assessment-stance: `~A`" stance)))

(defun panel-golden-lines ()
  "Literal MANUAL golden satırlarından elle türetilmiş beklenen PANEL Markdown'ı."
  (let ((lines (copy-list +golden-lines+)))
    (setf (first lines) "# reverse PANEL report")
    (setf (nth (position "review-mode: `manual`" lines :test #'string=) lines)
          "review-mode: `panel`")
    (let ((title (+ (position "title:" lines :test #'string=) 5)))
      (setf lines (append (subseq lines 0 title) +panel-section-lines+
                          (subseq lines title))))
    (let ((label (+ (position "display-label: `proved`" lines :test #'string=) 2)))
      (setf lines (append (subseq lines 0 label) +panel-assessment-lines+
                          (subseq lines label))))
    (append lines
            (assessment-evidence-lines 3 "M1" "model-a" "supports" "D3")
            (assessment-evidence-lines 4 "M2" "model-b" "contradicts" "D4"))))

(defun lines-text (lines)
  (with-output-to-string (out)
    (dolist (line lines)
      (write-string line out)
      (write-char #\Newline out))))

(deftest panel-composition-build-and-render
  ;; B10 S2 (S-0028): two-review PANEL raporu exact Markdown'dır; classification
  ;; assessment'lardan etkilenmez; aynı kayıtlar manual/single header altında
  ;; PANEL bölümü üretmez.
  (multiple-value-bind (header claims evidence runs) (panel-golden-fixture)
    (let* ((model (reverse:build-report-model header claims evidence runs))
           (text (reverse:render-report model :markdown)))
      (ok (string= text (lines-text (panel-golden-lines))))
      (ok (string= text (reverse:render-report model :markdown)))
      (ok (equal (reverse/tests/s3::classification-fields
                  (aref (reverse::report-model-classifications model) 0))
                 '("C" :proof :ran :supported :complete-with-assumptions :proved
                   (:vector "P1" "P2" "M1" "M2") (:vector))))))
  (dolist (mode '(:manual :single))
    (multiple-value-bind (header claims evidence runs)
        (panel-golden-fixture :header-mode mode)
      (let ((text (reverse:render-report
                   (reverse:build-report-model header claims evidence runs) :markdown)))
        (ok (uiop:string-prefix-p (format nil "# reverse MANUAL report~%") text))
        (ok (null (search "## Panel" text)))
        (ok (null (search "### Panel assessment" text)))
        (ok (null (search "panel-" text)))))))
