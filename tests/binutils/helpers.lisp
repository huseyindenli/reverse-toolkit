;;;; tests/binutils/helpers.lisp - S-0034 sections 5-7 and 9: frozen file
;;;; bindings, recipe and oracle realization, type-sensitive comparison, the
;;;; case-diff descriptor, the acceptance map, the sharing walker and the
;;;; non-interning tokenizers of the static and oracle-policy gates.

(in-package "REVERSE/BINUTILS-TESTS")

;;; ------------------------------------------------------------------
;;; 1. Frozen file bindings (S-0034 5.1; T16, T17)

(defparameter +fixture-table+
  '(
    ("floor-div-mod-O0/disassembly.txt" 8714
     "f4e71d5d53bee5023c7520a067e4e5c135a7551a8c2e7d6ff58692564df1163d")
    ("floor-div-mod-O0/relocation-disassembly.txt" 9233
     "6db8c936a50e3d282f55a032d7be34e25deb2ab40b6621a6a7f299510b00e628")
    ("floor-div-mod-O0/readelf-sections.txt" 1675
     "a2adf5f21c229f8ab7fd2dd25a6c646fc2d17c7eb982c993f1cd5898c1b14cbb")
    ("floor-div-mod-O0/readelf-symbols.txt" 1396
     "bfcbd197729d8c10f9f57b10bd8c7ac08bd94383f57971755a086178d2b62c59")
    ("floor-div-mod-O0/nm-symbols.txt" 471
     "5c6dfef88d78f1cdd788a3fa61c321782895fe791ea6a4f804e6f4cc0a07a7ae")
    ("floor-div-mod-O0/gcc-assembly.txt" 4104
     "cd1c6cce31fb75c0a58a5beca0b44493ff1ed7c05f5b29d36f466ad5e5766346")
    ("floor-div-mod-O0/raw-text.bin" 616
     "40c6d9011de5c77dff44b0df71b7777636fdb861a0870fe4f3552350d714ea1e")
    ("floor-div-mod-O2/disassembly.txt" 5491
     "4edab50eab83ab8866e0669e84e26f48a2fcbaf0ca9e5bd12dde63fcaf702c18")
    ("floor-div-mod-O2/relocation-disassembly.txt" 6004
     "a75ac7a0c144d5d1d56afc3f64151b347779db1abafa752f7250e062562a4816")
    ("floor-div-mod-O2/readelf-sections.txt" 1854
     "5c92caec13fb08483ccbae1e7f74b3186dc56877e47bbf76d5eda314aebd667d")
    ("floor-div-mod-O2/readelf-symbols.txt" 1333
     "a3c7d2e010affda54ebc8f11c848bf82598b699c328a5aa21f94381bd74d5230")
    ("floor-div-mod-O2/nm-symbols.txt" 433
     "a6cd8161cfeeb0657977e53d005e218161c6dab7ebfa3d8a78d3b2be7fc1c12b")
    ("floor-div-mod-O2/gcc-assembly.txt" 2962
     "ceb42e34131a90d7509d88ebbdc3070c5769fa0e3a103c55f98e8b0557bbaf69")
    ("floor-div-mod-O2/raw-text.bin" 0
     "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    ("floor-div-mod-O2/raw-text.startup.bin" 426
     "79f958275342799e12848071059531743ad83027ecf605df766b935fd19b622c")
    ("shapes-O0/disassembly.txt" 5238
     "045d04de444ce526cf086bef29fe92c3131a195649ca274baa20981d2023e8ff")
    ("shapes-O0/relocation-disassembly.txt" 5481
     "8a77a769b0277c98f3b614c8768b0aba48c59d1833d00b3557507a3478c82077")
    ("shapes-O0/readelf-sections.txt" 1949
     "ff5c766a4992af08a7b0fa627fd6fb740c2c9ae6985c8a636b819ab8a67c6de7")
    ("shapes-O0/readelf-symbols.txt" 943
     "771f7448fc1974a071a26837d780bf6312e3f8e0f5987b11c00aa77365eef048")
    ("shapes-O0/nm-symbols.txt" 390
     "73f27606f16147f36dc78f2e3e653c5bcc991ba66d24519e9eada8404a2059ab")
    ("shapes-O0/gcc-assembly.txt" 3686
     "4657b72677e7931467b42ec79b13724bae4f7c743fb13ca05ae4798c5e889fb0")
    ("shapes-O0/raw-text.bin" 318
     "2dae212c3f909b4caf60c3d8a66792c7d257936a61aea1a0e9f9f1eabc731d65")
    ("shapes-O2/disassembly.txt" 4323
     "d7e3e596cc7d405b5c764203bd51a03734564696c442a5aed08c2ae9edefa40f")
    ("shapes-O2/relocation-disassembly.txt" 4607
     "14730690268f05750f005fbdc96b24c92fc73744c6b312fcd3407e106d106dc5")
    ("shapes-O2/readelf-sections.txt" 2038
     "283352134a2a190a34293799ee95e5934aeb864b0eed25d80a8b188bc5383ddd")
    ("shapes-O2/readelf-symbols.txt" 1097
     "90885817491a794286f2417d28549f8cce46cf58ae83ad1e5274229a29ccb3af")
    ("shapes-O2/nm-symbols.txt" 447
     "7d439e4e09232dda32038ce4abbdec2b500b4cd94a1e733c41012712c5c8db9a")
    ("shapes-O2/gcc-assembly.txt" 3425
     "f808bc187da8eb9a6af895a560fd5c5bc4166c9c4a68c998dfa3eb78f58060d3")
    ("shapes-O2/raw-text.bin" 257
     "b27a851e249e4f49b81a33760878cfe86a559e80f965eb38b3ce0ae738a134c3")
    ("shapes-O2/raw-text.unlikely.bin" 3
     "251447ee91a9067dcd6ab96703133f617565974cd6c4819021760c4688c91abf"))
  "S-0034 5.1: the thirty fixture paths, byte counts and SHA-256 values.")

