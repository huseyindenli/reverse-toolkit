;;;; tests/tool-evidence/helpers.lisp - S-0036 sections 5-7 and 9: frozen
;;;; file bindings, oracle realization, the owner case specifications, bridge
;;;; and direct adapter calls, type-sensitive comparison, the case-diff
;;;; descriptor, the acceptance map, the sharing walker and the non-interning
;;;; tokenizers of the static and oracle-policy gates.

(in-package "REVERSE/TOOL-EVIDENCE-TESTS")

;;; ------------------------------------------------------------------
;;; 1. Frozen file bindings (S-0036 5.8; T14, T15)

(defparameter +production-components+
  '("package" "condition" "context" "build" "api")
  "S-0036 2: the five production components in ASDF order.")

(defun %component-path (system name)
  (asdf:component-pathname
   (asdf:find-component (asdf:find-system system) name)))

(defun %bound-path (relative candidate)
  "CANDIDATE must be the repo-relative file RELATIVE under the reverse root."
  (let* ((root (truename (asdf:system-source-directory "reverse")))
         (actual (truename candidate))
         (expected (truename (uiop:subpathname root relative))))
    (unless (and (uiop:subpathp actual root) (equal actual expected))
      (error "Test file path escaped its frozen binding: ~A" relative))
    actual))

