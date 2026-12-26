;;;; tests/s8-observation-summary.lisp — B15: `compare-observations` ve
;;;; `summarize-test-results` sözleşme testleri.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0022 §4.3–4.4 + S-0022-A1 (P-0034).
;;;; Public işlevler `reverse:` adlarıyla çağrılır; fixture kurma ve bağımsız
;;;; gözlem mevcut private test yardımcılarını kullanır. Test verisi ASCII'dir.

(defpackage #:reverse/tests/s8
  (:use #:cl #:rove))

(in-package #:reverse/tests/s8)

;;; ---------------------------------------------------------------------------
;;; Fixture dili

(defun obs (id claim verdict)
  (reverse/tests/s3::make-ev id :claim-id claim :verdict verdict))

(defun tst (id claim execution verdict)
  (reverse/tests/s3::make-ev id :kind :test :claim-id claim
                                :execution execution :verdict verdict))

(defun rec (run-id &rest keys)
  (apply #'reverse/tests/s3::make-run run-id keys))

(defun big-vector ()
  (make-array 4097 :initial-element 0))

(defun outcome (thunk)
  "THUNK sonucu: condition ise (tür payload), değilse (:value sonuç)."
  (handler-case (list :value (funcall thunk))
    (reverse::manual-contract-error (condition)
      (list (type-of condition)
            (reverse/tests/s3::condition-payload condition)))))

(defun comparison-fields (record)
  (list (reverse::observation-comparison-record-claim-id record)
        (reverse::observation-comparison-record-outcome record)
        (reverse::observation-comparison-record-shared-verdict record)
        (coerce (reverse::observation-comparison-record-left-evidence-ids record) 'list)
        (coerce (reverse::observation-comparison-record-right-evidence-ids record) 'list)))

(defun summary-fields (record)
  (list (reverse::test-results-summary-record-total-count record)
        (reverse::test-results-summary-record-supported-count record)
        (reverse::test-results-summary-record-contradicted-count record)
        (reverse::test-results-summary-record-inconclusive-count record)
        (reverse::test-results-summary-record-not-run-count record)
        (coerce (reverse::test-results-summary-record-claim-ids record) 'list)))

(defun shares-objects-p (result &rest inputs)
  "RESULT'tan erişilen bir string/vektör/kayıt INPUTS'tan erişilenle eq mi?"
  (let ((input-objects (reverse/tests/s3::reachable-objects inputs)))
    (some (lambda (object) (gethash object input-objects))
          (nth-value 1 (reverse/tests/s3::reachable-objects result)))))

(defun verdict-key (letter)
  (ecase letter
    (#\S :supported) (#\C :contradicted) (#\I :inconclusive) (#\U :unresolved)))

(defun side (prefix letters)
  (let ((index 0))
    (map 'simple-vector
         (lambda (letter)
           (obs (format nil "~A~D" prefix (incf index)) "C1" (verdict-key letter)))
         letters)))

(defun padded-id (prefix index)
  "PREFIX + dört haneli INDEX + 251 x: tam 256 ASCII bayt."
  (format nil "~A~4,'0D~A" prefix index (make-string 251 :initial-element #\x)))

(defun utf-8-octets (string)
  (length (sb-ext:string-to-octets string :external-format :utf-8)))

;;; ---------------------------------------------------------------------------
;;; 1–4: compare-observations

(defparameter +outcome-rows+
  '(("S" "S" :matching :supported)
    ("C" "C" :matching :contradicted)
    ("S" "C" :conflicting :not-applicable)
    ("S" "SC" :conflicting :not-applicable)
    ("SC" "" :conflicting :not-applicable)
    ("S" "" :uncertain :not-applicable)
    ("" "C" :uncertain :not-applicable)
    ("S" "I" :uncertain :not-applicable)
    ("I" "I" :uncertain :not-applicable)
    ("U" "U" :uncertain :not-applicable)
    ("SI" "S" :matching :supported)
    ("CU" "IC" :matching :contradicted)))

(deftest compare-outcome-table
  (loop for (left right outcome shared) in +outcome-rows+
        for row from 1
        do (let ((result (reverse:compare-observations (side "OL" left)
                                                       (side "OR" right))))
             (ok (and (simple-vector-p result) (= (length result) 1)
                      (equal (rest (comparison-fields (aref result 0)))
                             (list outcome shared
                                   (loop for i from 1 to (length left)
                                         collect (format nil "OL~D" i))
                                   (loop for i from 1 to (length right)
                                         collect (format nil "OR~D" i)))))
                 (format nil "row ~D" row)))))

(deftest compare-claim-order-and-fresh-ids
  (let* ((left (vector (obs "OA1" "C2" :inconclusive) (obs "OA2" "C1" :inconclusive)
                       (obs "OA3" "C2" :inconclusive)))
         (right (vector (obs "OB1" "C3" :inconclusive) (obs "OB2" "C1" :inconclusive)))
         (result (reverse:compare-observations left right)))
    (ok (equal (map 'list #'comparison-fields result)
               '(("C2" :uncertain :not-applicable ("OA1" "OA3") ())
                 ("C1" :uncertain :not-applicable ("OA2") ("OB2"))
                 ("C3" :uncertain :not-applicable () ("OB1")))))
    (ok (and (simple-vector-p result)
             (every (lambda (record)
                      (and (simple-vector-p
                            (reverse::observation-comparison-record-left-evidence-ids record))
                           (simple-vector-p
                            (reverse::observation-comparison-record-right-evidence-ids record))))
                    result)))
    (ok (not (shares-objects-p result left right)))
    (let ((empty (reverse:compare-observations (vector) (vector))))
      (ok (and (simple-vector-p empty) (= (length empty) 0))))))

(deftest compare-maximum-output-record
  ;; a: tek taraf, 4.096 kimlik, 1 baytlık iddia → 1.048.577 bayt.
  (let* ((left (coerce (loop for i from 1 to 4096
                             collect (obs (padded-id "L" i) "C" :inconclusive))
                       'simple-vector))
         (result (outcome (lambda () (reverse:compare-observations left (vector))))))
    (ok (eq (first result) :value) "a no condition")
    (when (eq (first result) :value)
      (let* ((record (aref (second result) 0))
             (fields (comparison-fields record)))
        (ok (= (length (second result)) 1) "a one record")
        (ok (equal (subseq fields 0 3) '("C" :uncertain :not-applicable)) "a outcome")
        (ok (equal (fourth fields) (loop for i from 1 to 4096 collect (padded-id "L" i)))
            "a left")
        (ok (null (fifth fields)) "a right")
        (ok (= (+ (utf-8-octets (first fields))
                  (reduce #'+ (fourth fields) :key #'utf-8-octets))
               1048577)
            "a bytes"))))
  ;; b: iki taraf, 8.192 kimlik, 256 baytlık iddia → 2.097.408 bayt.
  (let* ((claim (concatenate 'string "C" (make-string 255 :initial-element #\x)))
         (left (coerce (loop for i from 1 to 4096
                             collect (obs (padded-id "L" i) claim :supported))
                       'simple-vector))
         (right (coerce (loop for i from 1 to 4096
                              collect (obs (padded-id "R" i) claim :supported))
                        'simple-vector))
         (result (outcome (lambda () (reverse:compare-observations left right)))))
    (ok (eq (first result) :value) "b no condition")
    (when (eq (first result) :value)
      (let* ((record (aref (second result) 0))
             (fields (comparison-fields record)))
        (ok (= (length (second result)) 1) "b one record")
        (ok (equal (subseq fields 0 3) (list claim :matching :supported)) "b outcome")
        (ok (equal (fourth fields) (loop for i from 1 to 4096 collect (padded-id "L" i)))
            "b left")
        (ok (equal (fifth fields) (loop for i from 1 to 4096 collect (padded-id "R" i)))
            "b right")
        (ok (= (+ (utf-8-octets (first fields))
                  (reduce #'+ (fourth fields) :key #'utf-8-octets)
                  (reduce #'+ (fifth fields) :key #'utf-8-octets))
               2097408)
            "b bytes")))))

(defun missing-detail-observation (id)
  (reverse/tests/s3::make-ev id :claim-id "C1" :verdict :supported
                                :detail reverse::+missing+))

(deftest compare-gate-precedence
  (flet ((check (label left right expected)
           (ok (equal (outcome (lambda () (reverse:compare-observations left right)))
                      expected)
               label)))
    (check "a" '() (vector) '(reverse::invalid-record-type ()))
    (check "b" (vector) '() '(reverse::invalid-record-type ()))
    (check "c" (big-vector) '() '(reverse::invalid-record-type ()))
    (check "d" (big-vector) (vector)
           '(reverse::size-limit-exceeded (:collection :left)))
    (check "e" (vector) (big-vector)
           '(reverse::size-limit-exceeded (:collection :right)))
    (check "f" (vector 42) (vector) '(reverse::invalid-record-type ()))
    (check "g" (vector (obs "OL1" "C1" :supported)) (vector (obs "OL1" "C2" :supported))
           '(reverse::global-id-collision (:id "OL1")))
    (check "h" (vector (tst "T1" "C1" :ran :supported))
           (vector (missing-detail-observation "OR1"))
           '(reverse::invalid-evidence-record
             (:evidence-id "OR1"
              :diagnostics (:vector (:detail :missing-detail :not-applicable)))))
    (check "i" (vector (reverse/tests/s3::make-ev reverse::+missing+ :claim-id "C1"))
           (vector)
           '(reverse::invalid-evidence-record
             (:evidence-id :invalid-identity
              :diagnostics (:vector (:id :missing-record-id :not-applicable)))))
    (check "j" (vector (obs "OL1" "C1" :supported)) (vector (tst "T1" "C1" :ran :supported))
           '(reverse::unexpected-evidence-kind
             (:evidence-id "T1" :expected-kind :observation :actual-kind :test)))))

;;; ---------------------------------------------------------------------------
;;; 5–7: summarize-test-results

(deftest summarize-counts-and-claims
  (let* ((evidence (vector (tst "T1" "C1" :ran :supported)
                           (tst "T2" "C2" :ran :contradicted)
                           (tst "T3" "C1" :ran :inconclusive)
                           (tst "T4" "C3" :not-run :unresolved)
                           (tst "T5" "C3" :not-run :inconclusive)
                           (tst "T6" "C2" :ran :inconclusive)))
         (runs (vector (rec "R-T1")
                       (rec "R-T2" :exit-code 1 :failure-code :tests-failed)
                       (rec "R-T3")
                       (rec "R-T6" :exit-code 2 :failure-code :tests-failed)))
         (result (reverse:summarize-test-results evidence runs)))
    (ok (typep result 'reverse::test-results-summary-record))
    (ok (equal (summary-fields result) '(6 1 1 2 2 ("C1" "C2" "C3"))))
    (ok (simple-vector-p (reverse::test-results-summary-record-claim-ids result)))
    (ok (not (shares-objects-p result evidence runs)))))

(deftest summarize-empty-and-unreferenced-runs
  (ok (equal (summary-fields (reverse:summarize-test-results (vector) (vector)))
             '(0 0 0 0 0 ())))
  (ok (equal (summary-fields (reverse:summarize-test-results
                              (vector) (vector (rec "R9" :seed reverse::+missing+))))
             '(0 0 0 0 0 ())))
  (ok (equal (summary-fields (reverse:summarize-test-results
                              (vector (tst "T1" "C1" :ran :supported))
                              (vector (rec "R-T1") (rec "R8" :seed reverse::+missing+))))
             '(1 1 0 0 0 ("C1")))))

(deftest summarize-gate-precedence
  (flet ((check (label evidence runs expected)
           (ok (equal (outcome (lambda () (reverse:summarize-test-results evidence runs)))
                      expected)
               label)))
    (check "a" '() (vector) '(reverse::invalid-record-type ()))
    (check "b" (vector) '() '(reverse::invalid-record-type ()))
    (check "c" (big-vector) (vector) '(reverse::size-limit-exceeded (:collection :evidence)))
    (check "d" (vector) (big-vector) '(reverse::size-limit-exceeded (:collection :runs)))
    (check "e" (vector 42) (vector) '(reverse::invalid-record-type ()))
    (check "f" (vector) (vector 42) '(reverse::invalid-record-type ()))
    (check "g" (vector (tst "T1" "C1" :ran :supported)) (vector (rec "T1"))
           '(reverse::global-id-collision (:id "T1")))
    (check "h" (vector (tst "T1" "C1" :ran :supported)
                       (reverse/tests/s3::make-ev "T2" :kind :test :claim-id "C1"
                                                       :detail reverse::+missing+))
           (vector (rec "R-T1"))
           '(reverse::invalid-evidence-record
             (:evidence-id "T2"
              :diagnostics (:vector (:detail :missing-detail :not-applicable)))))
    (check "i" (vector (tst "T1" "C1" :ran :supported) (obs "O1" "C1" :supported))
           (vector (rec "R-T1" :exit-code 1 :failure-code :tests-failed))
           '(reverse::unexpected-evidence-kind
             (:evidence-id "O1" :expected-kind :test :actual-kind :observation)))
    (check "j" (vector (tst "T1" "C1" :ran :supported)) (vector)
           '(reverse::incomplete-verification-run
             (:evidence-id "T1" :run-id "R-T1" :diagnostics (:vector))))
    (check "k" (vector (tst "T1" "C1" :ran :supported))
           (vector (rec "R-T1" :exact-commit "XYZ"))
           '(reverse::malformed-verification-run-stamp
             (:evidence-id "T1" :run-id "R-T1"
              :diagnostics (:vector (:exact-commit :malformed-exact-commit
                                     :not-applicable)))))
    (check "l" (vector (tst "T1" "C1" :ran :supported))
           (vector (rec "R-T1" :seed reverse::+missing+))
           '(reverse::invalid-verification-run-record
             (:evidence-id "T1" :run-id "R-T1"
              :diagnostics (:vector (:seed :missing-seed :not-applicable)))))
    (check "m" (vector (tst "T1" "C1" :ran :supported))
           (vector (rec "R-T1" :exit-code 1 :failure-code :tests-failed))
           '(reverse::test-run-verdict-mismatch
             (:evidence-id "T1" :run-id "R-T1" :verdict :supported :exit-code 1
              :failure-code :tests-failed)))
    (check "n" (vector (tst "T1" "C1" :ran :supported) (tst "T2" "C1" :ran :supported))
           (vector (rec "R-T1" :exit-code 1 :failure-code :tests-failed))
           '(reverse::incomplete-verification-run
             (:evidence-id "T2" :run-id "R-T2" :diagnostics (:vector))))))

;;; ---------------------------------------------------------------------------
;;; 8–9: değişmezlik ve sözleşme yüzeyi

(deftest new-functions-do-not-mutate-inputs
  (let* ((left (vector (obs "OA1" "C1" :supported) (obs "OA2" "C2" :contradicted)))
         (right (vector (obs "OB1" "C1" :supported) (obs "OB2" "C3" :inconclusive)))
         (before (reverse/tests/s3::deep-snapshot (list left right)))
         (first-result (reverse:compare-observations left right)))
    (ok (equal (reverse/tests/s3::deep-snapshot (list left right)) before) "compare inputs")
    (let ((second-result (reverse:compare-observations left right)))
      (ok (equal (map 'list #'comparison-fields first-result)
                 (map 'list #'comparison-fields second-result))
          "compare repeat")
      (ok (not (or (eq first-result left) (eq first-result right)
                   (eq first-result second-result)))
          "compare top-level")))
  (let* ((evidence (vector (tst "T1" "C1" :ran :supported) (tst "T2" "C2" :not-run :unresolved)))
         (runs (vector (rec "R-T1")))
         (before (reverse/tests/s3::deep-snapshot (list evidence runs)))
         (first-result (reverse:summarize-test-results evidence runs)))
    (ok (equal (reverse/tests/s3::deep-snapshot (list evidence runs)) before)
        "summarize inputs")
    (let ((second-result (reverse:summarize-test-results evidence runs)))
      (ok (equal (summary-fields first-result) (summary-fields second-result))
          "summarize repeat")
      (ok (not (or (eq first-result evidence) (eq first-result runs)
                   (eq first-result second-result)))
          "summarize top-level"))))

(deftest new-records-and-condition-match-contract
  (ok (equal (reverse/tests/s2::first-table-fields "### 3.7 `observation-comparison-record`")
             (reverse/tests/s2::structure-slot-names 'reverse::observation-comparison-record)))
  (ok (equal (reverse/tests/s2::first-table-fields "### 3.8 `test-results-summary-record`")
             (reverse/tests/s2::structure-slot-names 'reverse::test-results-summary-record)))
  (ok (every (lambda (name) (eq (nth-value 1 (find-symbol name '#:reverse)) :internal))
             '("UNEXPECTED-EVIDENCE-KIND" "OBSERVATION-COMPARISON-RECORD"
               "TEST-RESULTS-SUMMARY-RECORD" "MAKE-OBSERVATION-COMPARISON-RECORD"
               "MAKE-TEST-RESULTS-SUMMARY-RECORD")))
  (let* ((class (find-class 'reverse::unexpected-evidence-kind))
         (slots (sb-mop:class-direct-slots class)))
    (ok (subtypep 'reverse::unexpected-evidence-kind 'reverse::manual-contract-error))
    (ok (equal (mapcar #'sb-mop:slot-definition-name slots)
               '(reverse::evidence-id reverse::expected-kind reverse::actual-kind)))
    (ok (every (lambda (slot)
                 (and (= (length (sb-mop:slot-definition-readers slot)) 1)
                      (null (sb-mop:slot-definition-writers slot))))
               slots))))

;;; ---------------------------------------------------------------------------
;;; 10–11: sözcük dağarcığı regresyon dişi (S-0022-A1 §4.4)

(defparameter +summary-cl-vocabulary+
  '(">" "AND" "APPEND" "AREF" "CONCATENATE" "COND" "COPY-SEQ" "COUNT"
    "DEFINE-CONDITION" "DEFSTRUCT" "DEFUN" "DESTRUCTURING-BIND" "DO" "DOLIST"
    "EQ" "EQUAL" "ERROR" "EVERY" "FLET" "FUNCTION" "GETHASH" "IF" "IN-PACKAGE"
    "LAMBDA" "LENGTH" "LET" "LET*" "LIST" "LOOP" "MAKE-HASH-TABLE" "MAP"
    "MAPCAR" "MEMBER" "MULTIPLE-VALUE-BIND" "NIL" "NTH-VALUE" "OR" "PLUSP"
    "PUSH" "QUOTE" "REVERSE" "SETF" "SIMPLE-VECTOR" "T" "TYPEP" "UNLESS"
    "VALUES" "VECTOR" "WHEN"))

(defparameter +summary-reverse-vocabulary+
  '("+COLLECTION-LIMIT+" "+MISSING+" "ACROSS" "ACTUAL-KIND"
    "CHECK-COLLECTION-SIZES" "CHECK-ELEMENT-TYPES" "CHECK-EVIDENCE-RECORDS"
    "CHECK-OBSERVATION-ARGUMENTS" "CHECK-RUN-VERDICTS" "CHECK-UNIQUE-IDS"
    "CLAIM-ID" "CLAIM-IDS" "COMPARE-OBSERVATIONS" "COMPARISON-RECORD"
    "CONTRADICTED-COUNT" "COUNTERS" "DIAGNOSTICS" "DISTINCT-CLAIM-IDS"
    "EVIDENCE" "EVIDENCE-ID" "EVIDENCE-RECORD-CLAIM-ID"
    "EVIDENCE-RECORD-EXECUTION" "EVIDENCE-RECORD-ID" "EVIDENCE-RECORD-KIND"
    "EVIDENCE-RECORD-P" "EVIDENCE-RECORD-VERDICT" "EXPECTED-KIND" "FOR"
    "FRESH-EVIDENCE-IDS" "FRESH-VECTOR" "GATE-REFERENCED-RUNS"
    "GLOBAL-ID-COLLISION" "GROUP" "GROUP-OBSERVATIONS" "GROUPS" "ID" "ID-P"
    "IDENTITY-OR-MARKER" "IDS" "INCONCLUSIVE-COUNT" "INVALID-EVIDENCE-RECORD"
    "INVALID-RECORD-TYPE" "LEFT" "LEFT-EVIDENCE-IDS" "LEFT-RECORDS"
    "LEFT-VERDICTS" "MAKE-OBSERVATION-COMPARISON-RECORD"
    "MAKE-TEST-RESULTS-SUMMARY-RECORD" "MANUAL-CONTRACT-ERROR" "NOT-RUN-COUNT"
    "OBSERVATION-COMPARISON-RECORD" "OBSERVATION-OUTCOME" "ON-BOTH-SIDES-P"
    "ON-EITHER-SIDE-P" "ORDER" "OUTCOME" "RECORD" "RECORDS" "RIGHT"
    "RIGHT-EVIDENCE-IDS" "RIGHT-RECORDS" "RIGHT-VERDICTS" "RUNS" "SEEN"
    "SHARED-VERDICT" "SIDE" "SIZE-LIMIT-EXCEEDED" "SUMMARIZE-TEST-RESULTS"
    "SUPPORTED-COUNT" "TEST-RESULT-COUNTER" "TEST-RESULTS-SUMMARY-RECORD"
    "TOTAL-COUNT" "UNEXPECTED-EVIDENCE-KIND"
    "UNEXPECTED-EVIDENCE-KIND-ACTUAL-KIND"
    "UNEXPECTED-EVIDENCE-KIND-EVIDENCE-ID"
    "UNEXPECTED-EVIDENCE-KIND-EXPECTED-KIND" "VALIDATE-EVIDENCE-RECORD"
    "VERDICT" "VERIFICATION-RUN-RECORD-RUN-ID" "VISIT"))

(defun summary-source-vocabulary-problems (text)
  "TEXT formlarını değerlendirmeden okur; cons'larda önce car sonra cdr,
string olmayan array'lerde satır-sırası elemanlarla gezer ve her sembolü ilk
görülüşünde bir kez sınıflar."
  (let ((seen (make-hash-table :test 'eq))
        (problems '()))
    (labels ((visit (symbol)
               (unless (gethash symbol seen)
                 (setf (gethash symbol seen) t)
                 (let ((home (symbol-package symbol))
                       (name (symbol-name symbol)))
                   (cond ((null home))
                         ((eq home (find-package '#:keyword)))
                         ((eq home (find-package '#:common-lisp))
                          (unless (member name +summary-cl-vocabulary+ :test #'string=)
                            (push (list :cl-symbol-not-allowed name) problems)))
                         ((eq home (find-package '#:reverse))
                          (unless (member name +summary-reverse-vocabulary+ :test #'string=)
                            (push (list :reverse-symbol-not-allowed name) problems)))
                         (t (push (list :foreign-symbol name) problems))))))
             (walk (form)
               (cond ((symbolp form) (visit form))
                     ((consp form) (walk (car form)) (walk (cdr form)))
                     ((and (arrayp form) (not (stringp form)))
                      (dotimes (index (array-total-size form))
                        (walk (row-major-aref form index)))))))
      (dolist (form (reverse/tests/s2::read-source-forms text))
        (walk form)))
    (nreverse problems)))

(deftest summary-source-vocabulary
  (ok (null (summary-source-vocabulary-problems
             (uiop:read-file-string
              (reverse/tests/s2::repo-file "src/observation-summary.lisp")
              :external-format :utf-8)))))

(deftest summary-source-vocabulary-synthetic
  (ok (equal (summary-source-vocabulary-problems
              "(in-package #:reverse) (list (random 1) (sb-ext:posix-getenv \"HOME\") (set 'summary-purity-probe 1) (funcall (find-symbol \"RANDOM\" \"COMMON-LISP\") 1) :ok)")
             '((:cl-symbol-not-allowed "RANDOM") (:foreign-symbol "POSIX-GETENV")
               (:cl-symbol-not-allowed "SET")
               (:reverse-symbol-not-allowed "SUMMARY-PURITY-PROBE")
               (:cl-symbol-not-allowed "FUNCALL") (:cl-symbol-not-allowed "FIND-SYMBOL"))))
  (ok (null (summary-source-vocabulary-problems "(in-package #:reverse) (list 1 :ok)"))))
