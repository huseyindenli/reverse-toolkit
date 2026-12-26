(in-package "REVERSE-TOOL-EVIDENCE")

;;; contracts/TOOL-EVIDENCE.md sections 2.2-2.4, 3 and 4.2 K2-K4.  Schema
;;; tables and fixed texts are produced by functions; production keeps no
;;; global state.  The shared grammar comes from the MANUAL core predicates
;;; (S-0036 section 3.4); only the lowercase hex64 and object-name predicates
;;; and the exact literal comparisons are local.

;;; ---------------------------------------------------------------------------
;;; Schema tables (sections 3.1 and 3.2)

(defun %schema (kind)
  "Exact field order of the KIND (:sbcl-trace or :binutils) context."
  (if (eq kind :sbcl-trace)
      (list :format :claim-id :evidence-id :anomaly-claim-id
            :anomaly-evidence-id :test-id :review-mode :scope :assumptions
            :artifact-refs :adapter-run-id :verification-run-id :exact-commit
            :sbcl-version :platform :profile :fasl-cache-directory :seed
            :input-version :configuration-id :metrics :exit-code :failure-code
            :source-sha256 :implementation :implementation-version :machine
            :software :compile-warnings-p :compile-failure-p :reserved)
      (list :format :claim-id :evidence-id :test-id :review-mode :scope
            :assumptions :artifact-refs :adapter-run-id :verification-run-id
            :exact-commit :sbcl-version :platform :profile
            :fasl-cache-directory :seed :input-version :configuration-id
            :metrics :exit-code :failure-code :source-id :source-sha256
            :object-name :object-sha256 :optimization :material-origin
            :toolchain-id :reserved)))

(defun %field-value (context field kind)
  "Value of FIELD in a K2-checked CONTEXT of KIND."
  (svref (svref context (position field (%schema kind))) 1))

(defun %identity-field-p (field)
  "Primary claim/evidence identities and the test id (section 2.4)."
  (member field (list :claim-id :evidence-id :anomaly-claim-id
                      :anomaly-evidence-id :test-id)))

(defun %run-id-field-p (field)
  (member field (list :adapter-run-id :verification-run-id)))

(defun %toolchain-literal ()
  "contracts/BINUTILS-ADAPTER.md section 3 exact toolchain literal."
  "gnu-binutils-2.42-4ubuntu2.12+gcc-13.3.0-6ubuntu2~24.04.2+x86_64-linux-gnu")

;;; ---------------------------------------------------------------------------
;;; K2: shallow shape in one pass

(defun %entry-shape-p (entry)
  (and (simple-vector-p entry)
       (= (length entry) 2)
       (keywordp (svref entry 0))))

(defun %check-shape (context kind)
  "K2: the schema indices in one pass from 0, then the first extra entry."
  (unless (simple-vector-p context)
    (%bridge-error :invalid-context nil))
  (let ((schema (%schema kind))
        (size (length context)))
    ;; MUTANT-ANCHOR M02
    (loop for expected in schema
          for index from 0
          do (when (>= index size)
               (%bridge-error :missing-context-field expected))
             (let ((entry (svref context index)))
               (unless (%entry-shape-p entry)
                 (%bridge-error :invalid-context nil))
               (unless (eq (svref entry 0) expected)
                 ;; MUTANT-ANCHOR M01
                 (%bridge-error :context-field-order expected))))
    ;; MUTANT-ANCHOR M03
    (when (> size (length schema))
      (let ((entry (svref context (length schema))))
        (%bridge-error :extra-context-field
                       (if (%entry-shape-p entry) (svref entry 0) nil))))))

;;; ---------------------------------------------------------------------------
;;; K3: field grammar in schema order

(defun %hex64-p (value)
  (and (stringp value)
       (= (length value) 64)
       (every (lambda (character) (find character "0123456789abcdef"))
              value)))

(defun %object-name-p (value)
  "contracts/BINUTILS-ADAPTER.md section 3: ASCII [A-Za-z0-9_.-], 1-255 bytes."
  (and (stringp value)
       (<= 1 (length value) 255)
       (every (lambda (character)
                (find character
                      "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-"))
              value)))

(defun %encodable-string-p (value)
  "A string, empty included, that strictly encodes as UTF-8 (section 2.4)."
  (and (stringp value)
       (nth-value 1 (reverse::utf8-byte-length value))))

(defun %literal-p (value literal)
  (and (stringp value) (string= value literal)))

(defun %assumptions-p (value)
  (or (eq value :not-applicable)
      (and (simple-vector-p value)
           (<= 1 (length value) 4096)
           (every (function reverse::text+-p) value))))