(defun %read-octets (path)
  (with-open-file (stream path :direction :input
                               :element-type '(unsigned-byte 8))
    (let ((result (make-array (file-length stream)
                              :element-type '(unsigned-byte 8))))
      (unless (= (read-sequence result stream) (length result))
        (error "Short read: ~A" path))
      result)))

(defun read-production-source (name)
  (unless (member name +production-components+ :test #'string=)
    (error "Unknown production component: ~A" name))
  (let ((path (%bound-path (format nil "src/tool-evidence/~A.lisp" name)
                           (%component-path "reverse/tool-evidence" name))))
    (values (%read-octets path) path)))

(defun read-oracle-source ()
  (let ((path (%bound-path "tests/tool-evidence/oracle.lisp"
                           (%component-path "reverse/tool-evidence-tests"
                                            "oracle"))))
    (values (%read-octets path) path)))

(defun repo-file-path (relative)
  (%bound-path relative
               (uiop:subpathname (asdf:system-source-directory "reverse")
                                 relative)))

;;; ------------------------------------------------------------------
;;; 2. Octet recipes (S-0036 5.3: S-0034 5.3 grammar)

(defun %simple-octets (length)
  (make-array length :element-type '(unsigned-byte 8)))

(defun %concat-octets (parts)
  (let* ((total (reduce #'+ parts :key #'length :initial-value 0))
         (result (%simple-octets total))
         (start 0))
    (dolist (part parts result)
      (replace result part :start1 start)
      (incf start (length part)))))

(defun %hex-digit (character)
  (or (position character "0123456789abcdef")
      (error "Invalid lowercase hex recipe.")))

(defun materialize-recipe (recipe)
  "Fresh simple octet vector for a closed-grammar octet RECIPE."
  (unless (and (consp recipe) (keywordp (first recipe)))
    (error "Invalid octet recipe."))
  (ecase (first recipe)
    (:hex
     (destructuring-bind (text) (rest recipe)
       (unless (and (stringp text) (evenp (length text)))
         (error "Invalid hex recipe."))
       (let ((result (%simple-octets (floor (length text) 2))))
         (dotimes (index (length result) result)
           (setf (aref result index)
                 (+ (* 16 (%hex-digit (char text (* 2 index))))
                    (%hex-digit (char text (1+ (* 2 index))))))))))
    (:repeat
     (destructuring-bind (octet count) (rest recipe)
       (unless (and (typep octet '(integer 0 255)) (typep count '(integer 0)))
         (error "Invalid repeat recipe."))
       (make-array count :element-type '(unsigned-byte 8) :initial-element octet)))
    (:concat
     (%concat-octets (mapcar #'materialize-recipe (rest recipe))))))

(defun octets-from-string (string)
  "ASCII octets of STRING (synthetic gate inputs only)."
  (let ((result (%simple-octets (length string))))
    (dotimes (index (length string) result)
      (let ((code (char-code (char string index))))
        (unless (< code 128) (error "Synthetic text is not ASCII."))
        (setf (aref result index) code)))))

;;; ------------------------------------------------------------------
;;; 3. Adapter inputs, contexts and expectations (S-0036 5.3, 7)

(defun %named-input (name)
  (or (assoc name (adapter-inputs) :test #'string=)
      (error "Unknown adapter input ~A" name)))

(defun %octets-form (form)
  (unless (and (consp form) (eq (first form) :octets) (= (length form) 2))
    (error "Invalid octets form."))
  (materialize-recipe (second form)))

(defun %raw-form (form)
  (unless (and (consp form) (eq (first form) :raw))
    (error "Invalid raw form."))
  (map 'simple-vector
       (lambda (entry)
         (destructuring-bind (name octets) entry
           (unless (stringp name) (error "Invalid raw entry name."))
           (vector (copy-seq name) (%octets-form octets))))
       (rest form)))

(defun realize-input (name)
  "Fresh raw input of the adapter input NAME: an octet vector for a trace
input, the list of seven positional arguments for a binutils input."
  (let ((input (getf (rest (%named-input name)) :input)))
    (ecase (first input)
      (:octets (%octets-form input))
      (:binutils
       (destructuring-bind (d r rs ry nm raw gcc) (rest input)
         (list (%octets-form d) (%octets-form r) (%octets-form rs)
               (%octets-form ry) (%octets-form nm) (%raw-form raw)
               (%octets-form gcc)))))))

(defun realize-value (value)
  "Fresh Lisp value of an oracle context or record value."
  (cond ((stringp value) (copy-seq value))
        ((consp value)
         (case (first value)
           (:vector (map 'simple-vector #'realize-value (rest value)))
           (:ascii-repeat
            (destructuring-bind (text count) (rest value)
              (unless (and (stringp text) (= (length text) 1)
                           (typep count '(integer 1)))
                (error "Invalid ascii-repeat value."))
              (make-string count :initial-element (char text 0))))
           (t (error "Unknown oracle value form ~S" (first value)))))
        ((or (integerp value) (symbolp value)) value)
        (t (error "Unknown oracle value ~S" value))))

(defun vector-row (id)
  (or (find id (vector-rows) :key (lambda (row) (getf row :id)) :test #'string=)
      (error "Unknown vector row ~A" id)))

(defun row-adapter (id) (getf (vector-row id) :adapter))
(defun row-input (id) (realize-input (getf (vector-row id) :input)))
(defun row-context (id) (realize-value (getf (vector-row id) :context)))

(defun %realize-record (form)
  "(:record KIND (FIELD VALUE)...) -> (KIND FIELD VALUE ...)."
  (destructuring-bind (tag kind &rest fields) form
    (unless (and (eq tag :record) (member kind '(:claim :evidence :run)))
      (error "Invalid oracle record."))
    (cons kind (loop for (field value) in fields
                     append (list field (realize-value value))))))

(defun %realize-records (form)
  (unless (and (consp form) (eq (first form) :vector))
    (error "Invalid oracle record vector."))
  (mapcar #'%realize-record (rest form)))

(defun row-expected (id)
  "(:values :claims L :evidence L :runs L :identity P) or
(:bridge-error code field); fresh on every call."
  (let ((expect (getf (vector-row id) :expect)))
    (ecase (first expect)
      (:values
       (let ((plist (rest expect)))
         (list :values
               :claims (%realize-records (getf plist :claims))
               :evidence (%realize-records (getf plist :evidence))
               :runs (%realize-records (getf plist :runs))
               :identity (copy-list (getf plist :identity)))))
      (:condition
       (list :bridge-error (getf (rest expect) :code) (getf (rest expect) :field))))))

(defun set-expected-field (expected collection index field value)
  "X[row] + {COLLECTION[INDEX].FIELD <- VALUE}; returns EXPECTED."
  (let ((record (nth index (getf (rest expected) collection))))
    (unless (and record (member field (cdr record)))
      (error "Unknown expected field ~S ~S ~S" collection index field))
    (setf (getf (cdr record) field) value)
    expected))

(defun with-field (context field value)
  "C{:f <- v}: replaces the value of the FIELD entry of a fresh CONTEXT."
  (let ((entry (find field context :key (lambda (entry) (svref entry 0)))))
    (unless entry (error "Context has no ~S entry." field))
    (setf (svref entry 1) value)
    context))

(defun context-value (context field)
  (let ((entry (find field context
                     :key (lambda (entry)
                            (and (simple-vector-p entry) (plusp (length entry))
                                 (svref entry 0))))))
    (unless entry (error "Context has no ~S entry." field))
    (svref entry 1)))

;;; ------------------------------------------------------------------
;;; 4. Calling the bridge and the authoritative adapters (S-0036 5.6, 5.7)

(defparameter +bridge-codes+
  '(:invalid-context :missing-context-field :context-field-order
    :extra-context-field :invalid-context-field :context-size
    :run-id-mismatch :run-verdict-mismatch :internal-core-rejection)
  "Contract 4.1: the exact nine bridge condition codes.")

(defun %condition-result (condition)
  (typecase condition
    (reverse-tool-evidence:tool-evidence-error
     (list :bridge-error
           (reverse-tool-evidence:tool-evidence-error-code condition)
           (reverse-tool-evidence:tool-evidence-error-field condition)))
    (reverse-sbcl-trace:sbcl-trace-error
     (list :trace-error
           (reverse-sbcl-trace:sbcl-trace-error-code condition)
           (reverse-sbcl-trace:sbcl-trace-error-field condition)
           (reverse-sbcl-trace:sbcl-trace-error-octet-offset condition)))
    (reverse-binutils:binutils-adapter-error
     (list :binutils-error
           (reverse-binutils:binutils-adapter-error-code condition)
           (reverse-binutils:binutils-adapter-error-field condition)
           (reverse-binutils:binutils-adapter-error-line-index condition)
           (reverse-binutils:binutils-adapter-error-octet-offset condition)))
    (program-error (list :program-error))
    (t (list :other-error (type-of condition)))))

(defun %bridge-function (adapter)
  (ecase adapter
    (:sbcl-trace #'reverse-tool-evidence:map-sbcl-trace-evidence)
    (:binutils #'reverse-tool-evidence:map-binutils-evidence)))

(defun call-bridge-arguments (adapter arguments)
  "Result: (:values v...) or a condition result; every error is caught."
  (handler-case
      (cons :values (multiple-value-list
                     (apply (%bridge-function adapter) arguments)))
    (error (condition) (%condition-result condition))))

(defun call-bridge (adapter input context)
  (call-bridge-arguments adapter
                         (if (eq adapter :sbcl-trace)
                             (list input context)
                             (append input (list context)))))

(defun call-adapter-direct (adapter input context)
  "The public adapter called with INPUT and CONTEXT provenance: (:value
envelope) or a condition result."
  (flet ((field (name) (context-value context name)))
    (handler-case
        (list :value
              (ecase adapter
                (:sbcl-trace
                 (reverse-sbcl-trace:parse-sbcl-trace
                  input
                  :run-id (field :adapter-run-id)
                  :profile (field :profile)
                  :source-sha256 (field :source-sha256)
                  :implementation (field :implementation)
                  :implementation-version (field :implementation-version)
                  :machine (field :machine)
                  :software (field :software)
                  :compile-warnings-p (field :compile-warnings-p)
                  :compile-failure-p (field :compile-failure-p)))
                (:binutils
                 (apply #'reverse-binutils:analyze-binutils-bundle
                        (append input
                                (list :run-id (field :adapter-run-id)
                                      :source-id (field :source-id)
                                      :source-sha256 (field :source-sha256)
                                      :object-name (field :object-name)
                                      :object-sha256 (field :object-sha256)
                                      :optimization (field :optimization)
                                      :material-origin (field :material-origin)
                                      :toolchain-id (field :toolchain-id)))))))
      (error (condition) (%condition-result condition)))))

(defun values-result-p (result)
  (and (eq (first result) :values) (= (length result) 5)))

;;; ------------------------------------------------------------------
;;; 5. Records and type-sensitive comparison (S-0036 5.6)

(defparameter +record-readers+
  '((:claim reverse::claim-record-p
     (:id . reverse::claim-record-id)
     (:source-kind . reverse::claim-record-source-kind)
     (:source-id . reverse::claim-record-source-id)
     (:review-mode . reverse::claim-record-review-mode)
     (:scope . reverse::claim-record-scope)
     (:assumptions . reverse::claim-record-assumptions)
     (:statement . reverse::claim-record-statement)
     (:evidence-ids . reverse::claim-record-evidence-ids))
    (:evidence reverse::evidence-record-p
     (:id . reverse::evidence-record-id)
     (:source-kind . reverse::evidence-record-source-kind)
     (:source-id . reverse::evidence-record-source-id)
     (:review-mode . reverse::evidence-record-review-mode)
     (:scope . reverse::evidence-record-scope)
     (:assumptions . reverse::evidence-record-assumptions)
     (:claim-id . reverse::evidence-record-claim-id)
     (:kind . reverse::evidence-record-kind)
     (:execution . reverse::evidence-record-execution)
     (:verdict . reverse::evidence-record-verdict)
     (:detail . reverse::evidence-record-detail)
     (:artifact-refs . reverse::evidence-record-artifact-refs)
     (:test-id . reverse::evidence-record-test-id)
     (:verification-run-id . reverse::evidence-record-verification-run-id)
     (:proof-model . reverse::evidence-record-proof-model)
     (:proof-check-kind . reverse::evidence-record-proof-check-kind)
     (:assessment-stance . reverse::evidence-record-assessment-stance))
    (:run reverse::verification-run-record-p
     (:run-id . reverse::verification-run-record-run-id)
     (:exact-commit . reverse::verification-run-record-exact-commit)
     (:sbcl-version . reverse::verification-run-record-sbcl-version)
     (:platform . reverse::verification-run-record-platform)
     (:profile . reverse::verification-run-record-profile)
     (:fasl-cache-directory . reverse::verification-run-record-fasl-cache-directory)
     (:seed . reverse::verification-run-record-seed)
     (:input-version . reverse::verification-run-record-input-version)
     (:configuration-id . reverse::verification-run-record-configuration-id)
     (:metrics . reverse::verification-run-record-metrics)
     (:exit-code . reverse::verification-run-record-exit-code)
     (:failure-code . reverse::verification-run-record-failure-code)))
  "Constructor-order private readers of the three core record kinds.")

(defun record-kind (value)
  (loop for entry in +record-readers+
        when (funcall (second entry) value) return (first entry)))

(defun record-values (value)
  "Field values of a core record in constructor order."
  (let ((spec (assoc (record-kind value) +record-readers+)))
    (mapcar (lambda (entry) (funcall (cdr entry) value)) (cddr spec))))

(defun %octet-vector-p (value)
  (typep value '(simple-array (unsigned-byte 8) (*))))

(defun value= (expected actual)
  "Octet vectors exact simple octet arrays, strings simple strings, vectors
simple vectors, keywords/symbols EQ, integers EQL; lists elementwise."
  (cond ((%octet-vector-p expected)
         (and (%octet-vector-p actual)
              (= (length expected) (length actual))
              (every #'= expected actual)))
        ((stringp expected)
         (and (simple-string-p actual) (string= expected actual)))
        ((simple-vector-p expected)
         (and (simple-vector-p actual)
              (= (length expected) (length actual))
              (every #'value= expected actual)))
        ((consp expected)
         (and (consp actual)
              (loop for left = expected then (cdr left)
                    for right = actual then (cdr right)
                    while (and (consp left) (consp right))
                    always (value= (car left) (car right))
                    finally (return (and (atom left) (atom right)
                                         (value= left right))))))
        ((integerp expected) (eql expected actual))
        ((symbolp expected) (eq expected actual))
        (t nil)))

(defun record-matches-p (expected actual)
  "EXPECTED (KIND FIELD VALUE ...) in constructor order against a record."
  (destructuring-bind (kind &rest plist) expected
    (let ((spec (assoc kind +record-readers+)))
      (and spec
           (funcall (second spec) actual)
           (= (length (cddr spec)) (floor (length plist) 2))
           (loop for (field . reader) in (cddr spec)
                 for (expected-field expected-value) on plist by #'cddr
                 always (and (eq field expected-field)
                             (value= expected-value (funcall reader actual))))))))

(defun %records-match-p (expected actual)
  (and (simple-vector-p actual)
       (= (length actual) (length expected))
       (every #'record-matches-p expected (coerce actual 'list))))

;;; ------------------------------------------------------------------
;;; 6. Object graphs: sharing, freezing and marker counting (T10-T12, H4)

(defun %mutable-p (value)
  (or (consp value) (vectorp value) (record-kind value)))

(defun %push-children (value stack)
  (cond ((consp value) (list* (car value) (cdr value) stack))
        ((and (vectorp value) (not (stringp value))
              (not (typep value '(vector (unsigned-byte 8)))))
         (let ((result stack))
           (loop for index from (1- (length value)) downto 0
                 do (push (aref value index) result))
           result))
        ((and (not (vectorp value)) (record-kind value))
         (append (record-values value) stack))
        (t stack)))

(defun graph-objects (root)
  "(values table duplicate-p): the distinct mutable objects reachable from
ROOT in an EQ table, and whether some object is reachable twice."
  (let ((seen (make-hash-table :test #'eq)) (stack (list root)) (duplicate nil))
    (loop while stack
          do (let ((value (pop stack)))
               (when (%mutable-p value)
                 (if (gethash value seen)
                     (setq duplicate t)
                     (progn (setf (gethash value seen) t)
                            (setq stack (%push-children value stack)))))))
    (values seen duplicate)))

(defun %intersect-p (left right)
  (loop for key being the hash-keys of left
        thereis (gethash key right)))

(defun output-alias-p (outputs input context &optional other-outputs)
  "Section 5.3: OUTPUTS (claims evidence runs envelope).  True when a mutable
object of the bridge-built vectors is reached twice, is shared with the
envelope, the raw input, the context or OTHER-OUTPUTS, or when the envelope
shares with the raw input, the context or OTHER-OUTPUTS.  Sharing inside the
envelope is the adapter's own freshness rule."
  (destructuring-bind (claims evidence runs envelope) outputs
    (multiple-value-bind (bridge duplicate) (graph-objects (list claims evidence runs))
      (let ((adapter (graph-objects envelope))
            (inputs (graph-objects input))
            (contexts (graph-objects context))
            (others (and other-outputs (graph-objects other-outputs))))
        (or duplicate
            (%intersect-p bridge adapter)
            (%intersect-p bridge inputs) (%intersect-p bridge contexts)
            (%intersect-p adapter inputs) (%intersect-p adapter contexts)
            (and others
                 (or (%intersect-p bridge others) (%intersect-p adapter others))))))))

(defun %freeze-list (value)
  (let ((items '()) (tail value))
    (loop while (consp tail)
          do (push (%freeze (car tail)) items)
             (setq tail (cdr tail)))
    (list :list (nreverse items) (%freeze tail))))

(defun %freeze (value)
  "Type-tagged structural copy comparable with EQUAL; nesting depth only."
  (cond ((stringp value)
         (list :string (simple-string-p value) (copy-seq value)))
        ((typep value '(vector (unsigned-byte 8)))
         (list :octets (%octet-vector-p value) (coerce value 'list)))
        ((vectorp value)
         (list :vector (simple-vector-p value) (map 'list #'%freeze value)))
        ((consp value) (%freeze-list value))
        ((record-kind value)
         (list :record (record-kind value) (mapcar #'%freeze (record-values value))))
        (t value)))

(defun %marker-count (root marker)
  "Occurrences of MARKER (a character or an uninterned symbol) on every
path from ROOT; cycles are bounded by a step budget."
  (let ((stack (list root)) (count 0) (steps 0))
    (loop while stack
          do (let ((value (pop stack)))
               (when (> (incf steps) 50000000)
                 (return-from %marker-count -1))
               (cond ((eq value marker) (incf count))
                     ((stringp value)
                      (when (characterp marker)
                        (incf count (count marker value))))
                     (t (setq stack (%push-children value stack))))))
    count))

;;; ------------------------------------------------------------------
;;; 7. Case specifications and the case-diff descriptor (S-0036 5.6, 7)

(defun make-spec (id adapter input context expected)
  "INPUT, CONTEXT and EXPECTED are thunks; each call realizes fresh values."
  (list :id id :adapter adapter :input input :context context :expected expected))

(defun spec-id (spec) (getf spec :id))
(defun spec-adapter (spec) (getf spec :adapter))
(defun spec-input (spec) (funcall (getf spec :input)))
(defun spec-context (spec) (funcall (getf spec :context)))
(defun spec-expected (spec) (funcall (getf spec :expected)))

(defun case-label (id descriptor)
  (format nil "CASE ~A DIFF ~A" id descriptor))

(defun %tokens-string (tokens)
  (if tokens
      (format nil "~{~A~^,~}" (sort (copy-list tokens) #'string<))
      "none"))

(defun %identity-violated-p (identity outputs input context)
  (unless (equal identity '(:input-output-shared nil
                            :all-mutable-output-paths-distinct t))
    (error "Unknown identity expectation ~S" identity))
  (output-alias-p outputs input context))

(defun values-descriptor (expected actual adapter input context)
  "Tokens claims, evidence, runs, envelope and alias of a values case."
  (let ((outputs (rest actual)) (tokens '()))
    (destructuring-bind (claims evidence runs envelope) outputs
      (flet ((add (token) (pushnew token tokens :test #'string=)))
        (unless (%records-match-p (getf (rest expected) :claims) claims)
          (add "claims"))
        (unless (%records-match-p (getf (rest expected) :evidence) evidence)
          (add "evidence"))
        (unless (%records-match-p (getf (rest expected) :runs) runs)
          (add "runs"))
        (let ((direct (call-adapter-direct adapter input context)))
          (unless (and (eq (first direct) :value) (value= (second direct) envelope))
            (add "envelope")))
        (when (%identity-violated-p (getf (rest expected) :identity)
                                    outputs input context)
          (add "alias"))))
    (%tokens-string tokens)))

(defun case-descriptor (expected actual adapter input context)
  "EXPECTED: (:values ...) or a condition result; ACTUAL: a call result."
  (ecase (first expected)
    (:values
     (if (values-result-p actual)
         (values-descriptor expected actual adapter input context)
         "condition"))
    ((:bridge-error :trace-error :binutils-error :program-error :other-error
      :direct-value)
     (if (equal expected actual) "none" "condition"))))

(defun %resolve-expected (spec)
  "Expected result of SPEC.  (:ad CODE FIELD) is the S-0036 5.7 expectation:
the condition of the direct public adapter call on fresh copies of the same
raw input and context provenance, which must carry CODE and FIELD.
(:ad-and EXPECTED CODE FIELD) additionally requires that direct condition
while the bridge result must be EXPECTED (TE-LISP-03/04)."
  (let ((expected (spec-expected spec)))
    (flet ((direct ()
             (call-adapter-direct (spec-adapter spec) (spec-input spec)
                                  (spec-context spec)))
           (adapter-condition-p (result code field)
             (and (member (first result) '(:trace-error :binutils-error))
                  (eq (second result) code) (eq (third result) field))))
      (case (first expected)
        (:ad
         (destructuring-bind (code field) (rest expected)
           (let ((result (direct)))
             (if (adapter-condition-p result code field)
                 result
                 (list :direct-value)))))
        (:ad-and
         (destructuring-bind (inner code field) (rest expected)
           (if (adapter-condition-p (direct) code field)
               inner
               (list :direct-value))))
        (t expected)))))

(defun spec-descriptor (spec)
  "Realizes SPEC, calls the bridge and returns the case-diff descriptor."
  (let* ((adapter (spec-adapter spec))
         (input (spec-input spec))
         (context (spec-context spec))
         (expected (%resolve-expected spec))
         (actual (call-bridge adapter input context)))
    (case-descriptor expected actual adapter input context)))

;;; Owner case specifications (S-0036 7)

(defun %ct () (row-context "trace-e01"))
(defun %cb () (row-context "bin-all-pass"))
(defun %cb1 () (row-context "bin-c01-fail"))
(defun %rt () (realize-input "E01"))
(defun %rb () (realize-input "all-pass"))
(defun %rb1 () (realize-input "c01-fail"))
(defun %rb12 () (realize-input "c12-fail"))

(defun %e (code field)
  (lambda () (list :bridge-error code field)))

(defun %ad (code field)
  (lambda () (list :ad code field)))

(defun %surrogate ()
  (string (code-char #xD800)))

(defun %owner (id adapter input context expected)
  (make-spec (concatenate 'string "owner/" id) adapter input context expected))

(defun %trace-owner (id context expected)
  (%owner id :sbcl-trace #'%rt context expected))

(defun %ct-with (&rest pairs)
  (lambda ()
    (let ((context (%ct)))
      (loop for (field value) on pairs by #'cddr
            do (with-field context field (if (stringp value) (copy-seq value) value)))
      context)))

(defun %cb-with (&rest pairs)
  (lambda ()
    (let ((context (%cb)))
      (loop for (field value) on pairs by #'cddr
            do (with-field context field (if (stringp value) (copy-seq value) value)))
      context)))

(defun %x-with (row &rest changes)
  "X[ROW] + CHANGES, each (COLLECTION INDEX FIELD VALUE-THUNK)."
  (lambda ()
    (let ((expected (row-expected row)))
      (dolist (change changes expected)
        (destructuring-bind (collection index field value) change
          (set-expected-field expected collection index field
                              (funcall value)))))))

(defun a-specs ()
  "S-0036 7.1 A01-A05: argument lists built at run time, called by APPLY.
Each spec's INPUT thunk returns the argument list; CONTEXT is unused."
  (let ((pe (lambda () (list :program-error)))
        (none (lambda () nil)))
    (list
     (%owner "A01" :sbcl-trace (lambda () (list (%rt))) none pe)
     (%owner "A02" :sbcl-trace (lambda () (list (%rt) (%ct) (%ct))) none pe)
     (%owner "A03" :sbcl-trace
             (lambda ()
               (let ((direct (call-adapter-direct :sbcl-trace (%rt) (%ct))))
                 (unless (eq (first direct) :value)
                   (error "A03: the direct adapter call gave no envelope."))
                 (list (%rt) (%ct) (second direct))))
             none pe)
     (%owner "A04" :binutils (lambda () (%rb)) none pe)
     (%owner "A05" :binutils (lambda () (append (%rb) (list (%cb) (%cb)))) none pe))))

(defun k2-specs ()
  "S-0036 7.2 K2-01..K2-13."
  (list
   (%trace-owner "K2-01" (lambda () (coerce (%ct) 'list))
                 (%e :invalid-context nil))
   (%trace-owner "K2-02"
                 (lambda ()
                   (let ((context (%ct)))
                     (make-array (length context) :adjustable t
                                                  :fill-pointer (length context)
                                                  :initial-contents context)))
                 (%e :invalid-context nil))
   (%trace-owner "K2-03"
                 (lambda ()
                   (let ((context (%ct)))
                     (setf (svref context 5) (list :test-id (copy-seq "e01-parse-test")))
                     context))
                 (%e :invalid-context nil))
   (%trace-owner "K2-04"
                 (lambda ()
                   (let ((context (%ct)))
                     (setf (svref context 7)
                           (vector :scope (copy-seq "tool evidence") :extra))
                     context))
                 (%e :invalid-context nil))
   (%trace-owner "K2-05"
                 (lambda ()
                   (let ((context (%ct)))
                     (setf (svref (svref context 3) 0) (copy-seq "anomaly-claim-id"))
                     context))
                 (%e :invalid-context nil))
   (%trace-owner "K2-06" (lambda () (subseq (%ct) 0 10))
                 (%e :missing-context-field :adapter-run-id))
   (%trace-owner "K2-07"
                 (lambda ()
                   (let ((context (%ct)))
                     (setf (svref (svref context 12) 0) :commit)
                     context))
                 (%e :context-field-order :exact-commit))
   (%trace-owner "K2-08"
                 (lambda ()
                   (let ((context (subseq (%ct) 0 20)))
                     (setf (svref (svref context 4) 0) :anomaly-evidence)
                     context))
                 (%e :context-field-order :anomaly-evidence-id))
   (%trace-owner "K2-09"
                 (lambda ()
                   (concatenate 'simple-vector (%ct)
                                (list (vector (copy-seq "x") 1))))
                 (%e :extra-context-field nil))
   (%trace-owner "K2-10"
                 (lambda ()
                   (concatenate 'simple-vector (%ct) (list (list :x 1))))
                 (%e :extra-context-field nil))
   (%owner "K2-11" :binutils #'%rb (lambda () (subseq (%cb) 0 21))
           (%e :missing-context-field :source-id))
   (%trace-owner "K2-12"
                 (lambda ()
                   (let ((context (%ct)))
                     (with-field context :format (copy-seq "bad"))
                     (setf (svref (svref context 30) 0) :reserve)
                     context))
                 (%e :context-field-order :reserved))
   (%owner "K2-13" :binutils #'%rb #'%ct
           (%e :context-field-order :test-id))))

(defun k3-specs ()
  "S-0036 7.3 K3-01..K3-28 and 7.4 TE-LISP-01..04."
  (let ((ab (lambda () (vector (copy-seq "a") (copy-seq "b")))))
    (list
     (%trace-owner "K3-01" (%ct-with :format "reverse-sbcl-trace/1")
                   (%e :invalid-context-field :format))
     (%trace-owner "K3-02" (%ct-with :claim-id "")
                   (%e :invalid-context-field :claim-id))
     (%trace-owner "K3-03" (%ct-with :anomaly-claim-id "e01-parse-claim")
                   (%e :invalid-context-field :anomaly-claim-id))
     (%trace-owner "K3-04" (%ct-with :test-id "e01-parse-evidence")
                   (%e :invalid-context-field :test-id))
     (%trace-owner "K3-05" (%ct-with :review-mode :team)
                   (%e :invalid-context-field :review-mode))
     (%trace-owner "K3-06"
                   (lambda () (with-field (%ct) :assumptions (vector)))
                   (%e :invalid-context-field :assumptions))
     (%trace-owner "K3-07"
                   (lambda () (with-field (%ct) :assumptions (funcall ab)))
                   (%x-with "trace-e01"
                            (list :claims 0 :assumptions ab)
                            (list :claims 1 :assumptions ab)
                            (list :evidence 0 :assumptions ab)
                            (list :evidence 1 :assumptions ab)))
     (%trace-owner "K3-08"
                   (lambda () (with-field (%ct) :artifact-refs (vector (copy-seq "a/x"))))
                   (%e :invalid-context-field :artifact-refs))
     (%trace-owner "K3-09"
                   (lambda ()
                     (with-field (%ct) :artifact-refs
                                 (vector (copy-seq "a/x") (copy-seq "a/x"))))
                   (%e :invalid-context-field :artifact-refs))
     (%trace-owner "K3-10"
                   (lambda ()
                     (with-field (%ct) :artifact-refs
                                 (vector (copy-seq "/abs") (copy-seq "a/y"))))
                   (%e :invalid-context-field :artifact-refs))
     (%trace-owner "K3-11" (%ct-with :adapter-run-id "e01-parse-claim")
                   (%e :invalid-context-field :adapter-run-id))
     (%trace-owner "K3-12" (%ct-with :verification-run-id "e01-parse-test")
                   (%e :invalid-context-field :verification-run-id))
     (%trace-owner "K3-13"
                   (lambda ()
                     (with-field (%ct) :exact-commit (make-string 40 :initial-element #\A)))
                   (%e :invalid-context-field :exact-commit))
     (%trace-owner "K3-14" (%ct-with :fasl-cache-directory "build//")
                   (%e :invalid-context-field :fasl-cache-directory))
     (%trace-owner "K3-15" (%ct-with :seed "1")
                   (%e :invalid-context-field :seed))
     (%trace-owner "K3-16" (%ct-with :seed 7)
                   (%x-with "trace-e01" (list :runs 0 :seed (lambda () 7))))
     (%trace-owner "K3-17" (%ct-with :metrics nil)
                   (%e :invalid-context-field :metrics))
     (%trace-owner "K3-18" (%ct-with :exit-code 1)
                   (%e :invalid-context-field :exit-code))
     (%trace-owner "K3-19" (%ct-with :failure-code :binutils-inconsistent)
                   (%e :invalid-context-field :failure-code))
     (%trace-owner "K3-20"
                   (lambda ()
                     (let ((context (%ct)))
                       (with-field context :source-sha256
                                   (string-upcase (context-value context :source-sha256)))))
                   (%e :invalid-context-field :source-sha256))
     (%trace-owner "K3-21" (%ct-with :implementation :sbcl)
                   (%e :invalid-context-field :implementation))
     (%trace-owner "K3-22" (%ct-with :compile-warnings-p 0)
                   (%e :invalid-context-field :compile-warnings-p))
     (%trace-owner "K3-23" (%ct-with :reserved nil)
                   (%e :invalid-context-field :reserved))
     (%owner "K3-24" :binutils #'%rb (%cb-with :optimization :o1)
             (%e :invalid-context-field :optimization))
     (%owner "K3-25" :binutils #'%rb
             (lambda ()
               (with-field (%cb) :object-sha256 (make-string 63 :initial-element #\1)))
             (%e :invalid-context-field :object-sha256))
     (%trace-owner "K3-26" (%ct-with :profile :measurement)
                   (%x-with "trace-e01"
                            (list :runs 0 :profile (lambda () :measurement))))
     (%trace-owner "K3-27" (%ct-with :implementation-version "")
                   (%ad :unsupported-producer :implementation-version))
     (%trace-owner "K3-28" (%ct-with :implementation "CCL")
                   (%ad :unsupported-producer :implementation))
     (%trace-owner "TE-LISP-01"
                   (lambda () (with-field (%ct) :implementation (%surrogate)))
                   (%e :invalid-context-field :implementation))
     (%trace-owner "TE-LISP-02"
                   (lambda ()
                     (let* ((context (row-context "context-total-1048577"))
                            (assumptions (context-value context :assumptions)))
                       (with-field context :assumptions
                                   (concatenate 'simple-vector assumptions
                                                (list (make-string 64 :initial-element #\x))))
                       (with-field context :sbcl-version
                                   (concatenate 'string "SBCL 2.6.3" (%surrogate)))))
                   (%e :invalid-context-field :sbcl-version))
     (%owner "TE-LISP-03" :binutils #'%rb (%cb-with :material-origin :third-party)
             (lambda ()
               (list :ad-and (list :bridge-error :invalid-context-field :material-origin)
                     :unsupported-provenance :material-origin)))
     (%owner "TE-LISP-04" :binutils #'%rb (%cb-with :toolchain-id "other")
             (lambda ()
               (list :ad-and (list :bridge-error :invalid-context-field :toolchain-id)
                     :unsupported-provenance :toolchain-id))))))

(defun k45-specs ()
  "S-0036 7.5 K45-01..K45-05."
  (let ((abc (lambda () (copy-seq "abc"))))
    (list
     (%owner "K45-01" :sbcl-trace abc (%ct-with :verification-run-id "other-run")
             (%e :run-id-mismatch :verification-run-id))
     (%owner "K45-02" :sbcl-trace abc (%ct-with :scope "")
             (%e :invalid-context-field :scope))
     (%owner "K45-03" :sbcl-trace abc #'%ct
             (%ad :invalid-octets nil))
     (%owner "K45-04" :binutils (lambda () (cons nil (rest (%rb)))) #'%cb
             (%ad :invalid-argument :disassembly))
     (%trace-owner "K45-05"
                   (%ct-with :adapter-run-id "s2-other" :verification-run-id "s2-other")
                   (%x-with "trace-e01"
                            (list :runs 0 :run-id (lambda () (copy-seq "s2-other")))
                            (list :evidence 0 :verification-run-id
                                  (lambda () (copy-seq "s2-other"))))))))

(defun k6-specs ()
  "S-0036 7.6 K6-01..K6-05 and MAP-01."
  (flet ((cb1-with (&rest pairs)
           (lambda ()
             (let ((context (%cb1)))
               (loop for (field value) on pairs by #'cddr
                     do (with-field context field value))
               context))))
    (list
     (%owner "K6-01" :binutils #'%rb
             (%cb-with :exit-code 1 :failure-code :binutils-inconsistent)
             (%e :run-verdict-mismatch :exit-code))
     (%owner "K6-02" :binutils #'%rb (%cb-with :failure-code :binutils-inconsistent)
             (%e :run-verdict-mismatch :failure-code))
     (%owner "K6-03" :binutils #'%rb1
             (cb1-with :exit-code 0 :failure-code :not-applicable)
             (%e :run-verdict-mismatch :exit-code))
     (%owner "K6-04" :binutils #'%rb1 (cb1-with :failure-code :not-applicable)
             (%e :run-verdict-mismatch :failure-code))
     (%owner "K6-05" :binutils #'%rb (%cb-with :exit-code 2)
             (%e :invalid-context-field :exit-code))
     (%owner "MAP-01" :binutils #'%rb12
             (lambda ()
               (let ((context (%cb)))
                 (with-field context :claim-id (copy-seq "c12-fail-claim"))
                 (with-field context :evidence-id (copy-seq "c12-fail-evidence"))
                 (with-field context :test-id (copy-seq "c12-fail-test"))
                 (with-field context :artifact-refs
                             (vector (copy-seq "evidence/c12-fail.bundle")
                                     (copy-seq "evidence/c12-fail.envelope")))))
             (%x-with "bin-all-pass"
                      (list :claims 0 :id (lambda () (copy-seq "c12-fail-claim")))
                      (list :claims 0 :evidence-ids
                            (lambda () (vector (copy-seq "c12-fail-evidence"))))
                      (list :evidence 0 :id (lambda () (copy-seq "c12-fail-evidence")))
                      (list :evidence 0 :claim-id (lambda () (copy-seq "c12-fail-claim")))
                      (list :evidence 0 :verdict (lambda () :supported))
                      (list :evidence 0 :detail
                            (lambda ()
                              (copy-seq "format=reverse-binutils-cross-check/1;status=consistent;failed-gates=0;findings=0")))
                      (list :evidence 0 :artifact-refs
                            (lambda ()
                              (vector (copy-seq "evidence/c12-fail.bundle")
                                      (copy-seq "evidence/c12-fail.envelope"))))
                      (list :evidence 0 :test-id (lambda () (copy-seq "c12-fail-test")))
                      (list :runs 0 :exit-code (lambda () 0))
                      (list :runs 0 :failure-code (lambda () :not-applicable)))))))

(defun vector-row-specs ()
  "T04: the 24 -r4 rows in oracle order."
  (mapcar (lambda (row)
            (let ((id (getf row :id)))
              (make-spec (concatenate 'string "vector/" id) (getf row :adapter)
                         (lambda () (row-input id))
                         (lambda () (row-context id))
                         (lambda () (row-expected id)))))
          (vector-rows)))

(defun %spec-named (specs id)
  (or (find id specs :key #'spec-id :test #'string=)
      (error "Unknown case ~A" id)))

(defun green-specs ()
  "S-0036 7.7: the twelve values rows and the five GREEN owner cases."
  (append (remove-if-not (lambda (spec) (eq (first (spec-expected spec)) :values))
                         (vector-row-specs))
          (list (%spec-named (k3-specs) "owner/K3-07")
                (%spec-named (k3-specs) "owner/K3-16")
                (%spec-named (k3-specs) "owner/K3-26")
                (%spec-named (k45-specs) "owner/K45-05")
                (%spec-named (k6-specs) "owner/MAP-01"))))

;;; ------------------------------------------------------------------
;;; 8. Property descriptors of the GREEN cases (T09-T13)

(defun %realized (spec)
  "(values adapter input context expected actual) of one fresh call."
  (let* ((adapter (spec-adapter spec))
         (input (spec-input spec))
         (context (spec-context spec))
         (expected (spec-expected spec)))
    (values adapter input context expected (call-bridge adapter input context))))

(defun %signals-error-p (thunk)
  (handler-case (progn (funcall thunk) nil)
    (error () t)))

(defun %expected-labels (adapter expected)
  "Section 3.7 labels derived from the expected oracle verdicts."
  (let ((evidence (getf (rest expected) :evidence)))
    (flet ((verdict (index) (getf (cdr (nth index evidence)) :verdict)))
      (if (eq adapter :sbcl-trace)
          (list :tested (if (eq (verdict 1) :supported) :observed :contradicted))
          (list (if (eq (verdict 0) :supported) :tested :contradicted))))))

(defun %core-reachable-p (adapter expected outputs review-mode)
  "S-0036 7.7 for one GREEN result; any core error is a failure."
  (handler-case
      (destructuring-bind (claims evidence runs envelope) outputs
        (declare (ignore envelope))
        (and
         (every (lambda (record)
                  (multiple-value-bind (valid diagnostics)
                      (reverse:validate-evidence-record record)
                    (and (eq valid t) (simple-vector-p diagnostics)
                         (zerop (length diagnostics)))))
                evidence)
         (every (lambda (claim label)
                  (eq (reverse::classification-record-display-label
                       (reverse:classify-claim claim evidence runs))
                      label))
                claims (%expected-labels adapter expected))
         (let ((header (reverse::make-report-header
                        :id (copy-seq "tool-evidence-report")
                        :source-kind :tool
                        :source-id (copy-seq "reverse-tool-evidence-tests")
                        :review-mode review-mode
                        :scope (copy-seq "tool evidence report")
                        :assumptions :not-applicable
                        :title (copy-seq "Tool evidence report"))))
           (and (eq (reverse::validate-report-header header) t)
                (progn (reverse:build-report-model header claims evidence runs) t)))
         (if (eq adapter :sbcl-trace)
             (let ((parse (svref evidence 0)) (anomaly (svref evidence 1)))
               (and (let ((comparison (reverse:compare-observations (vector anomaly)
                                                                    (vector))))
                      (and (simple-vector-p comparison) (= (length comparison) 1)))
                    (= (reverse::test-results-summary-record-total-count
                        (reverse:summarize-test-results (vector parse) runs))
                       1)
                    (%signals-error-p
                     (lambda () (reverse:compare-observations (vector parse) (vector))))
                    (%signals-error-p
                     (lambda () (reverse:summarize-test-results (vector anomaly) runs)))))
             (let* ((record (svref evidence 0))
                    (summary (reverse:summarize-test-results (vector record) runs))
                    (supported (eq (first (%expected-labels adapter expected)) :tested)))
               (and (= (reverse::test-results-summary-record-total-count summary) 1)
                    (= (reverse::test-results-summary-record-supported-count summary)
                       (if supported 1 0))
                    (= (reverse::test-results-summary-record-contradicted-count summary)
                       (if supported 0 1))
                    (%signals-error-p
                     (lambda () (reverse:compare-observations (vector record)
                                                              (vector)))))))))
    (error () nil)))

(defun core-descriptor (spec)
  "T09: core, condition or none."
  (multiple-value-bind (adapter input context expected actual) (%realized spec)
    (declare (ignore input))
    (cond ((not (values-result-p actual)) "condition")
          ((%core-reachable-p adapter expected (rest actual)
                              (context-value context :review-mode))
           "none")
          (t "core"))))

(defun input-descriptor (spec)
  "T10: input when the call changed the raw input or the context."
  (let* ((input (spec-input spec))
         (context (spec-context spec))
         (input-before (%freeze input))
         (context-before (%freeze context)))
    (call-bridge (spec-adapter spec) input context)
    (if (and (equal input-before (%freeze input))
             (equal context-before (%freeze context)))
        "none"
        "input")))

(defun uniqueness-descriptor (spec)
  "T11: within one result, against input/context and across two calls."
  (let* ((adapter (spec-adapter spec))
         (input (spec-input spec))
         (context (spec-context spec))
         (first-call (call-bridge adapter input context))
         (second-call (call-bridge adapter input context)))
    (cond ((not (and (values-result-p first-call) (values-result-p second-call)))
           "condition")
          ((or (output-alias-p (rest first-call) input context (rest second-call))
               (output-alias-p (rest second-call) input context))
           "alias")
          (t "none"))))

(defun %unused-base-characters (roots)
  "Base characters (codes 1-127) occurring in no string reachable from ROOTS,
in ascending code order; they serve as mutation markers."
  (let ((used (make-array 128 :element-type 'bit :initial-element 0)))
    (dolist (root roots)
      (loop for object being the hash-keys of (graph-objects root)
            when (stringp object)
              do (loop for character across object
                       for code = (char-code character)
                       when (< code 128) do (setf (bit used code) 1))))
    (loop for code from 1 below 128
          when (zerop (bit used code)) collect (code-char code))))

(defun %mutation-targets (outputs markers)
  "(marker . mutator) pairs on distinct output positions; string positions
take the next unused base character of MARKERS, vector positions an
uninterned symbol."
  (destructuring-bind (claims evidence runs envelope) outputs
    (let ((targets '()))
      (labels ((string-target (string)
                 (when (and (stringp string) (plusp (length string)))
                   (let ((marker (or (pop markers)
                                     (error "No unused marker character."))))
                     (push (cons marker (lambda () (setf (char string 0) marker)))
                           targets))))
               (vector-target (vector index)
                 (when (and (simple-vector-p vector) (> (length vector) index))
                   (let ((marker (make-symbol "MUTATION-MARKER")))
                     (push (cons marker (lambda () (setf (svref vector index) marker)))
                           targets)))))
        (let ((claim (svref claims 0))
              (first-evidence (svref evidence 0))
              (last-evidence (svref evidence (1- (length evidence))))
              (run (svref runs 0)))
          (string-target (reverse::claim-record-statement claim))
          (string-target (reverse::claim-record-scope claim))
          (string-target (reverse::evidence-record-detail first-evidence))
          (string-target (reverse::evidence-record-scope last-evidence))
          (string-target (reverse::verification-run-record-run-id run))
          (string-target (getf envelope :format))
          (vector-target (reverse::claim-record-evidence-ids claim) 0)
          (vector-target (reverse::evidence-record-artifact-refs first-evidence) 0)
          (vector-target (reverse::evidence-record-artifact-refs last-evidence) 1)
          (vector-target (reverse::claim-record-assumptions claim) 0)))
      (nreverse targets))))

(defun mutation-descriptor (spec)
  "T12: each mutated position is visible exactly once in the result and
nowhere in the input, the context or the next call; the next call equals the
first result as it was before the mutations."
  (let* ((adapter (spec-adapter spec))
         (input (spec-input spec))
         (context (spec-context spec))
         (first-call (call-bridge adapter input context)))
    (if (not (values-result-p first-call))
        "condition"
        (let* ((outputs (rest first-call))
               (before (%freeze outputs))
               (input-before (%freeze input))
               (context-before (%freeze context))
               (targets (%mutation-targets
                         outputs (%unused-base-characters
                                  (list outputs input context)))))
          (dolist (target targets) (funcall (cdr target)))
          (let ((second-call (call-bridge adapter input context)))
            (if (and (values-result-p second-call)
                     (every (lambda (target)
                              (let ((marker (car target)))
                                (and (= (%marker-count outputs marker) 1)
                                     (= (%marker-count input marker) 0)
                                     (= (%marker-count context marker) 0)
                                     (= (%marker-count (rest second-call) marker) 0))))
                            targets)
                     (equal before (%freeze (rest second-call)))
                     (equal input-before (%freeze input))
                     (equal context-before (%freeze context)))
                "none"
                "alias"))))))

(defun %anomaly-count (anomalies code)
  (count code anomalies :key (lambda (anomaly) (getf anomaly :code))))

(defun %expected-details (adapter envelope)
  "Section 5 details recomputed from the envelope by the test's own rule."
  (if (eq adapter :sbcl-trace)
      (let ((anomalies (getf envelope :anomalies)))
        (list (format nil "format=reverse-sbcl-trace/1;parse=supported;trace-octets=~D;trace-sha256=~A"
                      (getf envelope :trace-octets) (getf envelope :trace-sha256))
              (format nil "format=reverse-sbcl-trace/1;structure=~A;anomalies=~D;leading-text=~D;empty-page=~D;unknown-section=~D;component-name-not-available=~D;ungrouped-page=~D;missing-final-newline=~D"
                      (if (zerop (length anomalies)) "complete" "irregular")
                      (length anomalies)
                      (%anomaly-count anomalies :leading-text)
                      (%anomaly-count anomalies :empty-page)
                      (%anomaly-count anomalies :unknown-section)
                      (%anomaly-count anomalies :component-name-not-available)
                      (%anomaly-count anomalies :ungrouped-page)
                      (%anomaly-count anomalies :missing-final-newline))))
      (list (format nil "format=reverse-binutils-cross-check/1;status=~A;failed-gates=~D;findings=~D"
                    (if (eq (getf envelope :status) :consistent) "consistent" "inconsistent")
                    (count-if (lambda (check)
                                (and (eq (getf check :role) :gate)
                                     (eq (getf check :status) :fail)))
                              (getf envelope :checks))
                    (length (getf envelope :findings))))))

(defun authority-descriptor (spec)
  "T13: envelope when the fourth value is not structurally equal to a fresh
direct adapter call; evidence when a detail disagrees with the envelope."
  (multiple-value-bind (adapter input context expected actual) (%realized spec)
    (declare (ignore expected))
    (if (not (values-result-p actual))
        "condition"
        (destructuring-bind (claims evidence runs envelope) (rest actual)
          (declare (ignore claims runs))
          (let ((direct (call-adapter-direct adapter input context))
                (tokens '()))
            (unless (and (eq (first direct) :value) (value= (second direct) envelope))
              (push "envelope" tokens))
            (unless (and (simple-vector-p evidence)
                         (every #'reverse::evidence-record-p evidence)
                         (equal (map 'list #'reverse::evidence-record-detail evidence)
                                (%expected-details adapter envelope)))
              (push "evidence" tokens))
            (%tokens-string tokens))))))

;;; ------------------------------------------------------------------
;;; 9. Acceptance map (T01-T16, H1)

(defvar *acceptance-log* '())

(defun note-acceptance (id test-name)
  (push (cons id (string test-name)) *acceptance-log*)
  t)

(defparameter +acceptance-map+
  '((:T01 . "EXPORT-SURFACE-EXACT")
    (:T02 . "PUBLIC-CALL-ARITY-A-CASES")
    (:T03 . "CONDITION-SURFACE-AND-CODE-INVENTORY")
    (:T04 . "VECTOR-ROWS-24-EXACT")
    (:T05 . "CONTEXT-SHAPE-K2-CASES")
    (:T06 . "CONTEXT-DOMAIN-K3-CASES")
    (:T07 . "RUN-BINDING-AND-ADAPTER-AUTHORITY")
    (:T08 . "BINUTILS-K6-AND-DETAIL")
    (:T09 . "CORE-REACHABILITY-SECTION-7")
    (:T10 . "INPUTS-AND-CONTEXT-UNCHANGED")
    (:T11 . "ALL-MUTABLE-OUTPUT-OBJECTS-ARE-UNIQUE")
    (:T12 . "RETURNED-OBJECT-MUTATION-IS-ISOLATED")
    (:T13 . "ENVELOPE-IS-AUTHORITATIVE-ADAPTER-RETURN")
    (:T14 . "PRODUCTION-SOURCE-OBEYS-STATIC-BOUNDARY")
    (:T15 . "ORACLE-BINDS-REPO-CONTRACTS"))
  "S-0036 6: the exact (ID . test) pairs that T16 requires executed.")

(defun acceptance-map-violations (&optional (map +acceptance-map+)
                                            (log *acceptance-log*))
  (let ((violations '()) (seen '()))
    (dolist (entry log)
      (cond ((member entry seen :test #'equal)
             (push :duplicate-log violations))
            ((not (assoc (car entry) map))
             (push :unmapped-id violations))
            ((not (member entry map :test #'equal))
             (push :unmapped-pair violations)))
      (push entry seen))
    (dolist (entry map)
      (unless (member entry log :test #'equal)
        (push :not-executed violations)))
    (remove-duplicates (nreverse violations) :from-end t)))

;;; ------------------------------------------------------------------
;;; 10. Non-interning tokenizer (S-0036 3.10 and 5.5; S-0034 3.6, 5.6)

(defun %octets-text (octets start end)
  (let ((result (make-string (- end start))))
    (loop for index from start below end
          do (setf (char result (- index start)) (code-char (aref octets index))))
    result))

(defun %whitespace-octet-p (octet)
  (member octet '(9 10 12 13 32)))

(defun %lex (octets mode)
  "Tokens of OCTETS without the Lisp reader.  MODE :production or :data.
Tokens: (:open) (:close) (:quote) (:string . text) (:atom . text)
(:uninterned . text).  Returns (values tokens violation-kinds)."
  (let ((tokens '()) (violations '()) (index 0) (length (length octets))
        (atom-start nil))
    (labels ((violation (kind) (pushnew kind violations))
             (finish-atom ()
               (when atom-start
                 (push (cons :atom (%octets-text octets atom-start index)) tokens)
                 (setq atom-start nil))))
      (loop while (< index length)
            do (let ((octet (aref octets index)))
                 (cond
                   ((= octet 59)          ; ; comment to end of line
                    (finish-atom)
                    (loop while (and (< index length) (/= (aref octets index) 10))
                          do (incf index)))
                   ((= octet 34)          ; " string
                    (finish-atom)
                    (let ((chars '()) (closed nil))
                      (incf index)
                      (loop while (< index length)
                            do (let ((next (aref octets index)))
                                 (cond ((= next 92)
                                        (let ((escaped (and (< (1+ index) length)
                                                            (aref octets (1+ index)))))
                                          (unless escaped (violation :unreadable))
                                          (when (and (eq mode :data)
                                                     (not (member escaped '(34 92))))
                                            (violation :string-escape))
                                          (when escaped (push escaped chars))
                                          (incf index 2)))
                                       ((= next 34)
                                        (setq closed t)
                                        (incf index)
                                        (return))
                                       (t (push next chars) (incf index)))))
                      (unless closed (violation :unreadable))
                      (let ((text (coerce (nreverse chars) 'vector)))
                        (push (cons :string (%octets-text text 0 (length text)))
                              tokens))))
                   ((= octet 40) (finish-atom) (push (list :open) tokens) (incf index))
                   ((= octet 41) (finish-atom) (push (list :close) tokens) (incf index))
                   ((= octet 39) (finish-atom) (push (list :quote) tokens) (incf index))
                   ((%whitespace-octet-p octet) (finish-atom) (incf index))
                   ((or (= octet 96) (= octet 44)) ; ` and ,
                    (finish-atom)
                    (when (eq mode :data) (violation :reader-dispatch))
                    (incf index))
                   ((or (= octet 124) (= octet 92)) ; | and \
                    (finish-atom)
                    (violation :escaped-token)
                    (incf index))
                   ((= octet 35)          ; #
                    (finish-atom)
                    (if (and (eq mode :data) (< (1+ index) length)
                             (= (aref octets (1+ index)) 58))
                        (let ((start (+ index 2)))
                          (setq index start)
                          (loop while (and (< index length)
                                           (let ((next (aref octets index)))
                                             (and (< 32 next 127)
                                                  (not (member next '(34 35 39 40 41 44
                                                                      59 92 96 124))))))
                                do (incf index))
                          (push (cons :uninterned (%octets-text octets start index))
                                tokens))
                        (progn (violation :reader-dispatch) (incf index))))
                   (t
                    (unless (< 32 octet 127) (violation :non-ascii))
                    (unless atom-start (setq atom-start index))
                    (incf index)))))
      (finish-atom))
    (values (nreverse tokens) (nreverse violations))))

(defun %integer-text-p (text)
  (let ((start (if (and (> (length text) 1) (find (char text 0) "+-")) 1 0)))
    (and (< start (length text))
         (every #'digit-char-p (subseq text start)))))

(defun %symbol-parts (text)
  "(values prefix marker name): prefix nil (unqualified), \"KEYWORD\" or the
upcased package prefix; marker \":\" or \"::\"; name upcased."
  (let ((colon (position #\: text)))
    (cond ((null colon) (values nil nil (string-upcase text)))
          ((zerop colon)
           (values "KEYWORD" ":" (string-upcase (string-left-trim ":" text))))
          (t (let ((double (and (< (1+ colon) (length text))
                                (char= (char text (1+ colon)) #\:))))
               (values (string-upcase (subseq text 0 colon))
                       (if double "::" ":")
                       (string-upcase (subseq text (if double (+ colon 2) (1+ colon))))))))))

(defun %parse-forms (tokens)
  "Nested nodes: (:list node...), (:quote node), (:string text),
(:integer n), (:symbol prefix name), (:uninterned name).
Returns (values forms readable-p)."
  (let ((rest tokens) (ok t))
    (labels ((node ()
               (let ((token (pop rest)))
                 (case (car token)
                   (:open
                    (let ((items '()))
                      (loop
                        (cond ((null rest) (setq ok nil) (return))
                              ((eq (car (first rest)) :close) (pop rest) (return))
                              (t (push (node) items))))
                      (cons :list (nreverse items))))
                   (:quote
                    (if rest (list :quote (node)) (progn (setq ok nil) '(:list))))
                   (:string (list :string (cdr token)))
                   (:uninterned (list :uninterned (string-upcase (cdr token))))
                   (:atom
                    (let ((text (cdr token)))
                      (if (%integer-text-p text)
                          (list :integer (parse-integer text))
                          (multiple-value-bind (prefix marker name) (%symbol-parts text)
                            (declare (ignore marker))
                            (list :symbol prefix name)))))
                   (t (setq ok nil) '(:list))))))
      (let ((forms '()))
        (loop while rest do (push (node) forms))
        (values (nreverse forms) ok)))))

(defun %symbol-node-p (node prefix name)
  (and (eq (first node) :symbol)
       (equal (second node) prefix)
       (string= (third node) name)))

;;; Production static boundary (S-0036 3.10, 3.12; T14, H5)

(defparameter +production-forbidden+
  '("READ" "READ-FROM-STRING" "READ-PRESERVING-WHITESPACE"
    "READ-DELIMITED-LIST" "EVAL" "COMPILE" "COMPILE-FILE" "LOAD" "INTERN"
    "FIND-SYMBOL" "MAKE-SYMBOL" "OPEN" "WITH-OPEN-FILE" "PROBE-FILE"
    "RUN-PROGRAM" "FIND-ALL-SYMBOLS" "DO-SYMBOLS" "DO-EXTERNAL-SYMBOLS"
    "DO-ALL-SYMBOLS" "WITH-PACKAGE-ITERATOR" "FIND-PACKAGE"
    "LIST-ALL-PACKAGES" "USE-PACKAGE" "UNUSE-PACKAGE" "IMPORT" "SHADOW"
    "SHADOWING-IMPORT" "EXPORT" "UNEXPORT" "RENAME-PACKAGE" "MAKE-PACKAGE"
    "DELETE-PACKAGE" "*PACKAGE*" "*READTABLE*" "*READ-EVAL*"
    "SET-MACRO-CHARACTER" "SET-DISPATCH-MACRO-CHARACTER"
    "MAKE-DISPATCH-MACRO-CHARACTER" "COPY-READTABLE" "SET-SYNTAX-FROM-CHAR"
    "READTABLE-CASE" "SOCKET" "MAKE-SOCKET" "SOCKET-BIND" "SOCKET-LISTEN"
    "SOCKET-ACCEPT" "SOCKET-CONNECT" "SOCKET-SEND" "SOCKET-RECEIVE" "CONNECT"
    "BIND" "LISTEN" "ACCEPT" "SEND" "RECEIVE" "GET-HOST-BY-NAME"
    "GET-HOST-BY-ADDRESS" "GET-ADDR-INFO" "DEFVAR" "DEFPARAMETER"
    "DEFCONSTANT" "HANDLER-BIND" "IGNORE-ERRORS" "RESTART-CASE")
  "S-0036 3.9-3.10: the S-0034 3.6 set as a fail-closed superset, the three
global definers and the three excluded condition operators.")

(defparameter +production-qualified-allowlist+
  '("REVERSE::ID-P" "REVERSE::TEXT+-P" "REVERSE::PATH-P"
    "REVERSE::DIRECTORY-PATH-P" "REVERSE::LOWERCASE-HEX40-P"
    "REVERSE::UTF8-BYTE-LENGTH" "REVERSE::MAKE-CLAIM-RECORD"
    "REVERSE::MAKE-EVIDENCE-RECORD" "REVERSE::MAKE-VERIFICATION-RUN-RECORD"
    "REVERSE::VALIDATE-CLAIM-RECORD" "REVERSE::VALIDATE-RUN-RECORD"
    "REVERSE::CLASSIFICATION-RECORD-DISPLAY-LABEL"
    "REVERSE:VALIDATE-EVIDENCE-RECORD" "REVERSE:CLASSIFY-CLAIM"
    "REVERSE-SBCL-TRACE:PARSE-SBCL-TRACE"
    "REVERSE-BINUTILS:ANALYZE-BINUTILS-BUNDLE")
  "S-0036 3.4 and 3.10: the only package-qualified tokens of production.")

(defparameter +retired-codes+
  '("INVALID-KIND-STATE" "INVALID-EXECUTION-STATE" "INVALID-VERDICT-STATE"
    "INVALID-CONTEXT-STATE" "INVALID-DISPLAY-LABEL" "INVALID-USED-EVIDENCE-ID"
    "DUPLICATE-USED-EVIDENCE-ID" "INVALID-DIAGNOSTICS")
  "S-0018: the eight retired classification codes (names only).")

(defparameter +production-package-text+
  "(defpackage \"REVERSE-TOOL-EVIDENCE\"
  (:use \"CL\")
  (:export \"MAP-SBCL-TRACE-EVIDENCE\"
           \"MAP-BINUTILS-EVIDENCE\"
           \"TOOL-EVIDENCE-ERROR\"
           \"TOOL-EVIDENCE-ERROR-CODE\"
           \"TOOL-EVIDENCE-ERROR-FIELD\"))

(in-package \"REVERSE-TOOL-EVIDENCE\")
")

(defun %count-substring (needle haystack)
  (loop with start = 0
        for position = (search needle haystack :start2 start)
        while position
        do (setq start (+ position (length needle)))
        count 1))

(defun %handler-case-owners (forms)
  "Names of the top-level DEFUN forms containing a HANDLER-CASE symbol;
:other for any other top-level form containing one."
  (let ((owners '()))
    (dolist (form forms (nreverse owners))
      (let ((found 0))
        (labels ((walk (node)
                   (when (and (eq (first node) :symbol) (null (second node))
                              (string= (third node) "HANDLER-CASE"))
                     (incf found))
                   (when (member (first node) '(:list :quote))
                     (dolist (child (rest node)) (walk child)))))
          (walk form))
        (dotimes (index found)
          (push (if (and (eq (first form) :list)
                         (%symbol-node-p (second form) nil "DEFUN")
                         (eq (first (third form)) :symbol))
                    (third (third form))
                    :other)
                owners))))))

(defun production-text-violations (octets &optional package-file-p)
  "Violation kinds of one production source (octets).  The handler-case
count and the anchors are checked over all five sources."
  (multiple-value-bind (tokens violations) (%lex octets :production)
    (let ((result (copy-list violations)) (in-package-count 0)
          (text (%octets-text octets 0 (length octets))))
      (flet ((add (kind) (pushnew kind result)))
        (when (search "UNSUPPORTED-REVIEW-MODE" (string-upcase text))
          (add :retired-text))
        (dolist (token tokens)
          (when (eq (car token) :atom)
            (let ((atom-text (cdr token)))
              (unless (%integer-text-p atom-text)
                (multiple-value-bind (prefix marker name) (%symbol-parts atom-text)
                  (when (and prefix (string/= prefix "KEYWORD"))
                    (unless (member (concatenate 'string prefix marker name)
                                    +production-qualified-allowlist+
                                    :test #'string=)
                      (add :qualified-token))
                    (when (or (and (>= (length prefix) 3)
                                   (string= prefix "SB-" :end1 3))
                              (member prefix '("UIOP" "ASDF" "CL" "COMMON-LISP")
                                      :test #'string=))
                      (add :implementation-package)))
                  (when (and (equal prefix "KEYWORD")
                             (member name +retired-codes+ :test #'string=))
                    (add :retired-text))
                  (when (and (not (equal prefix "KEYWORD"))
                             (member name +production-forbidden+ :test #'string=))
                    (add :forbidden-symbol))
                  (when (null prefix)
                    (cond ((string= name "IN-PACKAGE") (incf in-package-count))
                          ((string= name "DEFPACKAGE")
                           (unless package-file-p (add :package-form))))))))))
        (if package-file-p
            (unless (string= text +production-package-text+)
              (add :package-form))
            (unless (and (= in-package-count 1)
                         (>= (length tokens) 4)
                         (equal (first tokens) '(:open))
                         (equal (second tokens) '(:atom . "in-package"))
                         (equal (third tokens) '(:string . "REVERSE-TOOL-EVIDENCE"))
                         (equal (fourth tokens) '(:close)))
              (add :package-form))))
      (nreverse result))))

(defun production-static-violations (&optional sources)
  "T14: the five production sources obey 3.10, HANDLER-CASE occurs exactly
once and only in build.lisp's %SELF-GATE, and M01-M21 occur once each.
SOURCES: optional list of (name . octets) replacing the real files."
  (let ((violations '()) (joined '()) (owners '()))
    (dolist (name +production-components+)
      (let ((octets (or (cdr (assoc name sources :test #'string=))
                        (values (read-production-source name)))))
        (dolist (kind (production-text-violations octets (string= name "package")))
          (pushnew kind violations))
        (multiple-value-bind (tokens) (%lex octets :production)
          (dolist (owner (%handler-case-owners (values (%parse-forms tokens))))
            (push (cons name owner) owners)))
        (push (%octets-text octets 0 (length octets)) joined)))
    (unless (equal owners '(("build" . "%SELF-GATE")))
      (pushnew :handler-case violations))
    (let ((text (format nil "~{~A~}" (nreverse joined))))
      (unless (= (%count-substring "MUTANT-ANCHOR" text) 21)
        (pushnew :anchor-count violations))
      (loop for index from 1 to 21
            unless (= (%count-substring (format nil "MUTANT-ANCHOR M~2,'0D" index)
                                        text)
                      1)
              do (pushnew :anchor-count violations)))
    (nreverse violations)))

;;; Oracle policy (S-0036 5.5: S-0034 5.6; H3)

(defparameter +data-forbidden+
  '("INTERN" "FIND-SYMBOL" "MAKE-SYMBOL" "READ" "READ-FROM-STRING"
    "READ-PRESERVING-WHITESPACE" "READ-DELIMITED-LIST" "EVAL" "LOAD"
    "COMPILE" "COMPILE-FILE" "SYMBOL-FUNCTION" "FDEFINITION" "FUNCALL"
    "APPLY" "MAKE-PACKAGE" "USE-PACKAGE" "UNUSE-PACKAGE" "IMPORT" "EXPORT"
    "UNEXPORT" "SHADOW" "SHADOWING-IMPORT" "RENAME-PACKAGE"
    "DELETE-PACKAGE" "FIND-PACKAGE" "*PACKAGE*" "*READTABLE*"
    "SET-MACRO-CHARACTER" "SET-DISPATCH-MACRO-CHARACTER"
    "MAKE-DISPATCH-MACRO-CHARACTER" "COPY-READTABLE" "SET-SYNTAX-FROM-CHAR"
    "READTABLE-CASE")
  "S-0034 5.6 forbidden operators in the oracle.")

(defparameter +production-packages+
  '("REVERSE-TOOL-EVIDENCE" "REVERSE" "REVERSE-SBCL-TRACE" "REVERSE-BINUTILS"))

(defun %bootstrap-violations (forms package-name exports)
  (let ((head (first forms)) (switch (second forms)))
    (unless (and (eq (first head) :list)
                 (= (length head) 5)
                 (%symbol-node-p (second head) nil "DEFPACKAGE")
                 (equal (third head) (list :uninterned package-name))
                 (equal (fourth head)
                        '(:list (:symbol "KEYWORD" "USE") (:uninterned "CL")))
                 (let ((export (fifth head)))
                   (and (eq (first export) :list)
                        (%symbol-node-p (second export) "KEYWORD" "EXPORT")
                        (equal (cddr export)
                               (mapcar (lambda (name) (list :uninterned name))
                                       exports))))
                 (equal switch (list :list '(:symbol nil "IN-PACKAGE")
                                     (list :uninterned package-name))))
      (list :bootstrap))))

(defun %data-node-p (node)
  (case (first node)
    ((:integer :string) t)
    (:symbol (or (equal (second node) "KEYWORD")
                 (and (null (second node))
                      (member (third node) '("NIL" "T") :test #'string=))))
    (:list (every #'%data-node-p (rest node)))
    (t nil)))

(defun %walk-nodes (node function)
  (funcall function node)
  (when (member (first node) '(:list :quote))
    (dolist (child (rest node)) (%walk-nodes child function))))

(defun data-source-violations (octets package-name exports)
  "S-0034 5.6 policy for one oracle source given as octets."
  (multiple-value-bind (tokens lex-violations) (%lex octets :data)
    (multiple-value-bind (forms readable) (%parse-forms tokens)
      (let ((violations (copy-list lex-violations)) (defined '()))
        (flet ((add (kind) (pushnew kind violations)))
          (unless readable (add :unreadable))
          (if (< (length forms) 2)
              (add :bootstrap)
              (dolist (kind (%bootstrap-violations forms package-name exports))
                (add kind)))
          (dolist (form (cddr forms))
            (let ((name (and (eq (first form) :list) (= (length form) 5)
                             (%symbol-node-p (second form) nil "DEFUN")
                             (eq (first (third form)) :symbol)
                             (null (second (third form)))
                             (third (third form)))))
              (if (and name
                       (member name exports :test #'string=)
                       (not (member name defined :test #'string=))
                       (equal (fourth form) '(:list))
                       (eq (first (fifth form)) :quote)
                       (%data-node-p (second (fifth form))))
                  (push name defined)
                  (add :shape))))
          (unless (= (length defined) (length exports)) (add :shape))
          (loop for form in forms
                for position from 0
                do (%walk-nodes
                    form
                    (lambda (node)
                      (case (first node)
                        (:symbol
                         (let ((prefix (second node)) (name (third node)))
                           (when (and prefix (string/= prefix "KEYWORD"))
                             (add :qualified-token)
                             (when (member prefix +production-packages+
                                           :test #'string=)
                               (add :production-package)))
                           (when (and (not (equal prefix "KEYWORD"))
                                      (member name +data-forbidden+ :test #'string=))
                             (add :forbidden-symbol))
                           (when (and (null prefix) (>= position 2)
                                      (member name '("DEFPACKAGE" "IN-PACKAGE")
                                              :test #'string=))
                             (add :package-form))))
                        (:uninterned
                         (when (>= position 2) (add :shape))))))))
        (nreverse violations)))))

(defparameter +oracle-exports+
  '("ORACLE-METADATA" "ADAPTER-INPUTS" "VECTOR-ROWS"))

(defun data-package-snapshot-violations (&optional (snapshot *data-package-snapshot*))
  (loop for (name . state) in snapshot
        unless (equal (%data-package-state (find-package name)) state)
          collect :snapshot))

(defun oracle-policy-violations ()
  "H3 GREEN: the real oracle source plus the snapshot."
  (remove-duplicates
   (append (data-source-violations (values (read-oracle-source))
                                   "REVERSE/TOOL-EVIDENCE-TESTS/ORACLE"
                                   +oracle-exports+)
           (data-package-snapshot-violations))
   :from-end t))
