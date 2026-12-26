(in-package "REVERSE/SBCL-TRACE-TESTS")

(defun %component-path (system name)
  (asdf:component-pathname (asdf:find-component (asdf:find-system system) name)))

(defun %checked-test-path (pathname relative)
  (let* ((root (truename (asdf:system-source-directory "reverse")))
         (actual (truename pathname))
         (expected (truename (uiop:subpathname root relative))))
    (unless (and (uiop:subpathp actual root) (equal actual expected))
      (error "Test file path escaped its frozen binding: ~A" relative))
    actual))

(defun read-test-file (key)
  "S-0017-A1 §1 exact dokuz-yol kapısı; fresh simple octet vector döndürür."
  (let* ((binding
          (case key
            (:contract
             (list (uiop:subpathname (asdf:system-source-directory "reverse")
                                     "contracts/SBCL-TRACE-ADAPTER.md")
                   "contracts/SBCL-TRACE-ADAPTER.md"))
            (:correctness-trace
             (list (merge-pathnames
                    "correctness-1.trace"
                    (%component-path "reverse/sbcl-trace-tests" "oracle"))
                   "tests/sbcl-trace/correctness-1.trace"))
            (:measurement-trace
             (list (merge-pathnames
                    "measurement-1.trace"
                    (%component-path "reverse/sbcl-trace-tests" "oracle"))
                   "tests/sbcl-trace/measurement-1.trace"))
            (:oracle-source
             (list (%component-path "reverse/sbcl-trace-tests" "oracle")
                   "tests/sbcl-trace/oracle.lisp"))
            (:production-package
             (list (%component-path "reverse/sbcl-trace" "package")
                   "src/sbcl-trace/package.lisp"))
            (:production-condition
             (list (%component-path "reverse/sbcl-trace" "condition")
                   "src/sbcl-trace/condition.lisp"))
            (:production-sha256
             (list (%component-path "reverse/sbcl-trace" "sha256")
                   "src/sbcl-trace/sha256.lisp"))
            (:production-utf8
             (list (%component-path "reverse/sbcl-trace" "utf8")
                   "src/sbcl-trace/utf8.lisp"))
            (:production-parser
             (list (%component-path "reverse/sbcl-trace" "parser")
                   "src/sbcl-trace/parser.lisp"))
            (otherwise (error "Unknown test file key: ~S" key))))
         (path (%checked-test-path (first binding) (second binding))))
    (with-open-file (stream path :direction :input :element-type '(unsigned-byte 8))
      (let ((result (make-array (file-length stream)
                                :element-type '(unsigned-byte 8))))
        (read-sequence result stream)
        (values result path)))))

(defun %hex-value (character)
  (or (digit-char-p character 16) (error "Invalid lowercase hex recipe.")))

(defun %simple-octets (length)
  (make-array length :element-type '(unsigned-byte 8)))

(defun %recipe-literal-value-p (value)
  (or (integerp value) (stringp value) (characterp value) (keywordp value)
      (eq value t) (null value)
      (and (symbolp value) (not (keywordp value))
           (eq (symbol-package value)
               (find-package "REVERSE/SBCL-TRACE-TESTS/ORACLE")))))

(defun materialize-input (recipe)
  (unless (and (consp recipe) (keywordp (first recipe)))
    (error "Invalid input recipe."))
  (case (first recipe)
    (:hex
     (let ((text (second recipe)))
       (unless (and (stringp text) (evenp (length text))
                    (every (lambda (character)
                             (or (digit-char-p character 10)
                                 (find character "abcdef")))
                           text))
         (error "Invalid hex recipe."))
       (let ((result (%simple-octets (/ (length text) 2))))
         (dotimes (index (length result) result)
           (setf (aref result index)
                 (+ (* 16 (%hex-value (char text (* index 2))))
                    (%hex-value (char text (+ (* index 2) 1)))))))))
    (:ascii
     (let ((text (second recipe)))
       (unless (and (stringp text) (every (lambda (c) (< (char-code c) 128)) text))
         (error "Invalid ASCII recipe."))
       (let ((result (%simple-octets (length text))))
         (dotimes (index (length text) result)
           (setf (aref result index) (char-code (char text index)))))))
    (:repeat
     (destructuring-bind (operator octet count) recipe
       (declare (ignore operator))
       (unless (and (typep octet '(integer 0 255))
                    (typep count '(integer 0 *)))
         (error "Invalid repeat recipe."))
       (make-array count :element-type '(unsigned-byte 8)
                         :initial-element octet)))
    (:concat
     (let* ((parts (mapcar #'materialize-input (rest recipe)))
            (length (reduce #'+ parts :key #'length :initial-value 0))
            (result (%simple-octets length))
            (start 0))
       (dolist (part parts result)
         (replace result part :start1 start)
         (incf start (length part)))))
    (:fill-pointer
     (let* ((visible (materialize-input (second recipe)))
            (tail (materialize-input (third recipe)))
            (total (+ (length visible) (length tail)))
            (contents (append (coerce visible 'list) (coerce tail 'list))))
       (make-array total :element-type '(unsigned-byte 8)
                         :initial-contents contents :fill-pointer (length visible)
                         :adjustable nil)))
    (:fixture
     (unless (and (= (length recipe) 2)
                  (member (second recipe) '(:correctness-1 :measurement-1)))
       (error "Invalid fixture recipe."))
     (read-test-file (if (eq (second recipe) :correctness-1)
                         :correctness-trace :measurement-trace)))
    (:lisp-string
     (unless (and (= (length recipe) 2) (stringp (second recipe)))
       (error "Invalid Lisp string recipe."))
     (copy-seq (second recipe)))
    (:list
     (unless (every #'%recipe-literal-value-p (rest recipe))
       (error "Invalid list recipe value."))
     (copy-list (rest recipe)))
    (:t-vector
     (unless (every #'%recipe-literal-value-p (rest recipe))
       (error "Invalid T-vector recipe value."))
     (coerce (rest recipe) 'simple-vector))
    (:character-vector
     (destructuring-bind (operator code count) recipe
       (declare (ignore operator))
       (unless (and (typep code `(integer 0 ,(1- char-code-limit)))
                    (typep count '(integer 0 *)))
         (error "Invalid character recipe."))
       (let ((character (code-char code)))
         (unless character (error "Invalid character recipe."))
         (make-array count :initial-element character))))
    (:repeat-character
     (destructuring-bind (operator code count) recipe
       (declare (ignore operator))
       (unless (and (typep code `(integer 0 ,(1- char-code-limit)))
                    (typep count '(integer 0 *)))
         (error "Invalid repeat-character recipe."))
       (let ((character (code-char code)))
         (unless character (error "Invalid character recipe."))
         (make-string count :initial-element character))))
    (otherwise (error "Unknown input recipe."))))

(defun %recipe-value-p (value)
  (and (consp value)
       (member (first value)
               '(:lisp-string :list :t-vector :character-vector :repeat-character
                 :hex :ascii :repeat :concat :fill-pointer :fixture))))

(defun materialize-arguments (arguments)
  "Raw keyword listesinde yalnız value konumlarını recipe ise materialize eder."
  (let ((result '()) (rest arguments) (value-position nil))
    (loop while rest
          for item = (pop rest)
          do (push (if value-position
                       (cond ((%recipe-value-p item) (materialize-input item))
                             ((%recipe-literal-value-p item) item)
                             (t (error "Invalid keyword argument value.")))
                       (progn
                         (unless (keywordp item)
                           (error "Keyword argument name is not a keyword."))
                         item))
                   result)
             (setq value-position (not value-position)))
    (nreverse result)))

(defun call-parser (input arguments)
  (handler-case
      (list :value (apply #'reverse-sbcl-trace:parse-sbcl-trace input arguments))
    (program-error ()
      (list :program-error))
    (reverse-sbcl-trace:sbcl-trace-error (condition)
      (list :error
            (reverse-sbcl-trace:sbcl-trace-error-code condition)
            (reverse-sbcl-trace:sbcl-trace-error-field condition)
            (reverse-sbcl-trace:sbcl-trace-error-octet-offset condition)))))

(defun run-contract-case (id)
  (let* ((case (contract-case id))
         (input (materialize-input (getf case :input)))
         (arguments (materialize-arguments (getf case :arguments)))
         (actual (progn
                   (assert-materialized-input-type input (getf case :input-type))
                   (call-parser input arguments))))
    (values actual (fresh-copy (getf case :expected)) input arguments)))

(defun assert-materialized-input-type (input expected)
  (ecase expected
    (:simple-octets
     (unless (typep input '(simple-array (unsigned-byte 8) (*)))
       (error "Recipe did not produce simple octets.")))
    (:fill-pointer-octets
     (unless (and (typep input '(vector (unsigned-byte 8)))
                  (array-has-fill-pointer-p input)
                  (adjustable-array-p input)
                  (not (typep input 'simple-array))
                  (= (length input) (fill-pointer input)))
       (error "Recipe did not produce frozen fill-pointer octets.")))
    (:lisp-string
     (unless (and (stringp input) (not (array-has-fill-pointer-p input)))
       (error "Recipe did not produce a fill-pointer-free string.")))
    (:proper-list
     (unless (and (listp input) (list-length input))
       (error "Recipe did not produce a proper list.")))
    (:simple-vector
     (unless (typep input 'simple-vector)
       (error "Recipe did not produce a simple vector."))))
  t)

(defun case-equal-p (id)
  (multiple-value-bind (actual expected) (run-contract-case id)
    (if (eq (first actual) :value)
        (and (eq (getf (contract-case id) :kind) :envelope)
             (equalp (second actual) expected))
        (equalp actual expected))))

(defun envelope-comparison-violations (actual expected)
  (let ((violations '()))
    (loop for tail on expected by #'cddr
          for key = (first tail)
          unless (equalp (getf actual key) (second tail))
            do (push (list :value-mismatch key) violations))
    (nreverse violations)))

(defvar *acceptance-log* '())

(defun note-acceptance (id test-name)
  (push (cons id (string test-name)) *acceptance-log*)
  t)

(defparameter +acceptance-map+
  '((:T01 . "EXPORT-SURFACE-AND-PUBLIC-CALL-SHAPE")
    (:T02 . "CONDITION-READERS-AND-EIGHT-CODES")
    (:T03 . "X-Y-C-ERRORS-AND-PRIORITY-EXACT")
    (:T04 . "PROVENANCE-V-CASES-EXACT")
    (:T05 . "UTF8-VECTORS-EXACT")
    (:T06 . "SHA256-VECTORS-EXACT")
    (:T07 . "ENVELOPES-E01-THROUGH-E12-EXACT")
    (:T08 . "ENVELOPES-E13-THROUGH-E15-EXACT")
    (:T09 . "ENVELOPES-E16-THROUGH-E20-EXACT")
    (:T10 . "ENVELOPES-E21-THROUGH-E30-EXACT")
    (:T11 . "ENVELOPES-E31-THROUGH-E34-EXACT")
    (:T12 . "BOUNDARIES-B1-THROUGH-B4-EXACT")
    (:T13 . "GOLDEN-CORRECTNESS-1-EXACT")
    (:T14 . "GOLDEN-MEASUREMENT-1-EXACT")
    (:T15 . "INPUT-AND-CALLER-VALUES-UNCHANGED")
    (:T16 . "ALL-MUTABLE-OUTPUT-OBJECTS-ARE-UNIQUE")
    (:T17 . "RETURNED-OBJECT-MUTATION-IS-ISOLATED")
    (:T18 . "PRODUCTION-SOURCE-OBEYS-STATIC-BOUNDARY")
    (:T19 . "FIXTURES-BIND-SEALED-S2-AND-R3-FACTS")))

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
    (remove-duplicates (nreverse violations))))

(defun acceptance-route-violations (route)
  (let ((log (copy-tree +acceptance-map+)))
    (ecase route
      (:clean)
      (:missing (setq log (rest log)))
      (:duplicate (push (copy-tree (first log)) log))
      (:unknown-id (push (cons :unknown "UNKNOWN") log))
      (:unknown-pair (push (cons (caar log) "UNKNOWN") log)))
    (acceptance-map-violations +acceptance-map+ log)))

(defun %mutable-object-p (value)
  (or (consp value) (vectorp value) (stringp value)))

(defun unique-mutable-graph-p (value &rest forbidden)
  (let ((seen (copy-list forbidden)) (ok t))
    (labels ((walk (object)
               (when (%mutable-object-p object)
                 (when (member object seen :test #'eq) (setq ok nil))
                 (push object seen)
                 (cond ((consp object) (walk (car object)) (walk (cdr object)))
                       ((vectorp object)
                        (dotimes (index (length object)) (walk (aref object index))))))))
      (walk value)
      ok)))

(defun mutable-sharing-violations (graphs forbidden)
  (let ((seen '()) (violations '()))
    (labels ((mutable-p (value)
               (or (consp value) (vectorp value) (stringp value)))
             (mutable-class (value)
               (cond ((stringp value) :string)
                     ((consp value) :cons)
                     (t :vector)))
             (walk (value scope)
               (when (mutable-p value)
                 (let ((blocked (assoc value forbidden :test #'eq))
                       (prior (assoc value seen :test #'eq)))
                   (cond (blocked
                          (push (list :shared (mutable-class value) (cdr blocked))
                                violations))
                         (prior
                          (push (list :shared (mutable-class value)
                                      (if (eq (cdr prior) scope)
                                          :envelope :cross-call))
                                violations))
                         (t
                          (push (cons value scope) seen)
                          (cond ((consp value)
                                 (walk (car value) scope)
                                 (walk (cdr value) scope))
                                ((vectorp value)
                                 (dotimes (index (length value))
                                   (walk (aref value index) scope))))))))))
      (dolist (graph graphs) (walk (cdr graph) (car graph)))
      (remove-duplicates (nreverse violations) :test #'equal))))

(defun output-sharing-violations (output input arguments &optional other-output)
  (let ((forbidden '()) (seen '()))
    (labels ((collect (value scope)
               (when (and (%mutable-object-p value)
                          (not (member value seen :test #'eq)))
                 (push value seen)
                 (push (cons value scope) forbidden)
                 (cond ((consp value)
                        (collect (car value) scope)
                        (collect (cdr value) scope))
                       ((vectorp value)
                        (dotimes (index (length value))
                          (collect (aref value index) scope)))))))
      (collect input :input)
      (collect arguments :caller)
      (mutable-sharing-violations
       (if other-output
           (list (cons :call-1 output) (cons :call-2 other-output))
           (list (cons :call-1 output)))
       forbidden))))

(defun sharing-route-violations (route)
  (ecase route
    (:clean
     (mutable-sharing-violations
      (list (cons :call-1 (list (copy-seq "a") (vector 1)))) '()))
    (:cons-share
     (let ((value (list 1)))
       (mutable-sharing-violations
        (list (cons :call-1 (list value value))) '())))
    (:string-share
     (let ((value (copy-seq "x")))
       (mutable-sharing-violations
        (list (cons :call-1 (list value value))) '())))
    (:vector-share
     (let ((value (vector 1)))
       (mutable-sharing-violations
        (list (cons :call-1 (list value value))) '())))
    (:input-share
     (let ((value (vector 1)))
       (mutable-sharing-violations (list (cons :call-1 (vector value)))
                                   (list (cons value :input)))))
    (:caller-share
     (let ((value (copy-seq "caller")))
       (mutable-sharing-violations (list (cons :call-1 (list value)))
                                   (list (cons value :caller)))))
    (:cross-call-share
     (let ((value (copy-seq "cross")))
       (mutable-sharing-violations
        (list (cons :call-1 (list value)) (cons :call-2 (list value))) '())))))

(defun fixture-metadata-violations ()
  (let ((violations '()))
    (dolist (row '((:correctness-1 42930
                    "0011b72fe7add584cba21d36797c302117603f99e9724108f197e5f287816b99")
                   (:measurement-1 34167
                    "9742f434f4f10e838b378917a547f1ea45c0ad14f287a2b1940fd22369f3d969")))
      (let ((octets (read-test-file (if (eq (first row) :correctness-1)
                                        :correctness-trace :measurement-trace))))
        (unless (= (length octets) (second row)) (push (first row) violations))
        (multiple-value-bind (actual expected) (run-contract-case
                                                (if (eq (first row) :correctness-1)
                                                    :G1 :G2))
          (declare (ignore expected))
          (unless (string= (getf (second actual) :trace-sha256) (third row))
            (push (first row) violations)))))
    (nreverse violations)))
