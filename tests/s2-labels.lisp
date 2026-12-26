;;;; tests/s2-labels.lisp — bağımsız 160-tuple oracle ve etiket dişi.

(in-package #:reverse/tests/s2)

(deftest contract-markdown-matches-versioned-tsv
  (ok (null (contract-tsv-mismatches))))

(deftest tsv-is-exact-cartesian-domain
  (let* ((rows (read-tsv-oracle))
         (keys (mapcar #'tuple-key rows))
         (labels (remove-if-not (lambda (row) (eq (first (fifth row)) :label)) rows))
         (conditions (- (length rows) (length labels))))
    (ok (= (length rows) 160))
    (ok (= (length (remove-duplicates keys :test #'equal)) 160))
    (ok (= (length labels) 45))
    (ok (= conditions 115))
    (dolist (expected '((:claim-only . 2) (:observation . 12) (:test . 12)
                        (:proof . 11) (:model-assessment . 8)))
      (ok (= (count (car expected) labels :key #'first) (cdr expected))))))

(deftest production-matches-tsv-for-all-tuples
  (ok (null (label-producer-mismatches #'production-label-producer))))

(deftest condition-dimension-and-fresh-reasons
  (dolist (row (read-tsv-oracle))
    (when (eq (first (fifth row)) :condition)
      (let ((first nil) (second nil))
        (handler-case (apply #'reverse:derive-display-label (subseq row 0 4))
          (reverse::invalid-display-label-tuple (condition)
            (setf first condition)))
        (handler-case (apply #'reverse:derive-display-label (subseq row 0 4))
          (reverse::invalid-display-label-tuple (condition)
            (setf second condition)))
        (ok first)
        (ok (eq (reverse::invalid-display-label-tuple-dimension first)
                :not-applicable))
        (ok (equal (coerce (reverse::invalid-display-label-tuple-reasons first) 'list)
                   (second (fifth row))))
        (ok (not (eq (reverse::invalid-display-label-tuple-reasons first)
                     (reverse::invalid-display-label-tuple-reasons second))))))))

(deftest enum-errors-use-first-dimension
  (dolist (case '((bad :ran :supported :complete-with-assumptions :kind-state)
                  (:test bad :supported :complete-with-assumptions :execution-state)
                  (:test :ran bad :complete-with-assumptions :verdict-state)
                  (:test :ran :supported bad :context-state)
                  (nil :ran :supported :complete-with-assumptions :kind-state)
                  ("test" :ran :supported :complete-with-assumptions :kind-state)
                  (42 :bad :bad :bad :kind-state)))
    (destructuring-bind (kind execution verdict context dimension) case
      (let ((seen nil))
        (handler-case (reverse:derive-display-label kind execution verdict context)
          (reverse::invalid-display-label-tuple (condition)
            (setf seen condition)))
        (ok seen)
        (ok (eq (reverse::invalid-display-label-tuple-dimension seen) dimension))
        (ok (equalp (reverse::invalid-display-label-tuple-reasons seen)
                    #(:enum-value-invalid)))))))

(deftest export-surface-is-exact
  (let ((exports (sort (loop for symbol being the external-symbols of
                             (find-package "REVERSE")
                             collect (symbol-name symbol))
                       #'string<)))
    (ok (equal exports '("BUILD-REPORT-MODEL" "CLASSIFY-CLAIM"
                         "COMPARE-OBSERVATIONS" "DERIVE-DISPLAY-LABEL"
                         "RENDER-REPORT" "SUMMARIZE-TEST-RESULTS"
                         "VALIDATE-EVIDENCE-RECORD")))))

(in-package #:reverse/tests/s2-label-fallback-red)
(deftest label-fallback-red-001
  (ok (null (reverse/tests/s2:label-producer-mismatches
             #'reverse/tests/s2:fallback-label-producer))))

(in-package #:reverse/tests/s2-label-fallback-green)
(deftest label-fallback-green-001
  (ok (null (reverse/tests/s2:label-producer-mismatches
             #'reverse/tests/s2:production-label-producer))))
