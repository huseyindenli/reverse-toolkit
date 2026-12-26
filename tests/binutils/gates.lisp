;;;; tests/binutils/gates.lisp - T16 static boundary, T17 sealed facts, T18
;;;; reachability and the H1-H6 RED/GREEN checker teeth (S-0034 6 and 9).

(in-package "REVERSE/BINUTILS-TESTS")

;;; ------------------------------------------------------------------
;;; Sealed facts (S-0034 header and 1.4)

(defparameter +contract-sha256+
  "e747acee30edbf57a05d5b1c6d49e7dbfcbafc951753a87ceb9023031e31c333"
  "S-0034: contracts/BINUTILS-ADAPTER.md SHA-256.")

(defparameter +vectors-sha256+
  "244b5b047449b9adf95a9559eed1f4db0a7f8fe84a190f6c95ac6b1b7f3f1992"
  "S-0034 1.4: sealed S2 -r2 vectors/synthetic-vectors.json SHA-256.")

(defparameter +golden-sha256s+
  '(("floor-div-mod-O0.o.json"
     "12cefa869f298ec5f30defa1209c63823fa160261652196c6275e99f92817e31")
    ("floor-div-mod-O2.o.json"
     "355286691bf0ccf7c004642a202f1aaaf58a0efb5b67718c04083984297f3110")
    ("shapes-O0.o.json"
     "9ce5d120ccfdf3a56bef27adfdb44f998ee9b2c8a808ab295a856a7e2c11878d")
    ("shapes-O2.o.json"
     "e8f1c781081371ac7d4f99ba6936a17bea3a70066d70e5c808db46fe345a42b9"))
  "S-0034 1.4: the four sealed S2 golden JSON SHA-256 values.")