(defparameter +production-components+
  '("package" "condition" "text" "inputs" "objdump" "readelf" "nm" "gcc"
    "model" "checks" "analyze")
  "S-0034 2.1: the eleven production components in ASDF order.")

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
  (let ((path (%bound-path (format nil "src/binutils/~A.lisp" name)
                           (%component-path "reverse/binutils" name))))
    (values (%read-octets path) path)))

(defun read-test-source (name)
  (unless (member name '("oracle" "cases") :test #'string=)
    (error "Unknown data source: ~A" name))
  (let ((path (%bound-path (format nil "tests/binutils/~A.lisp" name)
                           (%component-path "reverse/binutils-tests" name))))
    (values (%read-octets path) path)))

(defun read-contract ()
  (let* ((relative "contracts/BINUTILS-ADAPTER.md")
         (path (%bound-path relative
                            (uiop:subpathname
                             (asdf:system-source-directory "reverse") relative))))
    (values (%read-octets path) path)))

(defun read-fixture (relative)
  (unless (assoc relative +fixture-table+ :test #'string=)
    (error "Unknown fixture: ~A" relative))
  (let* ((directory (uiop:pathname-directory-pathname
                     (%component-path "reverse/binutils-tests" "oracle")))
         (path (%bound-path (concatenate 'string "tests/binutils/fixtures/" relative)
                            (uiop:subpathname
                             directory (concatenate 'string "fixtures/" relative)))))
    (values (%read-octets path) path)))

;;; ------------------------------------------------------------------
;;; 2. Octet recipes (S-0034 5.3 oracle grammar and section 7 case grammar)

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

(defun %ascii-part-octets (part row)
  (cond ((stringp part)
         (let ((result (%simple-octets (length part))))
           (dotimes (index (length part) result)
             (let ((code (char-code (char part index))))
               (unless (<= 32 code 126)
                 (error "Invalid ASCII recipe character."))
               (setf (aref result index) code)))))
        ((eq part :ht)
         (make-array 1 :element-type '(unsigned-byte 8) :initial-element 9))
        ((eq part :lf)
         (make-array 1 :element-type '(unsigned-byte 8) :initial-element 10))
        ((and row (consp part) (eq (first part) :dec) (= (length part) 2)
              (typep (second part) '(integer 1 20)))
         (%ascii-part-octets (format nil "~vD" (second part) row) nil))
        (t (error "Invalid ASCII recipe part: ~S" part))))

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
     (%concat-octets (mapcar #'materialize-recipe (rest recipe))))
    (:times
     (destructuring-bind (count part) (rest recipe)
       (unless (typep count '(integer 0))
         (error "Invalid times recipe."))
       (let* ((unit (materialize-recipe part))
              (result (%simple-octets (* count (length unit)))))
         (dotimes (index count result)
           (replace result unit :start1 (* index (length unit)))))))
    (:ascii
     (%concat-octets (mapcar (lambda (part) (%ascii-part-octets part nil))
                             (rest recipe))))
    (:rows
     (destructuring-bind (start count parts) (rest recipe)
       (unless (and (typep start '(integer 0)) (typep count '(integer 0)))
         (error "Invalid rows recipe."))
       (let ((chunks '()))
         (loop for row from start below (+ start count)
               do (dolist (part parts)
                    (push (%ascii-part-octets part row) chunks)))
         (%concat-octets (nreverse chunks)))))))

(defun octets-from-string (string)
  "ASCII octets of STRING (synthetic gate inputs only)."
  (let ((result (%simple-octets (length string))))
    (dotimes (index (length string) result)
      (let ((code (char-code (char string index))))
        (unless (< code 128) (error "Synthetic text is not ASCII."))
        (setf (aref result index) code)))))

;;; ------------------------------------------------------------------
;;; 3. Inputs and oracle lookup

(defparameter +slots+
  '(:disassembly :relocation-disassembly :readelf-sections :readelf-symbols
    :nm-symbols :raw-sections :gcc-assembly)
  "Positional argument order of ANALYZE-BINUTILS-BUNDLE.")

(defun slot-index (slot)
  (or (position slot +slots+) (error "Unknown slot ~S" slot)))

(defun %octets-form (form)
  (unless (and (consp form) (eq (first form) :octets) (= (length form) 2))
    (error "Invalid octets form: ~S" form))
  (materialize-recipe (second form)))

(defun %raw-entry (name octets)
  (unless (stringp name) (error "Invalid raw entry name."))
  (vector (copy-seq name) octets))

(defun %check-fixture-sha (relative sha)
  (unless (equal (third (assoc relative +fixture-table+ :test #'string=)) sha)
    (error "Golden fixture reference ~A does not match S-0034 5.1." relative)))

(defun materialize-positional (form)
  "Fresh positional argument for an oracle or case input FORM."
  (unless (consp form) (error "Invalid positional form."))
  (ecase (first form)
    (:octets (%octets-form form))
    (:raw
     (map 'simple-vector
          (lambda (entry)
            (destructuring-bind (name octets) entry
              (%raw-entry name (%octets-form octets))))
          (rest form)))
    (:lisp-fixnum
     (destructuring-bind (value) (rest form)
       (unless (typep value 'fixnum) (error "Invalid fixnum form."))
       value))
    (:fixture
     (destructuring-bind (relative sha) (rest form)
       (%check-fixture-sha relative sha)
       (values (read-fixture relative))))
    (:raw-fixtures
     (map 'simple-vector
          (lambda (entry)
            (destructuring-bind (name relative sha) entry
              (%check-fixture-sha relative sha)
              (%raw-entry name (values (read-fixture relative)))))
          (rest form)))))

(defun materialize-keywords (pairs)
  "Keyword argument list; a :missing value omits the pair."
  (let ((result '()))
    (dolist (pair pairs (nreverse result))
      (destructuring-bind (key value) pair
        (unless (keywordp key) (error "Invalid keyword pair."))
        (unless (eq value :missing)
          (push key result)
          (push (if (stringp value) (copy-seq value) value) result))))))

(defun named-entry (entries name)
  (or (find name entries :key (lambda (entry) (getf entry :name))
                         :test #'string=)
      (error "Unknown oracle entry ~A" name)))

(defun base-positional ()
  "Fresh B positional arguments (the all-pass check-vector input)."
  (mapcar #'materialize-positional
          (getf (named-entry (check-vectors) "all-pass") :positional)))

(defun base-keywords ()
  (materialize-keywords (getf (named-entry (check-vectors) "all-pass") :keywords)))

(defun replace-slot (positional slot value)
  (let ((copy (copy-list positional)))
    (setf (nth (slot-index slot) copy) value)
    copy))

(defun with-keyword-value (keywords key value)
  "Copy of KEYWORDS with the first KEY pair's value replaced."
  (let ((copy (copy-list keywords)))
    (loop for tail on copy by #'cddr
          when (eq (first tail) key)
            do (setf (second tail) value)
               (return copy)
          finally (error "Missing keyword ~S" key))))

(defun without-keyword (keywords key)
  (loop for (name value) on keywords by #'cddr
        unless (eq name key) append (list name value)))

;;; ------------------------------------------------------------------
;;; 4. Expected values (S-0034 5.3, 5.6: realized fresh on every use)

(defun realize (value)
  (cond ((stringp value) (copy-seq value))
        ((consp value)
         (case (first value)
           (:vector (map 'simple-vector #'realize (rest value)))
           (:octets (%octets-form value))
           (t (let ((result '()))
                (loop for tail = value then (cdr tail)
                      while (consp tail)
                      do (push (realize (car tail)) result)
                      finally (when tail (error "Dotted oracle list.")))
                (nreverse result)))))
        ((or (integerp value) (symbolp value)) value)
        (t (error "Unknown oracle value ~S" value))))

(defun expected-envelope (name)
  (realize (getf (named-entry (check-vectors) name) :expected-envelope)))

(defun %plist-tail (plist key)
  (loop for tail on plist by #'cddr
        when (eq (car tail) key) return tail
        finally (error "Missing plist key ~S" key)))

(defun %path-ref (object step)
  (etypecase step
    ((integer 0) (svref object step))
    (keyword (second (%plist-tail object step)))))

(defun set-path (object path value)
  "S-0034 7: E[x] + {path <- value}; PATH steps are plist keys or indices."
  (let ((container object))
    (loop for (step . more) on path
          do (if more
                 (setq container (%path-ref container step))
                 (etypecase step
                   ((integer 0) (setf (svref container step) value))
                   (keyword (setf (second (%plist-tail container step)) value)))))
    object))

;;; ------------------------------------------------------------------
;;; 5. Calling the public function

(defparameter +adapter-codes+
  '(:invalid-argument :missing-provenance :invalid-provenance
    :unsupported-provenance :input-size :text-not-ascii
    :text-not-lf-terminated :malformed-input)
  "Contract section 4: the exact eight condition codes.")

(defun call-adapter (positional keywords)
  "Result kinds: (:value envelope), (:error code field line offset),
(:program-error) or (:other-error type)."
  (handler-case
      (list :value (apply #'reverse-binutils:analyze-binutils-bundle
                          (append positional keywords)))
    (reverse-binutils:binutils-adapter-error (condition)
      (list :error
            (reverse-binutils:binutils-adapter-error-code condition)
            (reverse-binutils:binutils-adapter-error-field condition)
            (reverse-binutils:binutils-adapter-error-line-index condition)
            (reverse-binutils:binutils-adapter-error-octet-offset condition)))
    (program-error ()
      (list :program-error))
    (error (condition)
      (list :other-error (type-of condition)))))

;;; ------------------------------------------------------------------
;;; 6. Type-sensitive comparison (S-0034 5.7)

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

(defun deep-copy (value)
  "Structural copy of lists, simple vectors, strings and octet vectors."
  (cond ((or (stringp value) (%octet-vector-p value)) (copy-seq value))
        ((simple-vector-p value) (map 'simple-vector #'deep-copy value))
        ((consp value)
         (let ((result '()))
           (loop for tail = value then (cdr tail)
                 while (consp tail)
                 do (push (deep-copy (car tail)) result)
                 finally (return (let ((copy (nreverse result)))
                                   (when tail (setf (cdr (last copy)) tail))
                                   copy)))))
        (t value)))

;;; ------------------------------------------------------------------
;;; 7. Case-diff descriptor (S-0034 5.7 and 10)

(defparameter +check-codes+
  '((:object-name . "C01") (:relocation-projection . "C02")
    (:executable-sections . "C03") (:section-octets . "C04")
    (:instruction-layout . "C05") (:instruction-bytes . "C06")
    (:function-labels . "C07") (:function-symbols . "C08")
    (:function-ranges . "C09") (:padding . "C10") (:gcc-s-n1 . "C11")
    (:gcc-s-exact . "C12"))
  "Contract 6.2: check keyword -> code, in C01..C12 order.")

(defun check-code-string (keyword)
  (cdr (assoc keyword +check-codes+)))

(defun %proper-plist-p (value)
  (and (listp value)
       (loop for tail = value then (cddr tail)
             while (consp tail)
             always (and (keywordp (car tail)) (consp (cdr tail)))
             finally (return (null tail)))))

(defun %plist-keys (plist)
  (loop for tail on plist by #'cddr collect (car tail)))

(defun %finding-code (finding)
  (and (%proper-plist-p finding) (check-code-string (getf finding :check))))

(defun %all-tokens (prefix)
  (loop for entry in +check-codes+
        collect (concatenate 'string prefix (cdr entry))))

(defun %check-tokens (expected actual add)
  (unless (and (simple-vector-p expected) (= (length expected) 12))
    (error "Expected checks vector is not twelve entries."))
  (dotimes (index 12)
    (unless (and (simple-vector-p actual) (= (length actual) 12)
                 (value= (svref expected index) (svref actual index)))
      (funcall add (concatenate 'string "check:"
                                (cdr (nth index +check-codes+)))))))

(defun %finding-tokens (expected actual add)
  (unless (and (simple-vector-p expected) (every #'%finding-code expected))
    (error "Expected findings vector is malformed."))
  (if (not (and (simple-vector-p actual) (every #'%finding-code actual)))
      (mapc add (%all-tokens "findings:"))
      (let ((found nil))
        (dolist (entry +check-codes+)
          (let ((code (cdr entry)))
            (flet ((subsequence (findings)
                     (remove-if-not (lambda (finding)
                                      (string= (%finding-code finding) code))
                                    (coerce findings 'list))))
              (unless (value= (subsequence expected) (subsequence actual))
                (setq found t)
                (funcall add (concatenate 'string "findings:" code))))))
        ;; Same per-code subsequences but a different interleaving.
        (when (and (not found) (not (value= expected actual)))
          (loop for left across expected
                for right across actual
                unless (value= left right)
                  do (funcall add (concatenate 'string "findings:"
                                               (%finding-code left)))
                     (funcall add (concatenate 'string "findings:"
                                               (%finding-code right))))))))

(defun %field-token (key)
  (format nil "field:~(~A~)" (symbol-name key)))

(defun envelope-descriptor (expected actual)
  "none, condition, or the byte-sorted comma-joined token list."
  (unless (%proper-plist-p actual)
    (return-from envelope-descriptor "condition"))
  (let ((tokens '()))
    (flet ((add (token) (pushnew token tokens :test #'string=)))
      (let ((expected-keys (%plist-keys expected))
            (actual-keys (%plist-keys actual)))
        (unless (equal expected-keys actual-keys)
          (dolist (key (remove-duplicates (append expected-keys actual-keys)
                                          :from-end t))
            (unless (eql (position key expected-keys) (position key actual-keys))
              (case key
                (:status (add "status"))
                (:checks (mapc #'add (%all-tokens "check:")))
                (:findings (mapc #'add (%all-tokens "findings:")))
                (t (add (%field-token key)))))))
        (dolist (key expected-keys)
          (let ((left (getf expected key)) (right (getf actual key)))
            (case key
              (:status (unless (value= left right) (add "status")))
              (:checks (%check-tokens left right #'add))
              (:findings (%finding-tokens left right #'add))
              (t (unless (value= left right) (add (%field-token key)))))))))
    (if tokens
        (format nil "~{~A~^,~}" (sort tokens #'string<))
        "none")))

(defun case-descriptor (expected actual)
  "EXPECTED: (:value envelope), (:envelope-class), (:error ...) or
(:program-error)."
  (ecase (first expected)
    (:value (if (eq (first actual) :value)
                (envelope-descriptor (second expected) (second actual))
                "condition"))
    (:envelope-class (if (eq (first actual) :value) "none" "condition"))
    ((:error :program-error) (if (equal expected actual) "none" "condition"))))

(defun case-label (id descriptor)
  (format nil "CASE ~A DIFF ~A" id descriptor))

;;; ------------------------------------------------------------------
;;; 8. Case specifications; inputs and expectations are realized lazily

(defvar *observed-codes* '()
  "(test-id . code) pairs of adapter conditions observed by case runs.")

(defun note-observed-code (test-id code)
  (pushnew (cons test-id code) *observed-codes* :test #'equal))

(defun observed-codes (test-ids)
  (remove-duplicates
   (loop for (test-id . code) in *observed-codes*
         when (member test-id test-ids) collect code)))

(defun make-spec (id inputs expected)
  (list :id id :inputs inputs :expected expected))

(defun spec-id (spec)
  (getf spec :id))

(defun spec-descriptor (spec &optional test-id)
  "Realizes SPEC, calls the adapter and returns the case-diff descriptor."
  (multiple-value-bind (positional keywords) (funcall (getf spec :inputs))
    (let ((actual (call-adapter positional keywords)))
      (when (and test-id (eq (first actual) :error))
        (note-observed-code test-id (second actual)))
      (case-descriptor (funcall (getf spec :expected)) actual))))

(defun %condition-expected (plist)
  (list :error (getf plist :code) (getf plist :field)
        (getf plist :line-index) (getf plist :octet-offset)))

(defun %entry-inputs (entry)
  (lambda ()
    (values (mapcar #'materialize-positional (getf entry :positional))
            (materialize-keywords (getf entry :keywords)))))

(defun %entry-specs (prefix entries kind)
  (mapcar (lambda (entry)
            (make-spec (concatenate 'string prefix (getf entry :name))
                        (%entry-inputs entry)
                        (ecase kind
                          (:condition
                           (lambda ()
                             (%condition-expected (getf entry :expected-condition))))
                          (:envelope
                           (lambda ()
                             (list :value (realize (getf entry :expected-envelope))))))))
          entries))

(defun error-case-specs () (%entry-specs "error/" (error-vectors) :condition))
(defun check-case-specs () (%entry-specs "check/" (check-vectors) :envelope))
(defun probe-case-specs () (%entry-specs "probe/" (probe-vectors) :envelope))
(defun limit-case-specs () (%entry-specs "limit/" (parsed-limit-vectors) :condition))
(defun golden-case-specs () (%entry-specs "golden/" (golden-vectors) :envelope))

(defparameter +grammar-field-slots+
  '(("disassembly" . :disassembly)
    ("relocation-disassembly" . :relocation-disassembly)
    ("readelf-sections" . :readelf-sections)
    ("readelf-symbols" . :readelf-symbols)
    ("nm-symbols" . :nm-symbols)
    ("gcc-assembly" . :gcc-assembly))
  "S-0034 7.6 grammar embedding rule.")

(defun grammar-case-specs ()
  (mapcar
   (lambda (entry)
     (let ((slot (or (cdr (assoc (getf entry :field) +grammar-field-slots+
                                 :test #'string=))
                     (error "Unknown grammar field.")))
           (positive (string= (getf entry :polarity) "positive")))
       (unless (if positive
                   (and (getf entry :expected-class)
                        (null (getf entry :expected-condition)))
                   (and (string= (getf entry :polarity) "negative")
                        (getf entry :expected-condition)))
         (error "Grammar vector polarity and expectation disagree."))
       (make-spec (concatenate 'string "grammar/" (getf entry :name))
                   (lambda ()
                     (values (replace-slot (base-positional) slot
                                           (materialize-positional
                                            (getf entry :input)))
                             (base-keywords)))
                   (if positive
                       (lambda () (list :envelope-class))
                       (lambda ()
                         (%condition-expected (getf entry :expected-condition)))))))
   (grammar-vectors)))

(defun %owner-case-positional (owner-case)
  (let ((positional (base-positional)))
    (dolist (change (getf owner-case :changes) positional)
      (destructuring-bind (slot form) change
        (setq positional (replace-slot positional slot
                                       (materialize-positional form)))))))

(defun %owner-case-expected (owner-case)
  (let ((expected (getf owner-case :expected)))
    (ecase (first expected)
      (:envelope
       (destructuring-bind (name changes) (rest expected)
         (let ((envelope (expected-envelope name)))
           (dolist (change changes)
             (destructuring-bind (path value) change
               (set-path envelope path (realize value))))
           (list :value envelope))))
      (:condition
       (destructuring-bind (code field line offset) (rest expected)
         (list :error code field line offset))))))

(defun owner-case-specs (prefix)
  "Specs of the cases.lisp owner cases whose id starts with PREFIX."
  (loop for entry in (owner-cases)
        for id = (getf entry :id)
        when (and (> (length id) (length prefix))
                  (string= prefix id :end2 (length prefix)))
          collect (let ((owner-case entry))
                    (make-spec (concatenate 'string "owner/" id)
                                (lambda ()
                                  (values (%owner-case-positional owner-case)
                                          (base-keywords)))
                                (lambda () (%owner-case-expected owner-case))))))

;;; ------------------------------------------------------------------
;;; 9. Acceptance map (T01-T18, H1)

(defvar *acceptance-log* '())

(defun note-acceptance (id test-name)
  (push (cons id (string test-name)) *acceptance-log*)
  t)

(defparameter +acceptance-map+
  '((:T01 . "EXPORT-SURFACE-EXACT")
    (:T02 . "PUBLIC-CALL-SHAPE-A-CASES")
    (:T03 . "CONDITION-CLASS-READERS-AND-EIGHT-CODES")
    (:T04 . "ERROR-PRIORITY-K1-K7-EXACT")
    (:T05 . "SHALLOW-TYPE-K-CASES-EXACT")
    (:T06 . "PROVENANCE-P-CASES-EXACT")
    (:T07 . "GRAMMAR-56-VECTORS-AND-G-CASES")
    (:T08 . "CHECK-VECTORS-17-ENVELOPES-EXACT")
    (:T09 . "CORRECTIVE-PROBES-P1-P8-ENVELOPES-EXACT")
    (:T10 . "OWNER-STRUCTURAL-O-CASES-EXACT")
    (:T11 . "SIZE-LIMIT-L-CASES-EXACT")
    (:T12 . "GOLDENS-FOUR-EXACT")
    (:T13 . "INPUTS-AND-CALLER-VALUES-UNCHANGED")
    (:T14 . "ALL-MUTABLE-OUTPUT-OBJECTS-ARE-UNIQUE")
    (:T15 . "RETURNED-OBJECT-MUTATION-IS-ISOLATED")
    (:T16 . "PRODUCTION-SOURCE-OBEYS-STATIC-BOUNDARY")
    (:T17 . "FIXTURES-BIND-SEALED-S1-S2-FACTS"))
  "S-0034 6: the exact (ID . test) pairs that T18 requires executed.")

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
;;; 10. Mutable-object sharing (T14, H4); iterative, identity based

(defun %mutable-p (value)
  (or (consp value) (vectorp value)))

(defun %mutable-class (value)
  (cond ((stringp value) :string)
        ((consp value) :cons)
        (t :vector)))

(defun %push-children (value stack)
  (cond ((consp value) (list* (car value) (cdr value) stack))
        ((and (vectorp value) (not (stringp value))
              (not (typep value '(vector (unsigned-byte 8)))))
         (let ((result stack))
           (loop for index from (1- (length value)) downto 0
                 do (push (aref value index) result))
           result))
        (t stack)))

(defun mutable-sharing-violations (graphs forbidden)
  "GRAPHS: list of (scope . root); FORBIDDEN: EQ hash table object -> scope.
Returns (:shared class where) entries, where is :envelope, :cross-call or
the forbidden scope."
  (let ((seen (make-hash-table :test #'eq)) (violations '()))
    (dolist (graph graphs)
      (let ((scope (car graph)) (stack (list (cdr graph))))
        (loop while stack
              do (let ((value (pop stack)))
                   (when (%mutable-p value)
                     (let ((blocked (gethash value forbidden))
                           (prior (gethash value seen)))
                       (cond (blocked
                              (pushnew (list :shared (%mutable-class value) blocked)
                                       violations :test #'equal))
                             (prior
                              (pushnew (list :shared (%mutable-class value)
                                             (if (eql prior scope)
                                                 :envelope :cross-call))
                                       violations :test #'equal))
                             (t
                              (setf (gethash value seen) scope)
                              (setq stack (%push-children value stack))))))))))
    (nreverse violations)))

(defun %collect-mutable (root scope table)
  (let ((stack (list root)))
    (loop while stack
          do (let ((value (pop stack)))
               (when (and (%mutable-p value) (not (gethash value table)))
                 (setf (gethash value table) scope)
                 (setq stack (%push-children value stack)))))
    table))

(defun output-sharing-violations (outputs positional keywords)
  "OUTPUTS: envelopes of separate calls on POSITIONAL and KEYWORDS."
  (let ((forbidden (make-hash-table :test #'eq)))
    (%collect-mutable positional :input forbidden)
    (%collect-mutable keywords :caller forbidden)
    (mutable-sharing-violations
     (loop for output in outputs
           for index from 1
           collect (cons index output))
     forbidden)))

;;; ------------------------------------------------------------------
;;; 11. Non-interning tokenizer (S-0034 3.6 and 5.6; S-0034-A1 2)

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
  "(values prefix name): prefix nil (unqualified), \"KEYWORD\" or upcased."
  (let ((colon (position #\: text)))
    (cond ((null colon) (values nil (string-upcase text)))
          ((zerop colon)
           (values "KEYWORD" (string-upcase (string-left-trim ":" text))))
          (t (values (string-upcase (subseq text 0 colon))
                     (string-upcase (string-left-trim ":" (subseq text colon))))))))

;;; Production static boundary (S-0034 3.6; T16, H5)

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
    "GET-HOST-BY-ADDRESS" "GET-ADDR-INFO" "DEFVAR" "DEFPARAMETER")
  "S-0034 3.6 forbidden set (fail-closed superset; 3.5 adds DEFVAR and
DEFPARAMETER because production keeps no global mutable data).")

(defparameter +production-package-text+
  "(defpackage \"REVERSE-BINUTILS\"
  (:use \"CL\")
  (:export \"ANALYZE-BINUTILS-BUNDLE\"
           \"BINUTILS-ADAPTER-ERROR\"
           \"BINUTILS-ADAPTER-ERROR-CODE\"
           \"BINUTILS-ADAPTER-ERROR-FIELD\"
           \"BINUTILS-ADAPTER-ERROR-LINE-INDEX\"
           \"BINUTILS-ADAPTER-ERROR-OCTET-OFFSET\"))

(in-package \"REVERSE-BINUTILS\")
")

(defun production-text-violations (octets &optional package-file-p)
  "Violation kinds of one production source (octets)."
  (multiple-value-bind (tokens violations) (%lex octets :production)
    (let ((result (copy-list violations)) (in-package-count 0))
      (flet ((add (kind) (pushnew kind result)))
        (dolist (token tokens)
          (when (eq (car token) :atom)
            (let ((text (cdr token)))
              (unless (%integer-text-p text)
                (multiple-value-bind (prefix name) (%symbol-parts text)
                  (when (and prefix (string/= prefix "KEYWORD"))
                    (add :qualified-token)
                    (when (or (and (>= (length prefix) 3)
                                   (string= prefix "SB-" :end1 3))
                              (string= prefix "UIOP"))
                      (add :implementation-package)))
                  (when (and (not (equal prefix "KEYWORD"))
                             (member name +production-forbidden+ :test #'string=))
                    (add :forbidden-symbol))
                  (when (null prefix)
                    (cond ((string= name "IN-PACKAGE") (incf in-package-count))
                          ((string= name "DEFPACKAGE")
                           (unless package-file-p (add :package-form))))))))))
        (if package-file-p
            (unless (string= (%octets-text octets 0 (length octets))
                             +production-package-text+)
              (add :package-form))
            (unless (and (= in-package-count 1)
                         (>= (length tokens) 4)
                         (equal (first tokens) '(:open))
                         (equal (second tokens) '(:atom . "in-package"))
                         (equal (third tokens) '(:string . "REVERSE-BINUTILS"))
                         (equal (fourth tokens) '(:close)))
              (add :package-form))))
      (nreverse result))))

(defun production-static-violations ()
  "T16: the eleven production sources obey 3.6 and carry M01-M30 once."
  (let ((violations '()) (joined '()))
    (dolist (name +production-components+)
      (let ((octets (read-production-source name)))
        (dolist (kind (production-text-violations octets (string= name "package")))
          (pushnew kind violations))
        (push (%octets-text octets 0 (length octets)) joined)))
    (let ((text (format nil "~{~A~}" (nreverse joined))))
      (unless (= (%count-substring "MUTANT-ANCHOR" text) 30)
        (pushnew :anchor-count violations))
      (loop for index from 1 to 30
            unless (= (%count-substring (format nil "MUTANT-ANCHOR M~2,'0D" index)
                                        text)
                      1)
              do (pushnew :anchor-count violations)))
    (nreverse violations)))

(defun %count-substring (needle haystack)
  (loop with start = 0
        for position = (search needle haystack :start2 start)
        while position
        do (setq start (+ position (length needle)))
        count 1))

;;; Oracle and Cases policy (S-0034 5.6; S-0034-A1 2; H3)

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
  "S-0034 5.6 and S-0034-A1 2 forbidden operators in Oracle and Cases.")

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
                          (multiple-value-bind (prefix name) (%symbol-parts text)
                            (list :symbol prefix name)))))
                   (t (setq ok nil) '(:list))))))
      (let ((forms '()))
        (loop while rest do (push (node) forms))
        (values (nreverse forms) ok)))))

(defun %symbol-node-p (node prefix name)
  (and (eq (first node) :symbol)
       (equal (second node) prefix)
       (string= (third node) name)))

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
  "S-0034 5.6 policy for one Oracle or Cases source given as octets."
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
                             (when (string= prefix "REVERSE-BINUTILS")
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
  '("ORACLE-METADATA" "ERROR-VECTORS" "GRAMMAR-VECTORS" "CHECK-VECTORS"
    "PARSED-LIMIT-VECTORS" "PROBE-VECTORS" "GOLDEN-VECTORS"))

(defun data-package-snapshot-violations (&optional (snapshot *data-package-snapshot*))
  (loop for (name . state) in snapshot
        unless (equal (%data-package-state (find-package name)) state)
          collect :snapshot))

(defun oracle-policy-violations ()
  "H3 GREEN / T-level: real Oracle and Cases sources plus the snapshot."
  (remove-duplicates
   (append (data-source-violations (values (read-test-source "oracle"))
                                   "REVERSE/BINUTILS-TESTS/ORACLE"
                                   +oracle-exports+)
           (data-source-violations (values (read-test-source "cases"))
                                   "REVERSE/BINUTILS-TESTS/CASES"
                                   '("OWNER-CASES"))
           (data-package-snapshot-violations))
   :from-end t))
