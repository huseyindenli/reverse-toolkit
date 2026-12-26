;;;; tests/json/api.lisp — A01, A02, A20, A22: public yüzey, alan tablosu,
;;;; sembol üretmeme, statik üretim yasakları ve argüman kapıları.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §3, §4–§5, §13.1, §14.1–2, §14.20,
;;;; §14.22; governance/DECISIONS.md S-0014 §3.2 madde 4, §4. Assertion
;;;; açıklamaları sabit metindir (S-0014 §3.3 madde 8).

(in-package #:reverse/json-tests)

;;; ---------------------------------------------------------------------------
;;; Ortak değer karşılaştırması ve statik okuma yardımcıları

(defun value-equal (left right)
  "String'ler STRING=, vector'ler eleman eleman, diğerleri EQL."
  (cond ((and (stringp left) (stringp right)) (string= left right))
        ((and (vectorp left) (vectorp right) (not (stringp left)) (not (stringp right)))
         (and (= (length left) (length right)) (every #'value-equal left right)))
        (t (eql left right))))

(defun symbol-anywhere-p (name)
  "NAME (exact veya upcase) herhangi bir package'ta erişilebilir sembol mü."
  (some (lambda (package)
          (or (find-symbol name package)
              (find-symbol (string-upcase name) package)))
        (list-all-packages)))

(defun production-source-files ()
  "reverse/json sisteminin exact bileşen dosyaları (ASDF serial sırası)."
  (mapcar #'asdf:component-pathname
          (asdf:component-children (asdf:find-system "reverse/json"))))

(defun read-source-forms (path package-name)
  "PATH'teki üst düzey formlar; `*read-eval*` NIL. `#.` okuma hatasıdır.
Salt-okunur repo okuması (S-0014-A4 §2)."
  (with-open-file (stream path :direction :input :external-format :utf-8)
    (with-standard-io-syntax
      (let ((*read-eval* nil)
            (*package* (find-package package-name))
            (forms '()))
        (loop for form = (read stream nil stream)
              until (eq form stream)
              do (push form forms))
        (nreverse forms)))))

(defun form-symbols (form)
  "FORM içindeki bütün semboller (cons ve string olmayan array'ler yürünür)."
  (let ((symbols '()))
    (labels ((walk (node)
               (cond ((symbolp node) (pushnew node symbols))
                     ((consp node) (walk (car node)) (walk (cdr node)))
                     ((and (arrayp node) (not (stringp node)))
                      (dotimes (index (array-total-size node))
                        (walk (row-major-aref node index)))))))
      (walk form))
    symbols))

(defun form-contains-p (form predicate)
  "PREDICATE'i sağlayan bir alt cons var mı."
  (labels ((walk (node)
             (and (consp node)
                  (or (funcall predicate node)
                      (walk (car node))
                      (walk (cdr node))))))
    (walk form)))

(defparameter +production-forbidden-symbols+
  (list 'intern 'make-symbol 'find-symbol 'read 'read-from-string
        'read-preserving-whitespace 'eval 'load 'compile 'funcall 'apply
        'symbol-function 'fdefinition 'delete-file 'probe-file 'truename
        'rename-file 'ensure-directories-exist 'directory 'proclaim
        'uiop:run-program 'sb-ext:run-program)
  "S-0014 §3.2 madde 4.")

(in-package #:reverse/json-tests/acceptance)

;;; ---------------------------------------------------------------------------
;;; A01 — export yüzeyi ve core kapanışı

(defparameter +expected-exports+
  '("DECODE-REVIEW-PACKAGE" "READ-REVIEW-PACKAGE-FILE" "ENCODE-REVIEW-PACKAGE"
    "WRITE-REVIEW-PACKAGE-FILE" "ENCODE-REPORT-MODEL" "WRITE-REPORT-MODEL-FILE"
    "JSON-ADAPTER-ERROR" "JSON-ADAPTER-ERROR-CODE" "JSON-ADAPTER-ERROR-PATH"
    "JSON-ADAPTER-ERROR-CAUSE"))

(defun external-names (package-name)
  (let ((names '()))
    (do-external-symbols (symbol package-name)
      (pushnew (symbol-name symbol) names :test #'string=))
    (sort names #'string<)))

(deftest export-surface-is-exact-ten
  (ok (equal (external-names "REVERSE-JSON")
             (sort (copy-list +expected-exports+) #'string<))
      "A01 REVERSE-JSON exports exactly the ten contract symbols")
  (ok (every (lambda (name) (fboundp (find-symbol name "REVERSE-JSON")))
             (remove "JSON-ADAPTER-ERROR" +expected-exports+ :test #'string=))
      "A01 nine exported functions are fbound")
  (ok (subtypep 'reverse-json:json-adapter-error 'error)
      "A01 JSON-ADAPTER-ERROR is an error subclass")
  (ok (equal (mapcar #'package-name (package-use-list "REVERSE-JSON"))
             '("COMMON-LISP"))
      "A01 REVERSE-JSON uses only COMMON-LISP")
  (note-acceptance :a01 'export-surface-is-exact-ten))

(deftest core-surface-and-closure-unchanged
  (ok (equal (external-names "REVERSE")
             '("BUILD-REPORT-MODEL" "CLASSIFY-CLAIM" "COMPARE-OBSERVATIONS"
               "DERIVE-DISPLAY-LABEL" "RENDER-REPORT" "SUMMARIZE-TEST-RESULTS"
               "VALIDATE-EVIDENCE-RECORD"))
      "A01 REVERSE exports exactly the seven MANUAL-CORE section 7 symbols")
  (ok (null (asdf:system-depends-on (asdf:find-system "reverse")))
      "A01 reverse dependency closure is empty")
  (ok (equal (asdf:system-depends-on (asdf:find-system "reverse/json"))
             '("reverse" "shasht"))
      "A01 reverse/json depends exactly on reverse and shasht")
  (ok (not (member "shasht/test" (asdf:already-loaded-systems) :test #'string=))
      "A01 shasht/test is not loaded")
  (ok (null (find-package "PARACHUTE"))
      "A01 shasht/test dependency parachute is absent")
  (ok (equal (mapcar #'package-name (package-use-list "REVERSE")) '("COMMON-LISP"))
      "A01 REVERSE uses only COMMON-LISP")
  (note-acceptance :a01 'core-surface-and-closure-unchanged))

;;; ---------------------------------------------------------------------------
;;; A02 — 63 alan satırı (7 + 8 + 17 + 12 + 11 + 8)
;;;
;;; Package satırı: (record key json-type nullability mapping stages
;;;                  stage-value stage-code stage-cause)
;;; Report satırı:  (record key json-type nullability stages r1-mutation
;;;                  r1-cause)

(defparameter +invalid-header+ '(:invalid-report-header))
(defparameter +invalid-claim+ '(:invalid-claim-record))
(defparameter +invalid-evidence+ '(:invalid-evidence-record))
(defparameter +invalid-run+ '(:invalid-verification-run-record))

(defparameter +package-field-rows+
  `((:header "id" :string :non-null "RPT" (:d10 :d12) "" :core-validation ,+invalid-header+)
    (:header "source-kind" :enum :non-null :human (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:header "source-id" :string :non-null "owner" (:d10 :d12) "" :core-validation ,+invalid-header+)
    (:header "review-mode" :enum :non-null :manual (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:header "scope" :string :non-null "demo" (:d10 :d12) "" :core-validation ,+invalid-header+)
    (:header "assumptions" :null-or-string-array :nullable :not-applicable (:d10 :d11 :d12)
     #() :core-validation ,+invalid-header+)
    (:header "title" :string :non-null "Demo" (:d10 :d12) "" :core-validation ,+invalid-header+)
    (:claim "id" :string :non-null "C1" (:d10 :d12) "" :core-validation ,+invalid-claim+)
    (:claim "source-kind" :enum :non-null :human (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:claim "source-id" :string :non-null "owner" (:d10 :d12) "" :core-validation ,+invalid-claim+)
    (:claim "review-mode" :enum :non-null :manual (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:claim "scope" :string :non-null "demo" (:d10 :d12) "" :core-validation ,+invalid-claim+)
    (:claim "assumptions" :null-or-string-array :nullable :not-applicable (:d10 :d11 :d12)
     #() :core-validation ,+invalid-claim+)
    (:claim "statement" :string :non-null "Claim" (:d10 :d12) "" :core-validation ,+invalid-claim+)
    (:claim "evidence-ids" :string-array :non-null #("E1") (:d10 :d12)
     #("") :core-validation ,+invalid-claim+)
    (:evidence "id" :string :non-null "E1" (:d10 :d12) "" :core-validation ,+invalid-evidence+)
    (:evidence "source-kind" :enum :non-null :tool (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "source-id" :string :non-null "runner" (:d10 :d12) ""
     :core-validation ,+invalid-evidence+)
    (:evidence "review-mode" :enum :non-null :manual (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "scope" :string :non-null "demo" (:d10 :d12) "" :core-validation ,+invalid-evidence+)
    (:evidence "assumptions" :null-or-string-array :nullable :not-applicable (:d10 :d11 :d12)
     #() :core-validation ,+invalid-evidence+)
    (:evidence "claim-id" :string :non-null "C1" (:d10 :d12) "" :core-validation ,+invalid-evidence+)
    (:evidence "kind" :enum :non-null :test (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "execution" :enum :non-null :ran (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "verdict" :enum :non-null :supported (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "detail" :string :non-null "ok" (:d10 :d12) nil nil nil)
    (:evidence "artifact-refs" :null-or-string-array :conditional-accepted #() (:d10 :d11 :d12)
     #("/abs") :core-validation ,+invalid-evidence+)
    (:evidence "test-id" :null-or-string :conditional-required "T1" (:d10 :d11 :d12) ""
     :core-validation ,+invalid-evidence+)
    (:evidence "verification-run-id" :null-or-string :conditional-required "RUN1" (:d10 :d11 :d12)
     "" :core-validation ,+invalid-evidence+)
    (:evidence "proof-model" :null-or-string :conditional-accepted :not-applicable (:d10 :d11 :d12)
     "model" :invalid-value ())
    (:evidence "proof-check-kind" :null-or-enum :conditional-accepted :not-applicable
     (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:evidence "assessment-stance" :null-or-enum :conditional-accepted :not-applicable
     (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:run "run-id" :string :non-null "RUN1" (:d10 :d12) "" :core-validation ,+invalid-run+)
    (:run "exact-commit" :string :non-null "0000000000000000000000000000000000000001" (:d10 :d12)
     "x" :core-validation ,+invalid-run+)
    (:run "sbcl-version" :string :non-null "2.6.3" (:d10 :d12) "" :core-validation ,+invalid-run+)
    (:run "platform" :string :non-null "x86-64-linux" (:d10 :d12) "" :core-validation ,+invalid-run+)
    (:run "profile" :enum :non-null :correctness (:d10 :d11 :d12) "bogus" :invalid-value ())
    (:run "fasl-cache-directory" :string :non-null "build/fasl/" (:d10 :d12) "/abs"
     :core-validation ,+invalid-run+)
    (:run "seed" :null-or-integer :nullable :not-applicable (:d10 :d11 :d12) nil nil nil)
    (:run "input-version" :string :non-null "v1" (:d10 :d12) "" :core-validation ,+invalid-run+)
    (:run "configuration-id" :string :non-null "cfg" (:d10 :d12) "" :core-validation ,+invalid-run+)
    (:run "metrics" :any :nullable :not-applicable (:d10 :d11) #() :unsupported-metrics ())
    (:run "exit-code" :integer :non-null 0 (:d10 :d11 :d12) -1 :invalid-value ())
    (:run "failure-code" :null-or-enum :nullable :not-applicable (:d10 :d11 :d12) "bogus"
     :invalid-value ())))

(defparameter +report-field-rows+
  '((:report-model "id" :string :non-null (:r1 :r2) (:id "") (:invalid-report-header))
    (:report-model "source-kind" :enum :non-null (:r1 :r2) (:source-kind :bogus)
     (:invalid-report-header))
    (:report-model "source-id" :string :non-null (:r1 :r2) (:source-id "") (:invalid-report-header))
    (:report-model "review-mode" :enum :non-null (:r1 :r2) (:review-mode :bogus)
     (:invalid-report-header))
    (:report-model "scope" :string :non-null (:r1 :r2) (:scope "") (:invalid-report-header))
    (:report-model "assumptions" :null-or-string-array :nullable (:r1 :r2) (:assumptions #())
     (:invalid-report-header))
    (:report-model "title" :string :non-null (:r1 :r2) (:title "") (:invalid-report-header))
    (:report-model "claims" :claim-array :non-null (:r1 :r2) (:claims (1)) (:invalid-record-type))
    (:report-model "classifications" :classification-array :non-null (:r1 :r2)
     (:classifications (1)) (:invalid-record-type))
    (:report-model "evidence-closure" :evidence-array :non-null (:r1 :r2)
     (:evidence-closure (1)) (:invalid-record-type))
    (:report-model "run-closure" :run-array :non-null (:r1 :r2) (:run-closure (1))
     (:invalid-record-type))
    (:classification "claim-id" :string :non-null (:r1 :r2) (:claim-id "CX")
     (:claim-classification-id-mismatch))
    (:classification "kind-state" :enum :non-null (:r1 :r2) (:kind-state :observation)
     (:classification-mismatch))
    (:classification "execution-state" :enum :non-null (:r1 :r2) (:execution-state :not-run)
     (:classification-mismatch))
    (:classification "verdict-state" :enum :non-null (:r1 :r2) (:verdict-state :unresolved)
     (:classification-mismatch))
    (:classification "context-state" :enum :non-null (:r1 :r2)
     (:context-state :complete-with-assumptions) (:classification-mismatch))
    (:classification "display-label" :enum :non-null (:r1 :r2) (:display-label :observed)
     (:classification-mismatch))
    (:classification "used-evidence-ids" :string-array :non-null (:r1 :r2)
     (:used-evidence-ids #()) (:classification-mismatch))
    (:classification "diagnostics" :diagnostic-array :non-null (:r1 :r2) :diagnostics
     (:classification-mismatch))))

(defun package-row-path (record key)
  (ecase record
    (:header (list "header" key))
    (:claim (list "claims" 0 key))
    (:evidence (list "evidence" 0 key))
    (:run (list "runs" 0 key))))

(defun report-row-path (record key)
  (ecase record
    (:report-model (list "report-model" key))
    (:classification (list "report-model" "classifications" 0 key))))

(defun decode-tree (tree)
  (outcome (reverse-json:decode-review-package (tree-octets tree))))

(defun decoded-slot (outcome record key)
  "Başarılı decode OUTCOME'unda RECORD kaydının KEY slotu."
  (destructuring-bind (header claims evidence runs) (rest outcome)
    (slot-value (ecase record
                  (:header header)
                  (:claim (aref claims 0))
                  (:evidence (aref evidence 0))
                  (:run (aref runs 0)))
                (find-symbol (string-upcase key) "REVERSE"))))

(defun json-type-matches-p (type value)
  (ecase type
    ((:string :enum) (stringp value))
    ((:string-array :claim-array :classification-array :evidence-array :run-array
      :diagnostic-array)
     (and (vectorp value) (not (stringp value))))
    (:null-or-string-array (or (eq value :null) (and (vectorp value) (not (stringp value)))))))

(defun r1-mutated-model (record mutation)
  (let ((model (golden-model)))
    (ecase record
      (:report-model
       (destructuring-bind (slot value) mutation
         (model-with model slot (if (listp value) (copy-list value) value))))
      (:classification
       (if (eq mutation :diagnostics)
           (golden-model-with-classification
            :diagnostics (vector (reverse::%make-diagnostic :id :invalid-record-id
                                                            :not-applicable)))
           (apply #'golden-model-with-classification mutation))))))

(deftest field-table-rows-counted-once
  (ok (= (length +package-field-rows+) 44) "A02 package rows are 7 + 8 + 17 + 12")
  (ok (= (length +report-field-rows+) 19) "A02 report rows are 11 + 8")
  (ok (equal (mapcar (lambda (record)
                       (count record (append +package-field-rows+ +report-field-rows+)
                              :key #'first))
                     '(:header :claim :evidence :run :report-model :classification))
             '(7 8 17 12 11 8))
      "A02 row counts per record table")
  (let ((golden (decode-tree (golden-review-tree)))
        (observed '()))
    (ok (eq (first golden) :ok) "A02 golden package decodes")
    (dolist (row +package-field-rows+)
      (destructuring-bind (record key type nullability mapping stages
                           stage-value stage-code stage-cause) row
        (declare (ignore stages))
        (let* ((path (package-row-path record key))
               (type-outcome (decode-tree (tree-with (golden-review-tree) path :true)))
               (null-outcome (decode-tree (tree-with (golden-review-tree) path :null))))
          ;; JSON türü: D10 wrong-type; metrics D10'dan geçip D11'de durur.
          (ok (equal type-outcome
                     (list :error (if (eq type :any) :unsupported-metrics :wrong-type) path ()))
              "A02 row JSON type fixture")
          (when (eq (first type-outcome) :error)
            (push (third type-outcome) observed))
          ;; Nullability
          (ecase nullability
            (:non-null
             (ok (equal null-outcome (list :error :wrong-type path ()))
                 "A02 row non-null rejects null"))
            ((:nullable :conditional-accepted)
             (ok (and (eq (first null-outcome) :ok)
                      (eq (decoded-slot null-outcome record key)
                          (if (string= key "artifact-refs") reverse::+missing+ :not-applicable)))
                 "A02 row nullable null maps to NA or private missing"))
            (:conditional-required
             (ok (equal null-outcome (list :error :wrong-type path ()))
                 "A02 row conditional required null is D11 wrong-type")))
          ;; Lisp mapping (golden değeri)
          (ok (value-equal (decoded-slot golden record key) mapping)
              "A02 row Lisp mapping of golden value")
          ;; Owning stage'in son kapısı
          (when stage-code
            (ok (equal (decode-tree (tree-with (golden-review-tree) path stage-value))
                       (list :error stage-code path stage-cause))
                "A02 row owning stage fixture")))))
    (dolist (row +report-field-rows+)
      (destructuring-bind (record key type nullability stages mutation cause) row
        (declare (ignore nullability stages))
        (let* ((path (report-row-path record key))
               (result (outcome (reverse-json:encode-report-model
                                 (r1-mutated-model record mutation)))))
          (ok (equal result (list :error :core-validation path cause))
              "A02 report row R1 fixture")
          (when (eq (first result) :error)
            (push (third result) observed))
          (ok (json-type-matches-p
               type (tree-get (golden-report-tree)
                              (ecase record
                                (:report-model (list "report-model" key))
                                (:classification
                                 (list "report-model" "classifications" 0 key)))))
              "A02 report row JSON type in golden tree"))))
    (let ((expected (append (mapcar (lambda (row) (package-row-path (first row) (second row)))
                                    +package-field-rows+)
                            (mapcar (lambda (row) (report-row-path (first row) (second row)))
                                    +report-field-rows+))))
      (ok (= (length observed) 63) "A02 63 observed field paths")
      (ok (= (length (remove-duplicates observed :test #'equal)) 63)
          "A02 each row counted exactly once")
      (ok (null (set-exclusive-or observed expected :test #'equal))
          "A02 observed path set equals the field table")))
  (note-acceptance :a02 'field-table-rows-counted-once))

;;; ---------------------------------------------------------------------------
;;; A20 — input sembol yaratmaz; statik üretim yasakları

(deftest no-symbol-created-from-input
  (let ((key "zz-reverse-json-probe-key")
        (enum "zz-reverse-json-probe-enum")
        (failure "zz-reverse-json-probe-failure"))
    (ok (notany #'symbol-anywhere-p (list key enum failure))
        "A20 probe names are absent before decoding")
    (ok (equal (decode-tree (tree-plus (golden-review-tree) '("header") key "x"))
               (list :error :unknown-field (list "header" key) ()))
        "A20 unknown key is rejected by string path")
    (ok (equal (decode-tree (tree-with (golden-review-tree) '("header" "source-kind") enum))
               (list :error :invalid-value '("header" "source-kind") ()))
        "A20 unknown enum is rejected")
    (ok (equal (decode-tree (tree-with (golden-review-tree) '("runs" 0 "failure-code") failure))
               (list :error :invalid-value '("runs" 0 "failure-code") ()))
        "A20 unknown failure code is rejected")
    (ok (eq (first (decode-tree (tree-with (golden-review-tree) '("header" "title") key))) :ok)
        "A20 probe text as a value decodes")
    (ok (notany #'symbol-anywhere-p (list key enum failure))
        "A20 no symbol was created from input keys or values"))
  (note-acceptance :a20 'no-symbol-created-from-input))

(deftest production-forbidden-operations-static
  (let ((files (production-source-files)))
    (ok (equal (mapcar #'pathname-name files)
               '("package" "condition" "recognizer" "decode" "encode" "file"))
        "A20 reverse/json has exactly the six frozen production files")
    (let ((forms (loop for file in files
                       append (read-source-forms file "REVERSE-JSON"))))
      (ok (plusp (length forms)) "A20 production forms were read with read-eval disabled")
      (let ((symbols (remove-duplicates
                      (loop for form in forms append (form-symbols form)))))
        (ok (null (intersection symbols +production-forbidden-symbols+))
            "A20 no forbidden operator symbol occurs in production forms"))
      (ok (notany (lambda (form)
                    (form-contains-p
                     form (lambda (node)
                            (and (eq (car node) 'declaim)
                                 (form-contains-p
                                  (cdr node) (lambda (inner) (eq (car inner) 'optimize)))))))
                  forms)
          "A20 no declaim carries an optimize declaration")
      (ok (notany (lambda (form)
                    (form-contains-p
                     form (lambda (node) (and (eq (car node) 'safety)
                                              (consp (cdr node))
                                              (eql (cadr node) 0)))))
                  forms)
          "A20 no (safety 0) occurs")
      (ok (equal (remove-if-not (lambda (form) (and (consp form) (eq (car form) 'defpackage)))
                                forms)
                 (list (first forms)))
          "A20 production defines exactly one package, in its first form")))
  (note-acceptance :a20 'production-forbidden-operations-static))

;;; ---------------------------------------------------------------------------
;;; A22 — public argüman kapıları

(defun invalid-argument (index)
  (list :error :invalid-argument (list "argument" index) ()))

(defun call-with-wrong-arity (name arguments)
  "NAME'i yanlış arity ile çağırır; PROGRAM-ERROR ise :program-error,
JSON-ADAPTER-ERROR ise :adapter-error."
  (handler-case (progn (apply (symbol-function name) arguments) :returned)
    (reverse-json:json-adapter-error () :adapter-error)
    (program-error () :program-error)))

(deftest public-argument-gates
  (let* ((directory (scratch-dir "a22-gates"))
         (target (scratch-file directory "never.json"))
         (header (header-record))
         (model (golden-model))
         (logical (logical-pathname "SYS:SRC;CODE;NEVER.LISP"))
         (wild (make-pathname :name :wild :type "json" :defaults directory))
         (designators (list 42 nil (make-string-input-stream "") logical wild directory)))
    ;; decode-review-package, indeks 0
    (dolist (value (list "{}" '(123 125) (vector 123 125) 42 nil))
      (ok (equal (outcome (reverse-json:decode-review-package value)) (invalid-argument 0))
          "A22 decode index 0 gate"))
    ;; read-review-package-file, indeks 0 (filesystem'e dokunmaz)
    (dolist (value designators)
      (ok (equal (outcome (reverse-json:read-review-package-file value)) (invalid-argument 0))
          "A22 reader designator gate"))
    ;; encode-review-package, indeks 0–3
    (ok (equal (outcome (reverse-json:encode-review-package nil #() #() #()))
               (invalid-argument 0))
        "A22 encode-review index 0")
    (ok (equal (outcome (reverse-json:encode-review-package header '() #() #()))
               (invalid-argument 1))
        "A22 encode-review index 1")
    (ok (equal (outcome (reverse-json:encode-review-package header #() 7 #()))
               (invalid-argument 2))
        "A22 encode-review index 2")
    (ok (equal (outcome (reverse-json:encode-review-package header #() #() 3))
               (invalid-argument 3))
        "A22 encode-review index 3")
    (ok (equal (outcome (reverse-json:encode-review-package nil nil nil nil))
               (invalid-argument 0))
        "A22 encode-review first defect wins")
    ;; write-review-package-file, indeks 0–4
    (dolist (value designators)
      (ok (equal (outcome (reverse-json:write-review-package-file value header #() #() #()))
                 (invalid-argument 0))
          "A22 writer designator gate"))
    (ok (equal (outcome (reverse-json:write-review-package-file target nil #() #() #()))
               (invalid-argument 1))
        "A22 write-review index 1")
    (ok (equal (outcome (reverse-json:write-review-package-file target header nil #() #()))
               (invalid-argument 2))
        "A22 write-review index 2")
    (ok (equal (outcome (reverse-json:write-review-package-file target header #() nil #()))
               (invalid-argument 3))
        "A22 write-review index 3")
    (ok (equal (outcome (reverse-json:write-review-package-file target header #() #() nil))
               (invalid-argument 4))
        "A22 write-review index 4")
    (ok (equal (outcome (reverse-json:write-review-package-file 42 nil nil nil nil))
               (invalid-argument 0))
        "A22 write-review designator precedes payload")
    ;; encode-report-model ve write-report-model-file
    (ok (equal (outcome (reverse-json:encode-report-model header)) (invalid-argument 0))
        "A22 encode-report index 0")
    (dolist (value designators)
      (ok (equal (outcome (reverse-json:write-report-model-file value model))
                 (invalid-argument 0))
          "A22 report writer designator gate"))
    (ok (equal (outcome (reverse-json:write-report-model-file target header))
               (invalid-argument 1))
        "A22 write-report index 1")
    (ok (equal (outcome (reverse-json:write-report-model-file 42 nil)) (invalid-argument 0))
        "A22 write-report designator precedes payload")
    (ok (not (scratch-exists-p target)) "A22 no gate failure created the target")
    ;; Arity: Common Lisp çağrı hatası, adapter hatası değil
    (ok (equal (list (call-with-wrong-arity 'reverse-json:decode-review-package '())
                     (call-with-wrong-arity 'reverse-json:read-review-package-file '(1 2))
                     (call-with-wrong-arity 'reverse-json:encode-review-package '(1 2 3))
                     (call-with-wrong-arity 'reverse-json:write-review-package-file '(1 2 3 4))
                     (call-with-wrong-arity 'reverse-json:encode-report-model '())
                     (call-with-wrong-arity 'reverse-json:write-report-model-file '(1)))
               '(:program-error :program-error :program-error :program-error
                 :program-error :program-error))
        "A22 wrong arity is a Common Lisp call error"))
  (note-acceptance :a22 'public-argument-gates))

(deftest writer-gate-order-opens-nothing
  (let* ((directory (scratch-dir "a22-order"))
         (opens 0)
         (counting (lambda (original)
                     (lambda (target) (incf opens) (funcall original target)))))
    (with-writer-fault (reverse-json::%writer-open counting)
      ;; Geçersiz designator + geçersiz payload: designator kazanır.
      (ok (equal (outcome (reverse-json:write-review-package-file 42 nil #() #() #()))
                 (invalid-argument 0))
          "A22 invalid designator and payload: designator wins")
      (ok (equal (outcome (reverse-json:write-report-model-file 42 nil)) (invalid-argument 0))
          "A22 report invalid designator and payload: designator wins")
      ;; Geçerli designator + core-invalid payload: core kusuru kazanır.
      (let ((target (scratch-file directory "core-invalid.json")))
        (ok (equal (outcome (reverse-json:write-review-package-file
                             target (header-record) (vector 42) #() #()))
                   '(:error :core-validation ("claims" 0) (:invalid-record-type)))
            "A22 valid designator and core-invalid package: core defect wins")
        (ok (not (scratch-exists-p target)) "A22 core-invalid package created no target"))
      (let ((target (scratch-file directory "core-invalid-report.json")))
        (ok (equal (outcome (reverse-json:write-report-model-file
                             target (model-with (golden-model) :title "")))
                   '(:error :core-validation ("report-model" "title") (:invalid-report-header)))
            "A22 valid designator and core-invalid model: core defect wins")
        (ok (not (scratch-exists-p target)) "A22 core-invalid model created no target"))
      (let ((target (scratch-file directory "domain-invalid.json")))
        (ok (equal (outcome (reverse-json:write-review-package-file
                             target (header-record :title (format nil "a~Cb" (code-char 0)))
                             (vector (claim-record)) (vector (evidence-record))
                             (vector (run-record))))
                   '(:error :invalid-value ("header" "title") ()))
            "A22 valid designator and E2 defect: no open")
        (ok (not (scratch-exists-p target)) "A22 E2 defect created no target"))
      (ok (= opens 0) "A22 no failing call reached the writer open seam")
      ;; Diş: başarılı yazım open seam'ini tam bir kez çağırır.
      (let ((target (scratch-file directory "valid.json")))
        (ok (eq (first (outcome (apply #'reverse-json:write-review-package-file
                                       target (golden-package))))
                :ok)
            "A22 valid write succeeds")
        (ok (= opens 1) "A22 counting seam observes the one real open")))
    (ok (writer-seams-original-p) "A22 writer seams restored"))
  (note-acceptance :a22 'writer-gate-order-opens-nothing))

(deftest general-vector-octets-rejected
  (ok (equal (outcome (reverse-json:decode-review-package (vector 123 125)))
             (invalid-argument 0))
      "A22 general vector #(123 125) is rejected at index 0")
  (ok (equal (outcome (reverse-json:decode-review-package
                       (make-array 2 :initial-contents '(123 125))))
             (invalid-argument 0))
      "A22 general array with byte contents is rejected")
  (ok (equal (outcome (reverse-json:decode-review-package
                       (make-array 2 :element-type '(unsigned-byte 16)
                                     :initial-contents '(123 125))))
             (invalid-argument 0))
      "A22 unsigned-byte 16 vector is rejected")
  (ok (equal (outcome (reverse-json:decode-review-package
                       (make-array 2 :element-type '(unsigned-byte 8)
                                     :initial-contents '(123 125))))
             '(:error :missing-field ("format") ()))
      "A22 specialized octet vector passes D1")
  (ok (equal (outcome (reverse-json:decode-review-package
                       (make-array 2 :element-type '(unsigned-byte 8) :adjustable t
                                     :fill-pointer 2 :initial-contents '(123 125))))
             '(:error :missing-field ("format") ()))
      "A22 non-simple specialized octet vector passes D1")
  (note-acceptance :a22 'general-vector-octets-rejected))