(defun oracle-metadata-violations ()
  (let ((metadata (oracle-metadata)) (violations '()))
    (unless (equal (getf metadata :format) "reverse-binutils-s3-oracle/1")
      (push :format violations))
    (unless (equal (getf metadata :contract-sha256) +contract-sha256+)
      (push :contract violations))
    (unless (equal (getf metadata :vectors-schema) "reverse-binutils-s2-vectors/2")
      (push :schema violations))
    (unless (equal (getf metadata :vectors-sha256) +vectors-sha256+)
      (push :vectors violations))
    (unless (equal (getf metadata :goldens) +golden-sha256s+)
      (push :goldens violations))
    (unless (equal (getf metadata :inventory) '(9 56 17 1 8 4))
      (push :inventory violations))
    (unless (equal (getf metadata :inventory)
                   (mapcar #'length (list (error-vectors) (grammar-vectors)
                                          (check-vectors) (parsed-limit-vectors)
                                          (probe-vectors) (golden-vectors))))
      (push :inventory-count violations))
    (nreverse violations)))

(defun golden-reference-violations ()
  "The oracle golden inputs reference exactly the thirty S-0034 5.1 rows."
  (let ((references '()) (violations '()))
    (dolist (entry (golden-vectors))
      (dolist (form (getf entry :positional))
        (ecase (first form)
          (:fixture (push (rest form) references))
          (:raw-fixtures (dolist (raw (rest form)) (push (rest raw) references))))))
    (unless (= (length references) 30) (push :reference-count violations))
    (unless (= (length (remove-duplicates references :key #'first :test #'string=))
               30)
      (push :reference-duplicate violations))
    (dolist (reference references)
      (unless (equal (third (assoc (first reference) +fixture-table+ :test #'string=))
                     (second reference))
        (push (list :reference (first reference)) violations)))
    (nreverse violations)))

(defun fixture-hash-violations ()
  "Shell-less /usr/bin/sha256sum over the contract and the thirty fixtures."
  (let* ((rows (cons (list "contract" (nth-value 1 (read-contract)) +contract-sha256+)
                     (mapcar (lambda (row)
                               (list (first row) (nth-value 1 (read-fixture (first row)))
                                     (third row)))
                             +fixture-table+)))
         (paths (mapcar (lambda (row) (namestring (second row))) rows))
         (output (uiop:run-program (list* "/usr/bin/sha256sum" "--" paths)
                                   :output :string))
         (lines (uiop:split-string (string-right-trim '(#\Newline) output)
                                   :separator '(#\Newline)))
         (violations '()))
    (unless (= (length lines) (length rows)) (push :line-count violations))
    (loop for row in rows
          for path in paths
          for line in lines
          unless (string= line (format nil "~A  ~A" (third row) path))
            do (push (list :hash (first row)) violations))
    (dolist (row +fixture-table+)
      (unless (= (length (read-fixture (first row))) (second row))
        (push (list :size (first row)) violations)))
    (nreverse violations)))

;;; ------------------------------------------------------------------
;;; Synthetic inputs of the checker teeth

(defun sorted-kinds (kinds)
  (sort (copy-list kinds) #'string< :key #'symbol-name))

(defun h6-synthetic-actual ()
  "S-0034 9 H6: E0 + C04 :fail + one C04 finding, as an actual result."
  (let ((envelope (expected-envelope "all-pass")))
    (set-path envelope '(:checks 3 :status) :fail)
    (set-path envelope '(:checks 3 :matched) 0)
    (set-path envelope '(:findings)
              (vector (list :check :section-octets :subject-kind :section
                            :section (copy-seq ".text") :name :not-applicable
                            :index :not-applicable)))
    (list :value envelope)))

(defun drifted-e0 ()
  "S-0034 9 H2: E0 with (:sections 0 :section-octets) 2 -> 3."
  (let ((envelope (expected-envelope "all-pass")))
    (unless (eql (getf (svref (getf envelope :sections) 0) :section-octets) 2)
      (error "E0 section-octets is not 2."))
    (set-path envelope '(:sections 0 :section-octets) 3)))

(defun synthetic-production (body &optional (prefix t))
  (octets-from-string
   (if prefix
       (concatenate 'string "(in-package \"REVERSE-BINUTILS\")" (string #\Newline)
                    body (string #\Newline))
       body)))

(defparameter +static-routes+
  '((:clean "(defun f (x) (+ x 1))" ())
    (:open "(defun f () (open \"x\"))" (:forbidden-symbol))
    (:case-fold-open "(defun f () (Open \"x\"))" (:forbidden-symbol))
    (:bar-escape "(defun f () (|OPEN| \"x\"))" (:escaped-token :forbidden-symbol))
    (:sbcl-private "(defun f () (sb-ext:quit))"
     (:qualified-token :implementation-package))
    (:uiop "(defun f () (uiop:run-program \"x\"))"
     (:qualified-token :implementation-package :forbidden-symbol))
    (:other-package "(defun f () (alexandria:iota 1))" (:qualified-token))
    (:function-quote "(defun f () #'car)" (:reader-dispatch))
    (:reader-eval "(defun f () #.(+ 1 2))" (:reader-dispatch))
    (:global-state "(defvar *x* 1)" (:forbidden-symbol))
    (:intern "(defun f () (intern \"X\"))" (:forbidden-symbol))
    (:second-package "(defpackage \"X\")" (:package-form)))
  "H5 GREEN: synthetic production bodies and their exact violation kinds.")

(defparameter +static-red-body+
  "(defun f () (open \"x\") (sb-ext:quit) #'car)"
  "H5 RED: (open \"x\"), an sb-ext: token and #'.")

(defparameter +oracle-probe-head+
  "(defpackage #:reverse/binutils-tests/oracle (:use #:cl) (:export #:oracle-metadata))
(in-package #:reverse/binutils-tests/oracle)
")

(defun oracle-route-violations (body &optional (head +oracle-probe-head+))
  (data-source-violations (octets-from-string (concatenate 'string head body))
                          "REVERSE/BINUTILS-TESTS/ORACLE" '("ORACLE-METADATA")))

(defparameter +oracle-routes+
  '((:clean "(defun oracle-metadata () '(:format \"x\" :count 1 :flag t :none nil (:nested -2)))"
     ())
    (:reader-eval "(defun oracle-metadata () '#.(list 1))" (:reader-dispatch :shape))
    (:backquote "(defun oracle-metadata () `(1 ,x))" (:reader-dispatch :shape))
    (:unreadable "(defun oracle-metadata () '(1 2)" (:unreadable))
    (:package-switch "(in-package #:cl-user)
(defun oracle-metadata () '(1))" (:shape :package-form))
    (:foreign-package "(defun oracle-metadata () '(alexandria:iota))"
     (:shape :qualified-token))
    (:funcall "(defun oracle-metadata () (funcall 'car '(1)))"
     (:shape :forbidden-symbol))
    (:string-escape "(defun oracle-metadata () '(\"a\\nb\"))" (:string-escape))
    (:undefined-export "(defun other-name () '(1))" (:shape)))
  "H3 GREEN: synthetic Oracle bodies and their exact violation kinds.")

(defparameter +oracle-red-body+
  "(defun oracle-metadata () (find-symbol \"X\" \"REVERSE-BINUTILS\") 'reverse-binutils::analyze-binutils-bundle)"
  "H3 RED: a production-qualified symbol and FIND-SYMBOL.")

(defparameter +oracle-extra-option-head+
  "(defpackage #:reverse/binutils-tests/oracle (:use #:cl) (:import-from #:cl #:car) (:export #:oracle-metadata))
(in-package #:reverse/binutils-tests/oracle)
")

;;; ------------------------------------------------------------------
;;; T16, T17 (ACCEPTANCE) and T18 (REACHABILITY)

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(deftest production-source-obeys-static-boundary
  (ok (null (production-static-violations)) "T16 static boundary and anchors")
  (note-acceptance :T16 'production-source-obeys-static-boundary))

(deftest fixtures-bind-sealed-s1-s2-facts
  (ok (null (reverse/binutils-tests::oracle-metadata-violations))
      "T17 oracle metadata")
  (ok (null (reverse/binutils-tests::golden-reference-violations))
      "T17 golden fixture references")
  (ok (null (reverse/binutils-tests::fixture-hash-violations))
      "T17 sha256sum and byte counts")
  (note-acceptance :T17 'fixtures-bind-sealed-s1-s2-facts))

(in-package "REVERSE/BINUTILS-TESTS/REACHABILITY")

(deftest acceptance-map-fully-executed
  (ok (null (acceptance-map-violations)) "T18 acceptance map"))

;;; ------------------------------------------------------------------
;;; H1 acceptance gate

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-GREEN")

(deftest acceptance-gate-classifies-synthetic-logs
  (let ((complete (reverse (copy-tree +acceptance-map+))))
    (ok (null (acceptance-map-violations +acceptance-map+ complete)) "COMPLETE")
    (ok (equal (acceptance-map-violations
                +acceptance-map+ (cons (cons :missing-tooth "MISSING-TOOTH") complete))
               '(:unmapped-id))
        "UNMAPPED-ID")
    (ok (equal (acceptance-map-violations +acceptance-map+ (rest complete))
               '(:not-executed))
        "NOT-EXECUTED")
    (ok (equal (acceptance-map-violations
                +acceptance-map+ (cons (copy-tree (first complete)) complete))
               '(:duplicate-log))
        "DUPLICATE")
    (ok (equal (acceptance-map-violations
                +acceptance-map+ (cons (cons :T01 "OTHER") complete))
               '(:unmapped-pair))
        "UNMAPPED-PAIR")))

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE-GATE-RED")

(deftest acceptance-gate-wiring-tooth
  (ok (null (acceptance-map-violations
             +acceptance-map+
             (cons (cons :missing-tooth "MISSING-TOOTH")
                   (copy-tree +acceptance-map+))))
      "MISSING-TOOTH"))

;;; ------------------------------------------------------------------
;;; H2 fixture drift

(in-package "REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-GREEN")

(deftest fixture-drift-classifies-synthetic-routes
  (let ((actual (call-adapter (base-positional) (base-keywords))))
    (ok (string= (case-descriptor (list :value (expected-envelope "all-pass")) actual)
                 "none")
        "CLEAN")
    (ok (string= (case-descriptor (list :value (reverse/binutils-tests::drifted-e0))
                                  actual)
                 "field:sections")
        "DRIFT")))

(in-package "REVERSE/BINUTILS-TESTS/FIXTURE-DRIFT-RED")

(deftest fixture-drift-wiring-tooth
  (let ((actual (call-adapter (base-positional) (base-keywords))))
    (ok (string= (case-descriptor (list :value (reverse/binutils-tests::drifted-e0))
                                  actual)
                 "none")
        "DRIFT")))

;;; ------------------------------------------------------------------
;;; H3 oracle policy

(in-package "REVERSE/BINUTILS-TESTS/ORACLE-POLICY-GREEN")

(deftest oracle-policy-classifies-synthetic-routes
  (ok (null (oracle-policy-violations)) "CLEAN-REAL-ORACLE-CASES-SNAPSHOT")
  (dolist (row reverse/binutils-tests::+oracle-routes+)
    (destructuring-bind (route body expected) row
      (ok (equal (reverse/binutils-tests::sorted-kinds
                  (reverse/binutils-tests::oracle-route-violations body))
                 (reverse/binutils-tests::sorted-kinds expected))
          (string route))))
  (ok (equal (reverse/binutils-tests::oracle-route-violations
              "(defun oracle-metadata () '(1))"
              reverse/binutils-tests::+oracle-extra-option-head+)
             '(:bootstrap))
      "BOOTSTRAP")
  (ok (equal (reverse/binutils-tests::sorted-kinds
              (reverse/binutils-tests::oracle-route-violations
               reverse/binutils-tests::+oracle-red-body+))
             (reverse/binutils-tests::sorted-kinds
              '(:shape :forbidden-symbol :qualified-token :production-package)))
      "PRODUCTION-QUALIFIED-FIND-SYMBOL")
  (ok (equal (data-package-snapshot-violations
              (list (cons "REVERSE/BINUTILS-TESTS/ORACLE" (list :package nil))))
             '(:snapshot))
      "SNAPSHOT-DRIFT"))

(in-package "REVERSE/BINUTILS-TESTS/ORACLE-POLICY-RED")

(deftest oracle-policy-wiring-tooth
  (ok (null (reverse/binutils-tests::oracle-route-violations
             reverse/binutils-tests::+oracle-red-body+))
      "PRODUCTION-QUALIFIED-FIND-SYMBOL"))

;;; ------------------------------------------------------------------
;;; H4 uniqueness

(in-package "REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-GREEN")

(deftest uniqueness-gate-classifies-synthetic-routes
  (let* ((positional (base-positional))
         (keywords (base-keywords))
         (result (call-adapter positional keywords)))
    (ok (and (eq (first result) :value)
             (null (output-sharing-violations (list (second result))
                                              positional keywords)))
        "REAL-E0"))
  (dolist (spec (golden-case-specs))
    (multiple-value-bind (positional keywords) (funcall (getf spec :inputs))
      (let ((result (call-adapter positional keywords)))
        (ok (and (eq (first result) :value)
                 (null (output-sharing-violations (list (second result))
                                                  positional keywords)))
            (spec-id spec)))))
  (let ((empty (make-hash-table :test #'eq)))
    (ok (null (mutable-sharing-violations
               (list (cons 1 (list :a (copy-seq "a") :b (vector (copy-seq "b")))))
               empty))
        "CLEAN")
    (let ((shared (copy-seq "x")))
      (ok (equal (mutable-sharing-violations
                  (list (cons 1 (list :a shared :b (list :c shared)))) empty)
                 '((:shared :string :envelope)))
          "STRING-SHARE"))
    (let ((shared (vector 1)))
      (ok (equal (mutable-sharing-violations
                  (list (cons 1 (list shared)) (cons 2 (list shared))) empty)
                 '((:shared :vector :cross-call)))
          "CROSS-CALL-SHARE"))
    (let ((shared (copy-seq "caller")) (forbidden (make-hash-table :test #'eq)))
      (setf (gethash shared forbidden) :caller)
      (ok (equal (mutable-sharing-violations (list (cons 1 (list :a shared)))
                                             forbidden)
                 '((:shared :string :caller)))
          "CALLER-SHARE"))
    (let ((shared (list 1 2)))
      (ok (equal (mutable-sharing-violations
                  (list (cons 1 (vector shared shared))) empty)
                 '((:shared :cons :envelope)))
          "CONS-SHARE"))))

(in-package "REVERSE/BINUTILS-TESTS/UNIQUENESS-GATE-RED")

(deftest uniqueness-gate-wiring-tooth
  (let ((shared (copy-seq "shared")))
    (ok (null (mutable-sharing-violations
               (list (cons 1 (list :format shared :asserted (list :run-id shared))))
               (make-hash-table :test #'eq)))
        "STRING-SHARE")))

;;; ------------------------------------------------------------------
;;; H5 static boundary

(in-package "REVERSE/BINUTILS-TESTS/STATIC-GATE-GREEN")

(deftest static-gate-classifies-synthetic-routes
  (ok (null (production-static-violations)) "CLEAN-REAL-PRODUCTION")
  (dolist (row reverse/binutils-tests::+static-routes+)
    (destructuring-bind (route body expected) row
      (ok (equal (reverse/binutils-tests::sorted-kinds
                  (production-text-violations
                   (reverse/binutils-tests::synthetic-production body)))
                 (reverse/binutils-tests::sorted-kinds expected))
          (string route))))
  (ok (equal (production-text-violations
              (reverse/binutils-tests::synthetic-production "(defun f () 1)" nil))
             '(:package-form))
      "MISSING-IN-PACKAGE")
  (ok (equal (production-text-violations
              (octets-from-string "(defpackage \"REVERSE-BINUTILS\")") t)
             '(:package-form))
      "PACKAGE-TEXT")
  (ok (equal (reverse/binutils-tests::sorted-kinds
              (production-text-violations
               (reverse/binutils-tests::synthetic-production
                reverse/binutils-tests::+static-red-body+)))
             (reverse/binutils-tests::sorted-kinds
              '(:forbidden-symbol :qualified-token :implementation-package
                :reader-dispatch)))
      "RED-BODY"))

(in-package "REVERSE/BINUTILS-TESTS/STATIC-GATE-RED")

(deftest static-gate-wiring-tooth
  (ok (null (production-text-violations
             (reverse/binutils-tests::synthetic-production
              reverse/binutils-tests::+static-red-body+)))
      "OPEN-SB-EXT-FUNCTION-QUOTE"))

;;; ------------------------------------------------------------------
;;; H6 case diff

(in-package "REVERSE/BINUTILS-TESTS/CASE-DIFF-GREEN")

(deftest case-diff-classifies-synthetic-routes
  (let ((e0 (list :value (expected-envelope "all-pass"))))
    (ok (string= (case-descriptor e0 (list :value (expected-envelope "all-pass")))
                 "none")
        "UNCHANGED")
    (ok (string= (case-descriptor e0 (reverse/binutils-tests::h6-synthetic-actual))
                 "check:C04,findings:C04")
        "C04")
    (ok (string= (case-descriptor
                  e0 (list :value (set-path (expected-envelope "all-pass")
                                            '(:status) :inconsistent)))
                 "status")
        "STATUS")
    (ok (string= (case-descriptor
                  e0 (list :value (set-path (expected-envelope "all-pass")
                                            '(:functions 0 :size) 9)))
                 "field:functions")
        "FIELD")
    (ok (string= (case-descriptor e0 (list :error :malformed-input :disassembly 0 0))
                 "condition")
        "CONDITION")
    (ok (string= (case-descriptor (list :error :input-size :disassembly nil nil)
                                  (list :error :input-size :disassembly nil nil))
                 "none")
        "CONDITION-EQUAL")
    (ok (string= (case-descriptor (list :error :input-size :disassembly nil nil)
                                  (list :error :input-size :gcc-assembly nil nil))
                 "condition")
        "CONDITION-FIELD")
    (ok (string= (case-descriptor (list :program-error) e0) "condition")
        "PROGRAM-ERROR")
    (ok (string= (case-label "h6-synthetic" "none") "CASE h6-synthetic DIFF none")
        "LABEL")))

(in-package "REVERSE/BINUTILS-TESTS/CASE-DIFF-RED")

(deftest case-diff-wiring-tooth
  (let ((descriptor (case-descriptor (list :value (expected-envelope "all-pass"))
                                     (reverse/binutils-tests::h6-synthetic-actual))))
    (ok (string= descriptor "none") (case-label "h6-synthetic" descriptor))))
