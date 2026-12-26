;;;; tests/tool-evidence/gates.lisp - T14 static boundary, T15 oracle binding,
;;;; T16 reachability and the H1-H6 RED/GREEN checker teeth (S-0036 6, 9).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS")

;;; ------------------------------------------------------------------
;;; Oracle binding (S-0036 5.2-5.3; T15)

(defun %contract-hash (metadata relative)
  (second (assoc relative (getf metadata :contracts) :test #'string=)))

(defun oracle-metadata-violations ()
  (let ((metadata (oracle-metadata)) (violations '()))
    (unless (equal (getf metadata :format) "reverse-tool-evidence-s2-oracle/1")
      (push :format violations))
    (unless (equal (mapcar #'first (getf metadata :contracts))
                   '("contracts/TOOL-EVIDENCE.md" "contracts/SBCL-TRACE-ADAPTER.md"
                     "contracts/BINUTILS-ADAPTER.md" "contracts/MANUAL-CORE.md"))
      (push :contracts violations))
    (unless (and (eql (getf metadata :rows) 24) (= (length (vector-rows)) 24))
      (push :rows violations))
    (unless (and (eql (getf metadata :adapter-inputs) 10)
                 (= (length (adapter-inputs)) 10))
      (push :adapter-inputs violations))
    (dolist (entry (adapter-inputs))
      (let* ((plist (rest entry))
             (contract (if (eq (first (getf plist :input)) :octets)
                           "contracts/SBCL-TRACE-ADAPTER.md"
                           "contracts/BINUTILS-ADAPTER.md")))
        (unless (equal (getf plist :contract-sha256)
                       (%contract-hash metadata contract))
          (push (list :input-contract (first entry)) violations))))
    (dolist (row (vector-rows))
      (let ((expect (getf row :expect))
            (input (rest (assoc (getf row :input) (adapter-inputs) :test #'string=))))
        (unless (eq (getf row :adapter)
                    (if (eq (first (getf input :input)) :octets) :sbcl-trace :binutils))
          (push (list :row-adapter (getf row :id)) violations))
        (when (eq (first expect) :values)
          (unless (equal (getf (rest expect) :envelope)
                         (list :adapter-case (getf input :contract-sha256)
                               (getf input :case-id) (getf input :case-sha256)))
            (push (list :row-envelope (getf row :id)) violations)))))
    (nreverse violations)))

(defun contract-hash-violations ()
  "Shell-less /usr/bin/sha256sum over the four repo contracts named by the
oracle metadata."
  (let* ((rows (getf (oracle-metadata) :contracts))
         (paths (mapcar (lambda (row) (namestring (repo-file-path (first row)))) rows))
         (output (uiop:run-program (list* "/usr/bin/sha256sum" "--" paths)
                                   :output :string))
         (lines (uiop:split-string (string-right-trim '(#\Newline) output)
                                   :separator '(#\Newline)))
         (violations '()))
    (unless (= (length lines) (length rows)) (push :line-count violations))
    (loop for row in rows
          for path in paths
          for line in lines
          unless (string= line (format nil "~A  ~A" (second row) path))
            do (push (list :hash (first row)) violations))
    (nreverse violations)))

;;; ------------------------------------------------------------------
;;; Synthetic inputs of the checker teeth

(defun sorted-kinds (kinds)
  (sort (copy-list kinds) #'string< :key #'symbol-name))

(defun drifted-trace-e01 ()
  "S-0036 9 H2: X[trace-e01] with trace-octets=173 in the parse detail."
  (let* ((expected (row-expected "trace-e01"))
         (detail (getf (cdr (first (getf (rest expected) :evidence))) :detail))
         (position (search "trace-octets=172;" detail)))
    (unless position (error "X[trace-e01] parse detail is not trace-octets=172."))
    (set-expected-field expected :evidence 0 :detail
                        (concatenate 'string (subseq detail 0 position)
                                     "trace-octets=173;"
                                     (subseq detail (+ position 17))))))

(defun %build-record (expected)
  (destructuring-bind (kind &rest plist) expected
    (apply (ecase kind
             (:claim #'reverse::make-claim-record)
             (:evidence #'reverse::make-evidence-record)
             (:run #'reverse::make-verification-run-record))
           plist)))

(defun synthetic-values (expected &key share-refs (envelope-input "E01"))
  "A values result built from realized EXPECTED records; SHARE-REFS binds the
parse evidence artifact vector into the anomaly evidence."
  (let ((evidence-records (getf (rest expected) :evidence)))
    (when share-refs
      (setf (getf (cdr (second evidence-records)) :artifact-refs)
            (getf (cdr (first evidence-records)) :artifact-refs)))
    (let ((direct (call-adapter-direct :sbcl-trace (realize-input envelope-input)
                                       (row-context "trace-e01"))))
      (unless (eq (first direct) :value)
        (error "Synthetic values: the direct adapter call gave no envelope."))
      (list :values
            (map 'simple-vector #'%build-record (getf (rest expected) :claims))
            (map 'simple-vector #'%build-record evidence-records)
            (map 'simple-vector #'%build-record (getf (rest expected) :runs))
            (second direct)))))

(defun h6-synthetic-actual ()
  "S-0036 9 H6: X[trace-e01] + parse detail difference + shared artifact
vector, as an actual result."
  (synthetic-values (drifted-trace-e01) :share-refs t))

(defun trace-e01-descriptor (expected actual)
  (case-descriptor expected actual :sbcl-trace (realize-input "E01")
                   (row-context "trace-e01")))

(defun synthetic-production (body &optional (prefix t))
  (octets-from-string
   (if prefix
       (concatenate 'string "(in-package \"REVERSE-TOOL-EVIDENCE\")" (string #\Newline)
                    body (string #\Newline))
       body)))

(defparameter +static-routes+
  '((:clean "(defun f (x) (+ x 1))" ())
    (:allowed-core "(defun f (x) (reverse::id-p x))" ())
    (:open "(defun f () (open \"x\"))" (:forbidden-symbol))
    (:case-fold-open "(defun f () (Open \"x\"))" (:forbidden-symbol))
    (:bar-escape "(defun f () (|OPEN| \"x\"))" (:escaped-token :forbidden-symbol))
    (:sbcl-private "(defun f () (sb-ext:quit))"
     (:qualified-token :implementation-package))
    (:uiop "(defun f () (uiop:run-program \"x\"))"
     (:qualified-token :implementation-package :forbidden-symbol))
    (:cl-prefix "(defun f () (cl:car nil))" (:qualified-token :implementation-package))
    (:unlisted-core "(defun f (x) (reverse::text*-p x))" (:qualified-token))
    (:single-colon-private "(defun f (x) (reverse:id-p x))" (:qualified-token))
    (:function-quote "(defun f () #'car)" (:reader-dispatch))
    (:reader-eval "(defun f () #.(+ 1 2))" (:reader-dispatch))
    (:global-state "(defvar *x* 1)" (:forbidden-symbol))
    (:constant "(defconstant +x+ 1)" (:forbidden-symbol))
    (:handler-bind "(defun f () (handler-bind () 1))" (:forbidden-symbol))
    (:ignore-errors "(defun f () (ignore-errors 1))" (:forbidden-symbol))
    (:intern "(defun f () (intern \"X\"))" (:forbidden-symbol))
    (:retired-code "(defun f () :invalid-diagnostics)" (:retired-text))
    (:retired-text "(defun f () \"unsupported-review-mode\")" (:retired-text))
    (:second-package "(defpackage \"X\")" (:package-form)))
  "H5 GREEN: synthetic production bodies and their exact violation kinds.")

(defparameter +static-red-body+
  "(defun f () (open \"x\") (sb-ext:quit) #'car (reverse::text*-p \"x\"))"
  "H5 RED: (open \"x\"), an sb-ext: token, #' and an unlisted reverse:: symbol.")

(defun %replace-source (name text)
  "SOURCES alist with production component NAME replaced by TEXT."
  (list (cons name (octets-from-string text))))

(defparameter +oracle-probe-head+
  "(defpackage #:reverse/tool-evidence-tests/oracle (:use #:cl) (:export #:oracle-metadata))
(in-package #:reverse/tool-evidence-tests/oracle)
")

(defun oracle-route-violations (body &optional (head +oracle-probe-head+))
  (data-source-violations (octets-from-string (concatenate 'string head body))
                          "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE" '("ORACLE-METADATA")))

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
  "H3 GREEN: synthetic oracle bodies and their exact violation kinds.")

(defparameter +oracle-red-body+
  "(defun oracle-metadata () (find-symbol \"X\" \"REVERSE-TOOL-EVIDENCE\") 'reverse-tool-evidence::%self-gate)"
  "H3 RED: a production-qualified symbol and FIND-SYMBOL.")

(defparameter +oracle-extra-option-head+
  "(defpackage #:reverse/tool-evidence-tests/oracle (:use #:cl) (:import-from #:cl #:car) (:export #:oracle-metadata))
(in-package #:reverse/tool-evidence-tests/oracle)
")

(defun synthetic-shared-outputs ()
  "H4: one mutable string bound to two synthetic record positions."
  (let ((shared (copy-seq "shared")))
    (list (vector (reverse::make-claim-record :id shared :scope shared))
          (vector) (vector) (list :format (copy-seq "x")))))

;;; ------------------------------------------------------------------
;;; T14, T15 (ACCEPTANCE) and T16 (REACHABILITY)

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(deftest production-source-obeys-static-boundary
  (ok (null (production-static-violations)) "T14 static boundary and anchors")
  (note-acceptance :T14 'production-source-obeys-static-boundary))

(deftest oracle-binds-repo-contracts
  (ok (null (reverse/tool-evidence-tests::oracle-metadata-violations))
      "T15 oracle metadata, inputs and envelope refs")
  (ok (null (reverse/tool-evidence-tests::contract-hash-violations))
      "T15 sha256sum of the four repo contracts")
  (note-acceptance :T15 'oracle-binds-repo-contracts))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/REACHABILITY")

(deftest acceptance-map-fully-executed
  (ok (null (acceptance-map-violations)) "T16 acceptance map"))

;;; ------------------------------------------------------------------
;;; H1 acceptance gate

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-GREEN")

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

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE-GATE-RED")

(deftest acceptance-gate-wiring-tooth
  (ok (null (acceptance-map-violations
             +acceptance-map+
             (cons (cons :missing-tooth "MISSING-TOOTH")
                   (copy-tree +acceptance-map+))))
      "MISSING-TOOTH"))

;;; ------------------------------------------------------------------
;;; H2 oracle drift

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-GREEN")

(deftest oracle-drift-classifies-synthetic-routes
  (let ((actual (call-bridge :sbcl-trace (realize-input "E01")
                             (row-context "trace-e01"))))
    (ok (string= (reverse/tool-evidence-tests::trace-e01-descriptor
                  (row-expected "trace-e01") actual)
                 "none")
        "CLEAN")
    (ok (string= (reverse/tool-evidence-tests::trace-e01-descriptor
                  (reverse/tool-evidence-tests::drifted-trace-e01) actual)
                 "evidence")
        "DRIFT")))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-DRIFT-RED")

(deftest oracle-drift-wiring-tooth
  (let ((actual (call-bridge :sbcl-trace (realize-input "E01")
                             (row-context "trace-e01"))))
    (ok (string= (reverse/tool-evidence-tests::trace-e01-descriptor
                  (reverse/tool-evidence-tests::drifted-trace-e01) actual)
                 "none")
        "DRIFT")))

;;; ------------------------------------------------------------------
;;; H3 oracle policy

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-GREEN")

(deftest oracle-policy-classifies-synthetic-routes
  (ok (null (oracle-policy-violations)) "CLEAN-REAL-ORACLE-SNAPSHOT")
  (dolist (row reverse/tool-evidence-tests::+oracle-routes+)
    (destructuring-bind (route body expected) row
      (ok (equal (reverse/tool-evidence-tests::sorted-kinds
                  (reverse/tool-evidence-tests::oracle-route-violations body))
                 (reverse/tool-evidence-tests::sorted-kinds expected))
          (string route))))
  (ok (equal (reverse/tool-evidence-tests::oracle-route-violations
              "(defun oracle-metadata () '(1))"
              reverse/tool-evidence-tests::+oracle-extra-option-head+)
             '(:bootstrap))
      "BOOTSTRAP")
  (ok (equal (reverse/tool-evidence-tests::sorted-kinds
              (reverse/tool-evidence-tests::oracle-route-violations
               reverse/tool-evidence-tests::+oracle-red-body+))
             (reverse/tool-evidence-tests::sorted-kinds
              '(:shape :forbidden-symbol :qualified-token :production-package)))
      "PRODUCTION-QUALIFIED-FIND-SYMBOL")
  (ok (equal (data-package-snapshot-violations
              (list (cons "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE" (list :package nil))))
             '(:snapshot))
      "SNAPSHOT-DRIFT"))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE-POLICY-RED")

(deftest oracle-policy-wiring-tooth
  (ok (null (reverse/tool-evidence-tests::oracle-route-violations
             reverse/tool-evidence-tests::+oracle-red-body+))
      "PRODUCTION-QUALIFIED-FIND-SYMBOL"))

;;; ------------------------------------------------------------------
;;; H4 uniqueness

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-GREEN")

(deftest uniqueness-gate-classifies-synthetic-routes
  (dolist (id '("trace-e01" "bin-all-pass"))
    (let* ((adapter (row-adapter id))
           (input (row-input id))
           (context (row-context id))
           (result (call-bridge adapter input context)))
      (ok (and (eq (first result) :values)
               (= (length result) 5)
               (not (output-alias-p (rest result) input context)))
          (concatenate 'string "REAL-" id))))
  (ok (not (output-alias-p
            (list (vector (reverse::make-claim-record :id (copy-seq "a")
                                                      :scope (copy-seq "a")))
                  (vector) (vector) (list :format (copy-seq "x")))
            nil nil))
      "CLEAN")
  (ok (output-alias-p (reverse/tool-evidence-tests::synthetic-shared-outputs) nil nil)
      "RECORD-STRING-SHARE")
  (let ((shared (copy-seq "caller")))
    (ok (output-alias-p (list (vector (reverse::make-claim-record :id shared))
                              (vector) (vector) (list :format (copy-seq "x")))
                        nil (vector (vector :claim-id shared)))
        "CONTEXT-SHARE"))
  (let ((shared (vector (copy-seq "a/x") (copy-seq "a/y"))))
    (ok (output-alias-p (list (vector) (vector) (vector) (list :refs shared))
                        nil (vector (vector :artifact-refs shared)))
        "ENVELOPE-CONTEXT-SHARE"))
  (let ((shared (copy-seq "x")))
    (ok (not (output-alias-p (list (vector) (vector) (vector)
                                   (list :format (copy-seq "y")))
                             nil nil
                             (list (vector) (vector) (vector)
                                   (list :format shared :other shared))))
        "CROSS-CALL-IGNORES-ENVELOPE-INTERNAL"))
  (let ((shared (copy-seq "x")))
    (ok (output-alias-p (list (vector (reverse::make-claim-record :id shared))
                              (vector) (vector) (list :format (copy-seq "y")))
                        nil nil
                        (list (vector) (vector) (vector) (list :format shared)))
        "CROSS-CALL-SHARE")))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/UNIQUENESS-GATE-RED")

(deftest uniqueness-gate-wiring-tooth
  (ok (not (output-alias-p (reverse/tool-evidence-tests::synthetic-shared-outputs)
                           nil nil))
      "RECORD-STRING-SHARE"))

;;; ------------------------------------------------------------------
;;; H5 static boundary

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-GREEN")

(deftest static-gate-classifies-synthetic-routes
  (ok (null (production-static-violations)) "CLEAN-REAL-PRODUCTION")
  (dolist (row reverse/tool-evidence-tests::+static-routes+)
    (destructuring-bind (route body expected) row
      (ok (equal (reverse/tool-evidence-tests::sorted-kinds
                  (production-text-violations
                   (reverse/tool-evidence-tests::synthetic-production body)))
                 (reverse/tool-evidence-tests::sorted-kinds expected))
          (string route))))
  (ok (equal (production-text-violations
              (reverse/tool-evidence-tests::synthetic-production "(defun f () 1)" nil))
             '(:package-form))
      "MISSING-IN-PACKAGE")
  (ok (equal (production-text-violations
              (octets-from-string "(defpackage \"REVERSE-TOOL-EVIDENCE\")") t)
             '(:package-form))
      "PACKAGE-TEXT")
  (ok (equal (production-static-violations
              (reverse/tool-evidence-tests::%replace-source
               "build" "(in-package \"REVERSE-TOOL-EVIDENCE\")
(defun f () 1)
"))
             '(:handler-case :anchor-count))
      "HANDLER-CASE-AND-ANCHORS-MISSING")
  (ok (equal (production-static-violations
              (reverse/tool-evidence-tests::%replace-source
               "api" (concatenate 'string
                                  (map 'string #'code-char
                                       (read-production-source "api"))
                                  ";; MUTANT-ANCHOR M13"
                                  (string #\Newline)
                                  "(defun g () (handler-case 1 (error () 2)))"
                                  (string #\Newline))))
             '(:handler-case :anchor-count))
      "HANDLER-CASE-OUTSIDE-AND-ANCHOR-DUPLICATE")
  (ok (equal (reverse/tool-evidence-tests::sorted-kinds
              (production-text-violations
               (reverse/tool-evidence-tests::synthetic-production
                reverse/tool-evidence-tests::+static-red-body+)))
             (reverse/tool-evidence-tests::sorted-kinds
              '(:forbidden-symbol :qualified-token :implementation-package
                :reader-dispatch)))
      "RED-BODY"))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/STATIC-GATE-RED")

(deftest static-gate-wiring-tooth
  (ok (null (production-text-violations
             (reverse/tool-evidence-tests::synthetic-production
              reverse/tool-evidence-tests::+static-red-body+)))
      "OPEN-SB-EXT-FUNCTION-QUOTE-UNLISTED-CORE"))

;;; ------------------------------------------------------------------
;;; H6 case diff

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-GREEN")

(deftest case-diff-classifies-synthetic-routes
  (flet ((descriptor (expected actual)
           (reverse/tool-evidence-tests::trace-e01-descriptor expected actual)))
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (row-expected "trace-e01")))
                 "none")
        "UNCHANGED")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (reverse/tool-evidence-tests::drifted-trace-e01)))
                 "evidence")
        "EVIDENCE")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (row-expected "trace-e01") :share-refs t))
                 "alias")
        "ALIAS")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::h6-synthetic-actual))
                 "alias,evidence")
        "ALIAS-EVIDENCE")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (set-expected-field (row-expected "trace-e01")
                                                  :claims 0 :statement
                                                  (copy-seq "Other."))))
                 "claims")
        "CLAIMS")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (set-expected-field (row-expected "trace-e01")
                                                  :runs 0 :seed 1)))
                 "runs")
        "RUNS")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (reverse/tool-evidence-tests::synthetic-values
                              (row-expected "trace-e01") :envelope-input "E03"))
                 "envelope")
        "ENVELOPE")
    (ok (string= (descriptor (row-expected "trace-e01")
                             (list :bridge-error :internal-core-rejection nil))
                 "condition")
        "CONDITION")
    (ok (string= (descriptor (list :bridge-error :context-size nil)
                             (list :bridge-error :context-size nil))
                 "none")
        "CONDITION-EQUAL")
    (ok (string= (descriptor (list :bridge-error :context-size nil)
                             (list :bridge-error :invalid-context-field :scope))
                 "condition")
        "CONDITION-CODE-FIELD")
    (ok (string= (descriptor (list :program-error)
                             (reverse/tool-evidence-tests::synthetic-values
                              (row-expected "trace-e01")))
                 "condition")
        "PROGRAM-ERROR")
    (ok (string= (case-label "h6-synthetic" "none") "CASE h6-synthetic DIFF none")
        "LABEL")))

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/CASE-DIFF-RED")

(deftest case-diff-wiring-tooth
  (let ((descriptor (reverse/tool-evidence-tests::trace-e01-descriptor
                     (row-expected "trace-e01")
                     (reverse/tool-evidence-tests::h6-synthetic-actual))))
    (ok (string= descriptor "none") (case-label "h6-synthetic" descriptor))))