(defun %artifact-refs-p (value)
  (and (simple-vector-p value)
       (= (length value) 2)
       (reverse::path-p (svref value 0))
       (reverse::path-p (svref value 1))
       ;; MUTANT-ANCHOR M09
       (not (string= (svref value 0) (svref value 1)))))

(defun %field-valid-p (field value kind)
  "Section 3 domain of FIELD in a KIND context.  Strict UTF-8 encodability is
part of every string domain; an exact ASCII literal implies it."
  (let ((trace (eq kind :sbcl-trace)))
    (case field
      (:format
       (%literal-p value (if trace
                             "reverse-tool-evidence-sbcl-trace-context/1"
                             "reverse-tool-evidence-binutils-context/1")))
      ((:claim-id :evidence-id :anomaly-claim-id :anomaly-evidence-id :test-id
        :adapter-run-id :verification-run-id :source-id)
       (reverse::id-p value))
      (:review-mode (member value (list :manual :single :panel)))
      ((:scope :sbcl-version :platform) (reverse::text+-p value))
      (:assumptions (%assumptions-p value))
      (:artifact-refs (%artifact-refs-p value))
      (:exact-commit (reverse::lowercase-hex40-p value))
      (:profile (member value (list :correctness :measurement)))
      (:fasl-cache-directory (reverse::directory-path-p value))
      (:seed (or (integerp value) (eq value :not-applicable)))
      (:input-version
       (%literal-p value (if trace
                             "reverse-sbcl-trace/1"
                             "reverse-binutils-cross-check/1")))
      (:configuration-id
       (%literal-p value (if trace
                             "reverse-tool-evidence-sbcl-trace/1"
                             "reverse-tool-evidence-binutils/1")))
      ((:metrics :reserved) (eq value :not-applicable))
      (:exit-code
       (if trace
           (eql value 0)
           (or (eql value 0) (eql value 1))))
      (:failure-code
       (if trace
           (eq value :not-applicable)
           (or (eq value :not-applicable) (eq value :binutils-inconsistent))))
      ((:source-sha256 :object-sha256) (%hex64-p value))
      ((:implementation :implementation-version :machine :software)
       ;; MUTANT-ANCHOR M04
       (%encodable-string-p value))
      ((:compile-warnings-p :compile-failure-p)
       (or (eq value t) (eq value nil)))
      (:object-name (%object-name-p value))
      (:optimization (or (eq value :o0) (eq value :o2)))
      (:material-origin
       ;; MUTANT-ANCHOR M06
       (eq value :first-party))
      (:toolchain-id
       ;; MUTANT-ANCHOR M07
       (%literal-p value (%toolchain-literal)))
      (otherwise nil))))

(defun %string-octets (value)
  "UTF-8 length of a string value; 0 for any other value.  After the K3 field
gates every counted string is encodable, so the 0 branch for an unencodable
string is only a defensive fallback."
  (if (stringp value)
      (or (reverse::utf8-byte-length value) 0)
      0))

(defun %context-text-size (context)
  "Sum of the UTF-8 lengths of every string value, vector elements included;
keywords, integers and booleans are not counted."
  (loop for entry across context
        for value = (svref entry 1)
        sum (if (simple-vector-p value)
                (loop for element across value
                      sum (%string-octets element))
                (%string-octets value))))

(defun %check-total-size (context)
  ;; MUTANT-ANCHOR M10
  (when (> (%context-text-size context) 1048576)
    (%bridge-error :context-size nil)))

(defun %check-domain (context kind)
  "K3: the first domain fault in schema order.  A validated identity is
compared with the earlier validated primary/test identities and the fault is
reported in the later field; each run id is compared with the same set.  The
total size is tried only after every field passes."
  (let ((identities '()))
    (loop for entry across context
          for field = (svref entry 0)
          for value = (svref entry 1)
          do (unless (%field-valid-p field value kind)
               (%bridge-error :invalid-context-field field))
             (when (or (%identity-field-p field) (%run-id-field-p field))
               (let ((earlier (find value identities
                                    :key (function cdr)
                                    :test (function string=))))
                 (when earlier
                   ;; MUTANT-ANCHOR M08
                   (%bridge-error :invalid-context-field field))))
             (when (%identity-field-p field)
               (push (cons field value) identities))))
  ;; MUTANT-ANCHOR M05
  (%check-total-size context))

;;; ---------------------------------------------------------------------------
;;; K4: explicit run binding

(defun %check-run-binding (context kind)
  "K4: the two separately validated run ids must be string=."
  (let ((adapter-run-id (%field-value context :adapter-run-id kind))
        (verification-run-id (%field-value context :verification-run-id kind)))
    ;; MUTANT-ANCHOR M11
    ;; MUTANT-ANCHOR M12
    (unless (string= adapter-run-id verification-run-id)
      (%bridge-error :run-id-mismatch :verification-run-id))))
