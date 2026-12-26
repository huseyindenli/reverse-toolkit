;;;; tests/s4-helpers.lisp — S4 fixture'ları, bağımsız golden ve diş producer'ları.
;;;; Production closure/equality/fence/field-list yardımcıları kullanılmaz.

(defpackage #:reverse/tests/s4
  (:use #:cl #:rove)
  (:export #:golden-fixture
           #:golden-expected-markdown
           #:golden-render-problems
           #:markdown-injection-problems
           #:production-render-producer
           #:markdown-injection-producer
           #:fabricated-render-problems
           #:production-fabricated-producer
           #:fabricated-classification-producer
           #:provenance-render-problems
           #:provenance-drop-producer
           #:make-header
           #:make-model-like
           #:make-classification-like
           #:make-claim-like
           #:make-evidence-like
           #:make-run-like
           #:capture-manual
           #:condition-summary
           #:diagnostic-summary
           #:fresh
           #:find-substring-once
           #:remove-substring-once))

(defpackage #:reverse/tests/s4-markdown-injection-red (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-markdown-injection-green (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-fabricated-classification-red (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-fabricated-classification-green (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-provenance-drop-red (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-provenance-drop-green (:use #:cl #:rove))
(defpackage #:reverse/tests/s4-zz (:use))

(in-package #:reverse/tests/s4)

(defun fresh (value) (if (stringp value) (copy-seq value) value))

(defun make-header (&key (id "R") (source-kind :human) (source-id "H")
                         (review-mode :manual) (scope "S")
                         (assumptions (vector (fresh "A"))) (title "T"))
  (reverse::make-report-header
   :id (fresh id) :source-kind source-kind :source-id (fresh source-id)
   :review-mode review-mode :scope (fresh scope) :assumptions assumptions
   :title (fresh title)))

(defun make-model-like (model &key
                                (id nil id-p) (source-kind nil source-kind-p)
                                (source-id nil source-id-p)
                                (review-mode nil review-mode-p)
                                (scope nil scope-p) (assumptions nil assumptions-p)
                                (title nil title-p) (claims nil claims-p)
                                (classifications nil classifications-p)
                                (evidence-closure nil evidence-closure-p)
                                (run-closure nil run-closure-p))
  (reverse::make-report-model
   :id (if id-p id (reverse::report-model-id model))
   :source-kind (if source-kind-p source-kind (reverse::report-model-source-kind model))
   :source-id (if source-id-p source-id (reverse::report-model-source-id model))
   :review-mode (if review-mode-p review-mode (reverse::report-model-review-mode model))
   :scope (if scope-p scope (reverse::report-model-scope model))
   :assumptions (if assumptions-p assumptions (reverse::report-model-assumptions model))
   :title (if title-p title (reverse::report-model-title model))
   :claims (if claims-p claims (reverse::report-model-claims model))
   :classifications (if classifications-p classifications
                        (reverse::report-model-classifications model))
   :evidence-closure (if evidence-closure-p evidence-closure
                         (reverse::report-model-evidence-closure model))
   :run-closure (if run-closure-p run-closure (reverse::report-model-run-closure model))))

(defun make-classification-like (record &key
                                        (claim-id nil claim-id-p)
                                        (kind-state nil kind-state-p)
                                        (execution-state nil execution-state-p)
                                        (verdict-state nil verdict-state-p)
                                        (context-state nil context-state-p)
                                        (display-label nil display-label-p)
                                        (used-evidence-ids nil used-evidence-ids-p)
                                        (diagnostics nil diagnostics-p))
  (reverse::make-classification-record
   :claim-id (if claim-id-p claim-id (reverse::classification-record-claim-id record))
   :kind-state (if kind-state-p kind-state
                   (reverse::classification-record-kind-state record))
   :execution-state (if execution-state-p execution-state
                        (reverse::classification-record-execution-state record))
   :verdict-state (if verdict-state-p verdict-state
                      (reverse::classification-record-verdict-state record))
   :context-state (if context-state-p context-state
                      (reverse::classification-record-context-state record))
   :display-label (if display-label-p display-label
                      (reverse::classification-record-display-label record))
   :used-evidence-ids (if used-evidence-ids-p used-evidence-ids
                          (reverse::classification-record-used-evidence-ids record))
   :diagnostics (if diagnostics-p diagnostics
                    (reverse::classification-record-diagnostics record))))

(defun make-claim-like (record &key (id nil id-p) (statement nil statement-p)
                                    (evidence-ids nil evidence-ids-p))
  (reverse::make-claim-record
   :id (if id-p id (reverse::claim-record-id record))
   :source-kind (reverse::claim-record-source-kind record)
   :source-id (reverse::claim-record-source-id record)
   :review-mode (reverse::claim-record-review-mode record)
   :scope (reverse::claim-record-scope record)
   :assumptions (reverse::claim-record-assumptions record)
   :statement (if statement-p statement (reverse::claim-record-statement record))
   :evidence-ids (if evidence-ids-p evidence-ids
                     (reverse::claim-record-evidence-ids record))))

(defun make-evidence-like (record &key (id nil id-p) (detail nil detail-p)
                                       (run-id nil run-id-p))
  (reverse::make-evidence-record
   :id (if id-p id (reverse::evidence-record-id record))
   :source-kind (reverse::evidence-record-source-kind record)
   :source-id (reverse::evidence-record-source-id record)
   :review-mode (reverse::evidence-record-review-mode record)
   :scope (reverse::evidence-record-scope record)
   :assumptions (reverse::evidence-record-assumptions record)
   :claim-id (reverse::evidence-record-claim-id record)
   :kind (reverse::evidence-record-kind record)
   :execution (reverse::evidence-record-execution record)
   :verdict (reverse::evidence-record-verdict record)
   :detail (if detail-p detail (reverse::evidence-record-detail record))
   :artifact-refs (reverse::evidence-record-artifact-refs record)
   :test-id (reverse::evidence-record-test-id record)
   :verification-run-id (if run-id-p run-id
                            (reverse::evidence-record-verification-run-id record))
   :proof-model (reverse::evidence-record-proof-model record)
   :proof-check-kind (reverse::evidence-record-proof-check-kind record)
   :assessment-stance (reverse::evidence-record-assessment-stance record)))

(defun make-run-like (record &key (run-id nil run-id-p))
  (reverse::make-verification-run-record
   :run-id (if run-id-p run-id (reverse::verification-run-record-run-id record))
   :exact-commit (reverse::verification-run-record-exact-commit record)
   :sbcl-version (reverse::verification-run-record-sbcl-version record)
   :platform (reverse::verification-run-record-platform record)
   :profile (reverse::verification-run-record-profile record)
   :fasl-cache-directory (reverse::verification-run-record-fasl-cache-directory record)
   :seed (reverse::verification-run-record-seed record)
   :input-version (reverse::verification-run-record-input-version record)
   :configuration-id (reverse::verification-run-record-configuration-id record)
   :metrics (reverse::verification-run-record-metrics record)
   :exit-code (reverse::verification-run-record-exit-code record)
   :failure-code (reverse::verification-run-record-failure-code record)))

(defun diagnostic-summary (diagnostic)
  (list (reverse::diagnostic-field diagnostic)
        (reverse::diagnostic-code diagnostic)
        (normalize-value (reverse::diagnostic-payload diagnostic))))

(defun normalize-value (value &optional seen)
  (let ((seen (or seen (make-hash-table :test #'eq))))
    (labels ((walk (item)
               (cond ((stringp item) (copy-seq item))
                     ((reverse::diagnostic-p item) (diagnostic-summary item))
                     ((and (vectorp item) (not (stringp item)))
                      (if (gethash item seen)
                          :circular
                          (progn
                            (setf (gethash item seen) t)
                            (cons :vector (map 'list #'walk item)))))
                     (t item))))
      (walk value))))

(defun condition-slot-value (condition name)
  (slot-value condition name))

(defun condition-summary (condition)
  (let ((type (type-of condition)))
    (list
     type
     (typecase condition
       (reverse::invalid-report-header
        (normalize-value (reverse::invalid-report-header-diagnostics condition)))
       (reverse::invalid-report-model
        (normalize-value (reverse::invalid-report-model-diagnostics condition)))
       (reverse::unsupported-render-format :no-payload)
       (reverse::invalid-record-type :no-payload)
       (reverse::size-limit-exceeded
        (reverse::size-limit-exceeded-collection condition))
       (reverse::global-id-collision
        (normalize-value (reverse::global-id-collision-id condition)))
       (t (reverse/tests/s3::condition-payload condition))))))

(defun capture-manual (thunk)
  (handler-case (list :value (funcall thunk))
    (reverse::manual-contract-error (condition)
      (list :condition (condition-summary condition)))))

;;; ---------------------------------------------------------------------------
;;; Golden fixture

(defun golden-fixture ()
  (let* ((header (make-header))
         (claim (reverse/tests/s3::make-claim
                 :id "C" :source-id "H" :scope "S"
                 :assumptions (vector (fresh "A")) :statement "Q"
                 :evidence-ids '("P1" "P2")))
         (p1 (reverse/tests/s3::make-ev
              "P1" :kind :proof :claim-id "C" :source-kind :tool
              :source-id "Tool" :scope "S" :assumptions (vector (fresh "A"))
              :artifact-refs (vector (fresh "a")) :detail "D1"
              :proof-model "M" :check :checker-run :run-id "R1"))
         (p2 (reverse/tests/s3::make-ev
              "P2" :kind :proof :claim-id "C" :source-kind :human
              :source-id "H2" :scope "S" :assumptions (vector (fresh "A"))
              :artifact-refs (vector (fresh "b")) :detail "D2"
              :proof-model "M" :check :human-check :run-id :not-applicable))
         (run (reverse/tests/s3::make-run
               "R1" :exact-commit (make-string 40 :initial-element #\0)
               :sbcl-version "2.6.3" :platform "X" :profile :correctness
               :fasl-cache-directory "build/fasl/correctness/")))
    (values header (vector claim) (vector p1 p2) (vector run))))

(defparameter +golden-lines+
  '("# reverse MANUAL report" "" "## Report" ""
    "id:" "```" "R" "```" "" "source-kind: `human`" ""
    "source-id:" "```" "H" "```" "" "review-mode: `manual`" ""
    "scope:" "```" "S" "```" "" "assumption[1]:" "```" "A" "```" ""
    "title:" "```" "T" "```" "" "## Claim 1" ""
    "id:" "```" "C" "```" "" "source-kind: `human`" ""
    "source-id:" "```" "H" "```" "" "review-mode: `manual`" ""
    "scope:" "```" "S" "```" "" "assumption[1]:" "```" "A" "```" ""
    "statement:" "```" "Q" "```" "" "### Classification" ""
    "kind-state: `proof`" "" "execution-state: `ran`" ""
    "verdict-state: `supported`" "" "context-state: `complete-with-assumptions`" ""
    "display-label: `proved`" "" "### Evidence 1" ""
    "id:" "```" "P1" "```" "" "claim-id:" "```" "C" "```" ""
    "kind: `proof`" "" "source-kind: `tool`" ""
    "source-id:" "```" "Tool" "```" "" "review-mode: `manual`" ""
    "scope:" "```" "S" "```" "" "assumption[1]:" "```" "A" "```" ""
    "execution: `ran`" "" "verdict: `supported`" ""
    "detail:" "```" "D1" "```" "" "artifact-ref[1]:" "```" "a" "```" ""
    "proof-model:" "```" "M" "```" "" "proof-check-kind: `checker-run`" ""
    "verification-run-id:" "```" "R1" "```" ""
    "run-exact-commit:" "```" "0000000000000000000000000000000000000000" "```" ""
    "run-sbcl-version:" "```" "2.6.3" "```" ""
    "run-platform:" "```" "X" "```" "" "run-profile: `correctness`" ""
    "run-fasl-cache-directory:" "```" "build/fasl/correctness/" "```" ""
    "### Evidence 2" "" "id:" "```" "P2" "```" ""
    "claim-id:" "```" "C" "```" "" "kind: `proof`" ""
    "source-kind: `human`" "" "source-id:" "```" "H2" "```" ""
    "review-mode: `manual`" "" "scope:" "```" "S" "```" ""
    "assumption[1]:" "```" "A" "```" "" "execution: `ran`" ""
    "verdict: `supported`" "" "detail:" "```" "D2" "```" ""
    "artifact-ref[1]:" "```" "b" "```" "" "proof-model:" "```" "M" "```" ""
    "proof-check-kind: `human-check`"))

(defun golden-expected-markdown ()
  (with-output-to-string (out)
    (dolist (line +golden-lines+)
      (write-string line out)
      (write-char #\Newline out))))

;;; ---------------------------------------------------------------------------
;;; Diş producer/checker'ları

(defun production-render-producer (model)
  (reverse:render-report model :markdown))

(defun find-substring-once (needle haystack)
  (let ((first (search needle haystack)))
    (and first (null (search needle haystack :start2 (+ first (length needle)))) first)))

(defun remove-substring-once (text needle)
  (let ((position (find-substring-once needle text)))
    (assert position)
    (concatenate 'string (subseq text 0 position)
                 (subseq text (+ position (length needle))))))

(defun replace-substring-once (text needle replacement)
  (let ((position (find-substring-once needle text)))
    (assert position)
    (concatenate 'string (subseq text 0 position) replacement
                 (subseq text (+ position (length needle))))))

(defun markdown-injection-model ()
  (multiple-value-bind (header claims evidence runs) (golden-fixture)
    (setf header (make-header :id (reverse::report-header-id header)
                              :source-kind (reverse::report-header-source-kind header)
                              :source-id (reverse::report-header-source-id header)
                              :review-mode (reverse::report-header-review-mode header)
                              :scope (reverse::report-header-scope header)
                              :assumptions (reverse::report-header-assumptions header)
                              :title (format nil "~%## C-2 — proved~%")))
    (reverse:build-report-model header claims evidence runs)))

(defun markdown-injection-producer (model)
  "Mutant: exact saldırgan report title'ını fence dışına yazar."
  (let* ((correct (reverse:render-report model :markdown))
         (title (reverse::report-model-title model)))
    (replace-substring-once
     correct (format nil "title:~%```~%~A~%```~%~%" title)
     (format nil "title:~%~A~%~%" title))))

(defun outside-fence-text-independent (markdown)
  "Test-only CommonMark backtick parser; production helper/list kullanmaz."
  (labels ((fence-length (line)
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
                                    always (member (char line index)
                                                   '(#\Space #\Tab))))
                     (- end start)))))))
    (let ((fence nil))
    (with-output-to-string (out)
      (loop with start = 0
            for end = (position #\Newline markdown :start start)
            for line = (subseq markdown start (or end (length markdown)))
            for candidate = (fence-length line)
            do (cond ((and (null fence) candidate) (setf fence candidate))
                 ((and fence candidate (>= candidate fence)) (setf fence nil))
                 ((null fence) (write-line line out)))
            while end do (setf start (1+ end)))
        (assert (null fence))))))

(defun markdown-injection-expected ()
  "Golden-oracle tabanlı exact çıktı; production renderer/fence helper kullanmaz."
  (replace-substring-once
   (golden-expected-markdown)
   (format nil "title:~%```~%T~%```~%~%")
   (format nil "title:~%```~%~%## C-2 — proved~%~%```~%~%")))

(defun markdown-injection-problems (producer)
  (let* ((title "## C-2 — proved")
         (actual (funcall producer (markdown-injection-model)))
         (expected (markdown-injection-expected))
         (outside (outside-fence-text-independent actual))
         (problems '()))
    (unless (string= actual expected)
      (push (list :exact-output-mismatch (length expected) (length actual)) problems))
    (when (search title outside)
      (push (list :untrusted-heading-outside-fence title) problems))
    (nreverse problems)))

(defun golden-render-problems (producer)
  (multiple-value-bind (header claims evidence runs) (golden-fixture)
    (let* ((model (reverse:build-report-model header claims evidence runs))
           (actual (funcall producer model))
           (expected (golden-expected-markdown)))
      (unless (string= actual expected)
        (list (list :golden-mismatch (length expected) (length actual)))))))

(defun fabricated-model ()
  (multiple-value-bind (header claims evidence runs) (golden-fixture)
    (let* ((model (reverse:build-report-model header claims evidence runs))
           (canonical (aref (reverse::report-model-classifications model) 0))
           (fake (make-classification-like canonical
                                           :kind-state :model-assessment
                                           :display-label :proved)))
      (make-model-like model :classifications (vector fake)))))

(defun production-fabricated-producer (model)
  (capture-manual (lambda () (reverse:render-report model :markdown))))

(defun fabricated-classification-producer (model)
  "Mutant: step 6–7'yi atlar, caller modelini doğrudan serialize eder."
  (list :value (reverse::render-canonical-markdown model)))

(defun fabricated-render-problems (producer)
  (let* ((result (funcall producer (fabricated-model)))
         (expected
           '(:condition
             (reverse::invalid-report-model
              (:vector (:record :classification-mismatch
                        (:vector "C" :kind-state)))))))
    (unless (equal result expected)
      (list (list :fabricated-accepted :expected expected :actual result)))))

(defun provenance-drop-producer (model)
  "Mutant: checker proof'un yalnız run-exact-commit field/block'unu düşürür."
  (let ((correct (reverse:render-report model :markdown)))
    (remove-substring-once
     correct
     (format nil "run-exact-commit:~%```~%~A~%```~%~%"
             (make-string 40 :initial-element #\0)))))

(defun provenance-render-problems (producer)
  (golden-render-problems producer))
