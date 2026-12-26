;;;; tests/s2-validation.lisp — S2 kayıt/domain/matris kabul testleri.

(in-package #:reverse/tests/s2)

(defun diagnostic-pairs (vector)
  (loop for diagnostic across vector
        collect (list (reverse::diagnostic-field diagnostic)
                      (reverse::diagnostic-code diagnostic))))

(defun evidence-diagnostic-pairs (record)
  (multiple-value-bind (valid-p diagnostics)
      (reverse:validate-evidence-record record)
    (values valid-p (diagnostic-pairs diagnostics) diagnostics)))

(defun valid-test-record (&key (execution :ran) (verdict :supported)
                            (artifact-refs reverse::+missing+)
                            (test-id "TEST-1") (run-id "R1"))
  (reverse::make-evidence-record
   :id "T1" :source-kind :tool :source-id "runner" :review-mode :manual
   :scope "scope" :assumptions :not-applicable :claim-id "C1" :kind :test
   :execution execution :verdict verdict :detail "test" :artifact-refs artifact-refs
   :test-id test-id :verification-run-id run-id
   :proof-model :not-applicable :proof-check-kind :not-applicable
   :assessment-stance :not-applicable))

(defun valid-model-record (&key (execution :ran) (verdict :inconclusive)
                             (artifact-refs reverse::+missing+)
                             (assessment-stance :uncertain))
  (reverse::make-evidence-record
   :id "M1" :source-kind :model :source-id "model-1" :review-mode :manual
   :scope "scope" :assumptions :not-applicable :claim-id "C1"
   :kind :model-assessment :execution execution :verdict verdict :detail "assessment"
   :artifact-refs artifact-refs :test-id :not-applicable
   :verification-run-id :not-applicable :proof-model :not-applicable
   :proof-check-kind :not-applicable :assessment-stance assessment-stance))

(defun valid-run (&key (run-id "R1")
                        (exact-commit (make-string 40 :initial-element #\a))
                        (sbcl-version "2.6.3") (platform "Linux/X86-64")
                        (profile :correctness) (fasl-cache-directory "build/fasl/correctness/")
                        (seed :not-applicable) (input-version "deps:v1")
                        (configuration-id "s2:inventory") (metrics :not-applicable)
                        (exit-code 0) (failure-code :not-applicable))
  (reverse::make-verification-run-record
   :run-id run-id :exact-commit exact-commit :sbcl-version sbcl-version
   :platform platform :profile profile :fasl-cache-directory fasl-cache-directory
   :seed seed :input-version input-version :configuration-id configuration-id
   :metrics metrics :exit-code exit-code :failure-code failure-code))

(defun backtick-tokens (line)
  (loop with start = 0
        for left = (position #\` line :start start)
        while left
        for right = (position #\` line :start (1+ left))
        while right
        collect (subseq line (1+ left) right)
        do (setf start (1+ right))))

(defun contract-diagnostic-code-name-p (name)
  (or (some (lambda (prefix) (uiop:string-prefix-p prefix name))
            '("missing-" "invalid-" "malformed-" "unsupported-" "duplicate-"))
      (member name
              '("field-must-be-not-applicable" "artifact-refs-required"
                "test-id-required" "verification-run-id-required"
                "proof-model-required" "proof-check-kind-required"
                "assessment-stance-required" "observation-must-be-ran"
                "test-not-run-verdict-invalid" "test-ran-verdict-invalid"
                "proof-not-run-verdict-invalid" "proof-ran-verdict-invalid"
                "proof-assumptions-required" "proof-run-provenance-missing"
                "model-source-kind-required" "model-must-be-ran"
                "model-verdict-invalid" "size-limit-exceeded")
              :test #'string=)))

(defun contract-s2-diagnostic-codes ()
  "§4.1 ile §4.2'nin report-model ilişkisel kodlarından önceki kodlarını okur."
  (let ((inside nil) (codes '()))
    (dolist (line (read-lines (repo-file "contracts/MANUAL-CORE.md")))
      (cond ((string= line "### 4.1 `validate-evidence-record` tanı kodları")
             (setf inside t))
            ((and inside (uiop:string-prefix-p "- Report-model ilişkisel" line))
             (return))
            (inside
             (dolist (token (backtick-tokens line))
               (when (contract-diagnostic-code-name-p token)
                 (pushnew (intern (string-upcase token) :keyword) codes :test #'eq))))))
    (sort codes #'string< :key #'symbol-name)))

;;; S2-C1 (S-0007): kapsam kapısı yalnız yapısal beklenen-tanı verisini sayar.
;;; Bir kod, iki elemanı da keyword olan iki-elemanlı düz bir listenin ikinci
;;; elemanıysa kapsanmıştır: exact beklenen tanının `(:alan :kod)` biçimi.
;;; String, yorum, çıplak keyword argümanı ve önek paylaşan keyword sayılmaz.
;;; Bu dosyada contract kodu içeren iki-keyword'lü liste yalnız beklenen tanı
;;; verisi olarak yazılmalıdır; öz-testler contract dışı `zz-` kodları kullanır.

(defun text-substring-gate (code text)
  "Adlandırılmış mutant checker (73e7802 davranışı): sınırsız alt-dizgi araması."
  (not (null (search (format nil ":~(~A~)" code) text :test #'char=))))

(defun text-token-gate (code text)
  "Adlandırılmış mutant checker (7d02875 davranışı): token-sonu sınırlı metin taraması."
  (let ((needle (format nil ":~(~A~)" code)))
    (loop with start = 0
          for found = (search needle text :start2 start :test #'char=)
          while found
          for end = (+ found (length needle))
          for next = (and (< end (length text)) (char text end))
          when (or (null next)
                   (not (or (alphanumericp next) (char= next #\-))))
            do (return t)
          do (setf start (1+ found))
          finally (return nil))))

(defun read-source-forms (text)
  "TEXT'i hiçbir formu değerlendirmeden okur; üst-düzey IN-PACKAGE yalnız
reader paketini değiştirir."
  (with-standard-io-syntax
    (let ((*read-eval* nil)
          (*package* (find-package '#:reverse/tests/s2))
          (forms '()))
      (with-input-from-string (stream text)
        (loop for form = (read stream nil stream)
              until (eq form stream)
              do (push form forms)
                 (when (and (consp form) (eq (first form) 'cl:in-package))
                   (setf *package*
                         (or (find-package (second form))
                             (error "Bilinmeyen paket: ~S" (second form)))))))
      (nreverse forms))))

(defun expected-pair-codes (tree)
  "TREE içindeki iki-keyword'lü iki-elemanlı düz listelerin ikinci elemanları."
  (let ((codes '()))
    (labels ((walk (node)
               (when (consp node)
                 (when (and (keywordp (first node))
                            (consp (rest node))
                            (keywordp (second node))
                            (null (cddr node)))
                   (pushnew (second node) codes :test #'eq))
                 (loop for cell = node then (cdr cell)
                       while (consp cell)
                       do (walk (car cell))))))
      (walk tree))
    codes))

(defun structured-gate-missing (codes text)
  "CODES içinden TEXT'in yapısal beklenen-tanı verisinde geçmeyenler."
  (let ((present (expected-pair-codes (read-source-forms text))))
    (remove-if (lambda (code) (member code present :test #'eq)) codes)))

(defun text-gate-missing (gate codes text)
  (remove-if (lambda (code) (funcall gate code text)) codes))

(defun remove-all-substrings (needle text)
  "TEXT'ten NEEDLE'ın bütün exact geçişlerini siler; (values metin sayı)."
  (let ((out (make-string-output-stream)) (count 0) (start 0))
    (loop for hit = (search needle text :start2 start :test #'char=)
          while hit
          do (write-string text out :start start :end hit)
             (incf count)
             (setf start (+ hit (length needle))))
    (write-string text out :start start)
    (values (get-output-stream-string out) count)))

(defun synthetic-gate-source (&optional with-exact-pair)
  "Önek çifti, string literal, çıplak keyword argümanı ve yorum içeren sentetik
kaynak; WITH-EXACT-PAIR doğruysa exact `(:zz-field :zz-probe)` verisi eklenir."
  (concatenate 'string
               "(in-package #:reverse/tests/s2)
(list '((:zz-field :zz-probe-state)) \"(:zz-field :zz-probe)\" (list :zz-probe))
; (:zz-field :zz-probe)
"
               (if with-exact-pair "'((:zz-field :zz-probe))" "")))

(defun s2-validation-source ()
  (uiop:read-file-string (repo-file "tests/s2-validation.lisp")))

;;; B24 (S-0021 + A1): bütün 77 contract kodu için gerçek fixture-drop dişi.
;;; Kod ve alan adları string'dir; harita kendi başına yapısal pair sayılmaz.
;;; Her field spec (alan-adı beklenen-geçiş önek) biçimindedir.

(defparameter *coverage-fixture-drop-map*
  '(("artifact-refs-required" ("artifact-refs" 2 ""))
    ("assessment-stance-required" ("assessment-stance" 1 ""))
    ("duplicate-evidence-id" ("evidence-ids" 1 ""))
    ("field-must-be-not-applicable"
     ("assessment-stance" 1 "")
     ("proof-check-kind" 1 "")
     ("proof-model" 1 "")
     ("test-id" 1 "")
     ("verification-run-id" 1 ""))
    ("invalid-artifact-ref" ("artifact-refs" 9 ""))
    ("invalid-assessment-stance" ("assessment-stance" 1 ""))
    ("invalid-assumptions" ("assumptions" 1 ""))
    ("invalid-claim-id" ("claim-id" 1 ""))
    ("invalid-configuration-id" ("configuration-id" 3 ""))
    ("invalid-detail" ("detail" 1 ""))
    ("invalid-evidence-id" ("evidence-ids" 1 ""))
    ("invalid-evidence-kind" ("kind" 1 ""))
    ("invalid-execution" ("execution" 1 ""))
    ("invalid-exit-code" ("exit-code" 2 ""))
    ("invalid-failure-code" ("failure-code" 2 ""))
    ("invalid-input-version" ("input-version" 3 ""))
    ("invalid-metrics" ("metrics" 2 ""))
    ("invalid-proof-check-kind" ("proof-check-kind" 1 ""))
    ("invalid-proof-model" ("proof-model" 1 ""))
    ("invalid-record-id" ("id" 2 ""))
    ("invalid-review-mode" ("review-mode" 1 ""))
    ("invalid-run-id" ("run-id" 2 ""))
    ("invalid-scope" ("scope" 1 ""))
    ("invalid-seed" ("seed" 1 ""))
    ("invalid-source-identity" ("source-id" 2 ""))
    ("invalid-source-kind" ("source-kind" 1 ""))
    ("invalid-statement" ("statement" 1 ""))
    ("invalid-test-id" ("test-id" 1 ""))
    ("invalid-title" ("title" 1 ""))
    ("invalid-verdict" ("verdict" 1 ""))
    ("invalid-verification-run-id" ("verification-run-id" 1 ""))
    ("malformed-exact-commit" ("exact-commit" 2 ""))
    ("malformed-fasl-cache-directory" ("fasl-cache-directory" 3 ""))
    ("malformed-platform" ("platform" 3 ""))
    ("malformed-profile" ("profile" 2 ""))
    ("malformed-sbcl-version" ("sbcl-version" 3 ""))
    ("missing-assumptions" ("assumptions" 4 ""))
    ("missing-claim-id" ("claim-id" 1 ""))
    ("missing-configuration-id" ("configuration-id" 1 ""))
    ("missing-detail" ("detail" 1 ""))
    ("missing-evidence-ids" ("evidence-ids" 1 ""))
    ("missing-evidence-kind" ("kind" 1 ""))
    ("missing-exact-commit" ("exact-commit" 1 ""))
    ("missing-execution" ("execution" 3 ""))
    ("missing-exit-code" ("exit-code" 1 ""))
    ("missing-failure-code" ("failure-code" 1 ""))
    ("missing-fasl-cache-directory" ("fasl-cache-directory" 1 ""))
    ("missing-input-version" ("input-version" 1 ""))
    ("missing-metrics" ("metrics" 1 ""))
    ("missing-platform" ("platform" 1 ""))
    ("missing-profile" ("profile" 1 ""))
    ("missing-record-id" ("id" 3 ""))
    ("missing-review-mode" ("review-mode" 3 ""))
    ("missing-run-id" ("run-id" 1 ""))
    ("missing-sbcl-version" ("sbcl-version" 1 ""))
    ("missing-scope" ("scope" 3 ""))
    ("missing-seed" ("seed" 1 ""))
    ("missing-source-identity" ("source-id" 3 ""))
    ("missing-source-kind" ("source-kind" 4 ""))
    ("missing-statement" ("statement" 1 ""))
    ("missing-title" ("title" 1 ""))
    ("missing-verdict" ("verdict" 2 ""))
    ("model-must-be-ran" ("record" 1 ""))
    ("model-source-kind-required" ("record" 1 ""))
    ("model-verdict-invalid" ("record" 1 ""))
    ("observation-must-be-ran" ("record" 2 ""))
    ("proof-assumptions-required" ("record" 1 ""))
    ("proof-check-kind-required" ("proof-check-kind" 1 ""))
    ("proof-model-required" ("proof-model" 1 ""))
    ("proof-not-run-verdict-invalid" ("record" 1 ""))
    ("proof-ran-verdict-invalid" ("record" 1 ""))
    ("proof-run-provenance-missing" ("record" 3 ""))
    ("size-limit-exceeded" ("record" 1 "'"))
    ("test-id-required" ("test-id" 1 ""))
    ("test-not-run-verdict-invalid" ("record" 1 ""))
    ("test-ran-verdict-invalid" ("record" 1 ""))
    ("verification-run-id-required" ("verification-run-id" 2 ""))))

(defun fixture-drop-keyword (name)
  (intern (string-upcase name) :keyword))

(defun coverage-fixture-drop-problems ()
  (let* ((codes (contract-s2-diagnostic-codes))
         (source (s2-validation-source))
         (map-codes (mapcar (lambda (entry) (fixture-drop-keyword (first entry)))
                            *coverage-fixture-drop-map*))
         (needle-count (loop for entry in *coverage-fixture-drop-map*
                             sum (length (rest entry))))
         (occurrence-total
           (loop for entry in *coverage-fixture-drop-map*
                 sum (loop for spec in (rest entry) sum (second spec))))
         (baseline-missing (structured-gate-missing codes source))
         (problems '()))
    (unless (equal map-codes codes)
      (push (list :map-codes :expected codes :actual map-codes) problems))
    (unless (= needle-count 81)
      (push (list :needle-count :expected 81 :actual needle-count) problems))
    (unless (= occurrence-total 129)
      (push (list :occurrence-total :expected 129 :actual occurrence-total) problems))
    (unless (null baseline-missing)
      (push (list :baseline-missing :expected nil :actual baseline-missing) problems))
    (dolist (entry *coverage-fixture-drop-map*)
      (destructuring-bind (code-name &rest specs) entry
        (let ((code (fixture-drop-keyword code-name))
              (dropped source))
          (dolist (spec specs)
            (destructuring-bind (field-name expected-count prefix) spec
              (let ((needle (format nil "~A(:~A :~A)" prefix field-name code-name)))
                (multiple-value-bind (next actual-count)
                    (remove-all-substrings needle dropped)
                  (unless (= actual-count expected-count)
                    (push (list :remove-count
                                :code code
                                :field (fixture-drop-keyword field-name)
                                :expected expected-count
                                :actual actual-count)
                          problems))
                  (setf dropped next)))))
          (let ((actual (structured-gate-missing codes dropped))
                (expected (list code)))
            (unless (equal actual expected)
              (push (list :missing-after-drop
                          :code code
                          :expected expected
                          :actual actual)
                    problems))))))
    (nreverse problems)))

(defun coverage-fixture-drop-problem-receipt (problems)
  (with-standard-io-syntax
    (let ((*print-pretty* nil)
          (*print-circle* nil)
          (*print-case* :downcase))
      (format nil "B24-PROBLEMS/1~C~S" #\Tab problems))))

(defun structure-slot-names (name)
  (mapcar (lambda (slot)
            (string-downcase (symbol-name (sb-mop:slot-definition-name slot))))
          (sb-mop:class-slots (find-class name))))

(defun first-table-fields (heading)
  "Contract section HEADING'in ilk Markdown tablosunun Alan sütununu okur."
  (let ((inside nil) (table nil) (fields '()))
    (dolist (line (read-lines (repo-file "contracts/MANUAL-CORE.md")))
      (cond ((string= line heading) (setf inside t))
            ((and inside (uiop:string-prefix-p "### " line)) (return))
            ((and inside (uiop:string-prefix-p "| Alan" line)) (setf table t))
            ((and table (uiop:string-prefix-p "| `" line))
             (let ((end (position #\` line :start 3)))
               (push (subseq line 3 end) fields)))
            ((and table fields (not (uiop:string-prefix-p "|" line))) (return))))
    (nreverse fields)))

(deftest record-slot-inventory-matches-contract
  (let* ((common (first-table-fields "### 3.1 Ortak başlık"))
         (evidence (append common (first-table-fields "### 3.2 `evidence-record`")))
         (claim (append common (first-table-fields "### 3.3 `claim-record`")))
         (run (first-table-fields "### 3.4 `verification-run-record`"))
         (classification (first-table-fields "### 3.5 `classification-record`"))
         (report-extra (first-table-fields "### 3.6 `report-model`")))
    (ok (equal evidence (structure-slot-names 'reverse::evidence-record)))
    (ok (equal claim (structure-slot-names 'reverse::claim-record)))
    (ok (equal run (structure-slot-names 'reverse::verification-run-record)))
    (ok (equal classification (structure-slot-names 'reverse::classification-record)))
    (ok (equal (append common '("title"))
               (structure-slot-names 'reverse::report-header)))
    (ok (equal (append common report-extra)
               (structure-slot-names 'reverse::report-model)))))

(deftest public-validator-shape-and-fresh-results
  (ok (signals (reverse:validate-evidence-record 42) 'reverse::invalid-record-type))
  (multiple-value-bind (valid-a diagnostics-a)
      (reverse:validate-evidence-record (fresh-observation))
    (multiple-value-bind (valid-b diagnostics-b)
        (reverse:validate-evidence-record (fresh-observation))
      (ok (eq valid-a t))
      (ok (eq valid-b t))
      (ok (typep diagnostics-a 'simple-vector))
      (ok (zerop (length diagnostics-a)))
      (ok (not (eq diagnostics-a diagnostics-b))))))

(deftest default-evidence-has-exact-missing-sequence
  (multiple-value-bind (valid diagnostics)
      (reverse:validate-evidence-record (reverse::make-evidence-record))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:id :missing-record-id)
                 (:source-kind :missing-source-kind)
                 (:source-id :missing-source-identity)
                 (:review-mode :missing-review-mode)
                 (:scope :missing-scope)
                 (:assumptions :missing-assumptions)
                 (:claim-id :missing-claim-id)
                 (:kind :missing-evidence-kind)
                 (:execution :missing-execution)
                 (:verdict :missing-verdict)
                 (:detail :missing-detail))))))

(deftest common-fields-and-review-modes
  ;; B10 S2 (S-0028): `manual`, `single` ve `panel` desteklenir; kapalı enum
  ;; dışı `:bogus` fail-closed `invalid-review-mode`dur. B24 kapısı review-mode
  ;; alan/kod çiftini başka testte sayar; bu test o çifti literal yazmaz.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation :id "" :source-kind :bogus :source-id ""
                          :review-mode :panel :scope "" :assumptions #()))
    (declare (ignore valid))
    (ok (equal pairs
               '((:id :invalid-record-id)
                 (:source-kind :invalid-source-kind)
                 (:source-id :invalid-source-identity)
                 (:scope :invalid-scope)
                 (:assumptions :invalid-assumptions)))))
  (dolist (mode '(:manual :single :panel))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs (fresh-observation :review-mode mode :scope " "))
      (ok valid)
      (ok (null pairs))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs (fresh-observation :review-mode :bogus :scope " "))
    (ok (null valid))
    (ok (equal pairs (list (list :review-mode :invalid-review-mode))))))

(defun b09-claim (review-mode &key (statement (copy-seq "Q")))
  (reverse::make-claim-record
   :id (copy-seq "C1") :source-kind :model :source-id (copy-seq "M1")
   :review-mode review-mode :scope (copy-seq "scope") :assumptions :not-applicable
   :statement statement :evidence-ids (vector (copy-seq "E1"))))

(defun b09-header (review-mode &key (title (copy-seq "T")))
  (reverse::make-report-header
   :id (copy-seq "R1") :source-kind :model :source-id (copy-seq "M1")
   :review-mode review-mode :scope (copy-seq "scope") :assumptions :not-applicable
   :title title))

(defun review-mode-validator-rows ()
  "(validator kurucu beklenen-geçerlilik) satırları; kurucu tek MODE argümanı alır."
  (list (list #'reverse:validate-evidence-record
              (lambda (mode) (fresh-observation :review-mode mode)) t)
        (list #'reverse:validate-evidence-record
              (lambda (mode) (fresh-observation :review-mode mode :scope "")) nil)
        (list #'reverse::validate-claim-record #'b09-claim t)
        (list #'reverse::validate-claim-record
              (lambda (mode) (b09-claim mode :statement reverse::+missing+)) nil)
        (list #'reverse::validate-report-header #'b09-header t)
        (list #'reverse::validate-report-header
              (lambda (mode) (b09-header mode :title reverse::+missing+)) nil)))

(deftest single-review-mode-validates-like-manual
  ;; B09 S2 (S-0026): `single` her validator'da `manual` ile aynı geçerlilik ve
  ;; tanı vektörünü verir; geçersiz girdide residual `unsupported-review-mode`
  ;; kalmaz. Exact `[missing-statement]` vektörü s3 12.16e3/e4'tedir. B10 S2'de
  ;; üç mode ve `:bogus` negatifi `common-fields-and-review-modes` içindedir.
  ;; Bu test B24 kapısının saydığı alan/kod çiftlerini literal olarak yazmaz.
  (let ((rows (review-mode-validator-rows)))
    (dolist (row rows)
      (destructuring-bind (validator make expected-valid) row
        (destructuring-bind (manual single)
            (loop for mode in '(:manual :single)
                  collect (multiple-value-bind (valid diagnostics)
                              (funcall validator (funcall make mode))
                            (list valid (diagnostic-pairs diagnostics))))
          (ok (equal manual single))
          (ok (eq (first single) expected-valid))
          (ok (eq (null (second single)) expected-valid))
          (ok (notany (lambda (pair) (eq (second pair) :unsupported-review-mode))
                      (second single))))))))

(deftest panel-review-mode-validates-like-manual
  ;; B10 S2 (S-0028), MANUAL §2.1.2: `panel` her validator'da `manual` ile aynı
  ;; geçerlilik ve tanı vektörünü verir; geçersiz girdide emekli kod kalmaz.
  ;; Bu test B24 kapısının saydığı alan/kod çiftlerini literal olarak yazmaz.
  (dolist (row (review-mode-validator-rows))
    (destructuring-bind (validator make expected-valid) row
      (destructuring-bind (manual panel)
          (loop for mode in '(:manual :panel)
                collect (multiple-value-bind (valid diagnostics)
                            (funcall validator (funcall make mode))
                          (list valid (diagnostic-pairs diagnostics))))
        (ok (equal manual panel))
        (ok (eq (first panel) expected-valid))
        (ok (eq (null (second panel)) expected-valid))))))

(deftest matrix-r-na-o-and-cross-rules
  ;; A2 R3: execution missing, observation R artifact yine denetlenir.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation :execution reverse::+missing+
                          :artifact-refs reverse::+missing+))
    (ok (null valid))
    (ok (equal pairs
               '((:execution :missing-execution)
                 (:artifact-refs :artifact-refs-required)
                 (:record :observation-must-be-ran)))))
  ;; NA missing, domain tanısı değil field-must-be-not-applicable üretir.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation :test-id reverse::+missing+))
    (ok (null valid))
    (ok (equal pairs '((:test-id :field-must-be-not-applicable)))))
  ;; Test/model O artifact missing olabilir.
  (ok (nth-value 0 (reverse:validate-evidence-record (valid-test-record))))
  (ok (nth-value 0 (reverse:validate-evidence-record (valid-model-record))))
  ;; Proof not-run O artifact; C alanları NA.
  (let ((record (fresh-proof :execution :not-run :verdict :unresolved
                             :assumptions :not-applicable
                             :artifact-refs reverse::+missing+
                             :verification-run-id :not-applicable
                             :proof-check-kind :not-applicable)))
    (ok (nth-value 0 (reverse:validate-evidence-record record)))))

(deftest matrix-empty-na-and-wrong-type-cells
  ;; Observation R: empty vector ve NA required; wrong expected type invalid.
  (dolist (value (list #() :not-applicable))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs (fresh-observation :artifact-refs value))
      (ok (null valid))
      (ok (equal pairs '((:artifact-refs :artifact-refs-required))))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs (fresh-observation :artifact-refs ""))
    (ok (null valid))
    (ok (equal pairs '((:artifact-refs :invalid-artifact-ref)))))
  ;; Test O: missing/empty geçerli; NA geçersiz. Test-id ve run-id R boş/NA'da required.
  (ok (nth-value 0 (reverse:validate-evidence-record
                    (valid-test-record :artifact-refs #()))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (valid-test-record :artifact-refs :not-applicable :run-id :not-applicable))
    (ok (null valid))
    (ok (equal pairs
               '((:artifact-refs :invalid-artifact-ref)
                 (:verification-run-id :verification-run-id-required)))))
  (let ((record (reverse::make-evidence-record
                 :id "T1" :source-kind :tool :source-id "tool" :review-mode :manual
                 :scope "scope" :assumptions :not-applicable :claim-id "C1"
                 :kind :test :execution :ran :verdict :supported :detail ""
                 :artifact-refs #() :test-id "" :verification-run-id ""
                 :proof-model :not-applicable :proof-check-kind :not-applicable
                 :assessment-stance :not-applicable)))
    (multiple-value-bind (valid pairs) (evidence-diagnostic-pairs record)
      (ok (null valid))
      (ok (equal pairs
                 '((:test-id :test-id-required)
                   (:verification-run-id :verification-run-id-required))))))
  ;; Model R stance: NA required; artifact O'da nested eleman invalid.
  (let ((record (reverse::make-evidence-record
                 :id "M1" :source-kind :model :source-id "model" :review-mode :manual
                 :scope "scope" :assumptions :not-applicable :claim-id "C1"
                 :kind :model-assessment :execution :ran :verdict :inconclusive
                 :detail "" :artifact-refs (vector #("nested"))
                 :test-id :not-applicable :verification-run-id :not-applicable
                 :proof-model :not-applicable :proof-check-kind :not-applicable
                 :assessment-stance :not-applicable)))
    (multiple-value-bind (valid pairs) (evidence-diagnostic-pairs record)
      (ok (null valid))
      (ok (equal pairs
                 '((:artifact-refs :invalid-artifact-ref)
                   (:assessment-stance :assessment-stance-required)))))))

(deftest independent-cross-rules-overlap
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-proof :assumptions reverse::+missing+))
    (ok (null valid))
    (ok (equal pairs
               '((:assumptions :missing-assumptions)
                 (:record :proof-assumptions-required)))))
  (let ((record (reverse::make-evidence-record
                 :id "M1" :source-kind reverse::+missing+ :source-id "model"
                 :review-mode :manual :scope "scope" :assumptions :not-applicable
                 :claim-id "C1" :kind :model-assessment
                 :execution reverse::+missing+ :verdict reverse::+missing+
                 :detail "" :artifact-refs reverse::+missing+
                 :test-id :not-applicable :verification-run-id :not-applicable
                 :proof-model :not-applicable :proof-check-kind :not-applicable
                 :assessment-stance :uncertain)))
    (multiple-value-bind (valid pairs) (evidence-diagnostic-pairs record)
      (ok (null valid))
      (ok (equal pairs
                 '((:source-kind :missing-source-kind)
                   (:execution :missing-execution)
                   (:verdict :missing-verdict)
                   (:record :model-must-be-ran)
                   (:record :model-source-kind-required)
                   (:record :model-verdict-invalid)))))))

(deftest a2-provenance-exact-fixtures
  ;; R1: human provenance run-id dolu olsa da kaybolmaz; yalnız NA hücresi.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-proof :source-kind :human :source-id "H1"
                    :proof-check-kind :human-check :verification-run-id "R1"))
    (ok (null valid))
    (ok (equal pairs
               '((:verification-run-id :field-must-be-not-applicable)))))
  ;; R2: invalid check-kind alan tanısı + bağımsız provenance tanısı.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs (fresh-proof :proof-check-kind :foo))
    (ok (null valid))
    (ok (equal pairs
               '((:proof-check-kind :invalid-proof-check-kind)
                 (:record :proof-run-provenance-missing)))))
  ;; R4: eleman sayısı değil, bütün PATH domain'i gerekir.
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-proof :artifact-refs (vector (copy-seq "../x"))))
    (ok (null valid))
    (ok (equal pairs
               '((:artifact-refs :invalid-artifact-ref)
                 (:record :proof-run-provenance-missing))))))

(deftest previously-unasserted-evidence-diagnostic-codes
  (flet ((expect (record expected)
           (multiple-value-bind (valid pairs) (evidence-diagnostic-pairs record)
             (ok (null valid))
             (ok (equal pairs expected)))))
    (expect (valid-test-record :execution :not-run :verdict :supported
                               :run-id :not-applicable)
            '((:record :test-not-run-verdict-invalid)))
    (expect (valid-test-record :execution :ran :verdict :unresolved)
            '((:record :test-ran-verdict-invalid)))
    (expect (fresh-proof :execution :not-run :verdict :supported
                         :assumptions :not-applicable
                         :artifact-refs reverse::+missing+
                         :verification-run-id :not-applicable
                         :proof-check-kind :not-applicable)
            '((:record :proof-not-run-verdict-invalid)))
    (expect (fresh-proof :verdict :unresolved)
            '((:record :proof-ran-verdict-invalid)))
    (expect (fresh-proof :proof-check-kind :not-applicable
                         :verification-run-id :not-applicable)
            '((:proof-check-kind :proof-check-kind-required)
              (:record :proof-run-provenance-missing)))
    (expect (fresh-proof :proof-model "")
            '((:proof-model :proof-model-required)))
    (expect (fresh-proof :proof-model 42)
            '((:proof-model :invalid-proof-model)))
    (expect (fresh-observation :kind :bogus)
            '((:kind :invalid-evidence-kind)))
    (expect (fresh-observation :claim-id 42)
            '((:claim-id :invalid-claim-id)))
    (expect (fresh-observation :execution :bogus)
            '((:execution :invalid-execution)
              (:record :observation-must-be-ran)))
    (expect (fresh-observation :verdict :bogus)
            '((:verdict :invalid-verdict)))
    (expect (fresh-observation :review-mode :bogus)
            '((:review-mode :invalid-review-mode)))
    (expect (fresh-observation :proof-model "M")
            '((:proof-model :field-must-be-not-applicable)))
    (expect (fresh-observation :proof-check-kind :checker-run)
            '((:proof-check-kind :field-must-be-not-applicable)))
    (expect (fresh-observation :assessment-stance :supports)
            '((:assessment-stance :field-must-be-not-applicable)))
    (expect (valid-test-record :test-id 42)
            '((:test-id :invalid-test-id)))
    (expect (valid-test-record :run-id 42)
            '((:verification-run-id :invalid-verification-run-id)))
    (expect (valid-model-record :assessment-stance :bogus)
            '((:assessment-stance :invalid-assessment-stance)))))

(deftest hostile-artifact-structures-terminate
  (let ((circular (make-array 1))
        (nested (vector (vector (copy-seq "a")))))
    (setf (aref circular 0) circular)
    (dolist (bad (list circular nested))
      (multiple-value-bind (valid pairs)
          (evidence-diagnostic-pairs (fresh-observation :artifact-refs bad))
        (ok (null valid))
        (ok (equal pairs '((:artifact-refs :invalid-artifact-ref))))))))

(deftest path-and-per-field-boundaries
  (dolist (path '("E1" "a/b" "a\\b"))
    (ok (nth-value 0
                   (reverse:validate-evidence-record
                    (fresh-observation :artifact-refs (vector (copy-seq path)))))))
  (dolist (path '("" "/a" "a//b" "a/" "./a" "a/../b" "../../etc/passwd"))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs
         (fresh-observation :artifact-refs (vector (copy-seq path))))
      (ok (null valid))
      (ok (equal pairs '((:artifact-refs :invalid-artifact-ref))))))
  (let ((nul-path (concatenate 'string "a" (string #\Null) "b")))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs
         (fresh-observation :artifact-refs (vector nul-path)))
      (ok (null valid))
      (ok (equal pairs '((:artifact-refs :invalid-artifact-ref))))))
  (ok (nth-value 0
                 (reverse:validate-evidence-record
                  (fresh-observation
                   :artifact-refs (vector (make-string 4096 :initial-element #\p))))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation
        :artifact-refs (vector (make-string 4097 :initial-element #\p))))
    (ok (null valid))
    (ok (equal pairs '((:artifact-refs :invalid-artifact-ref)))))
  (ok (nth-value 0
                 (reverse:validate-evidence-record
                  (fresh-observation :id (make-string 256 :initial-element #\i)))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation :id (make-string 257 :initial-element #\i)))
    (ok (null valid))
    (ok (equal pairs '((:id :invalid-record-id)))))
  (ok (nth-value 0
                 (reverse:validate-evidence-record
                  (fresh-observation :detail (make-string 65536 :initial-element #\d)))))
  (multiple-value-bind (valid pairs)
      (evidence-diagnostic-pairs
       (fresh-observation :detail (make-string 65537 :initial-element #\d)))
    (ok (null valid))
    (ok (equal pairs '((:detail :invalid-detail))))))

(deftest non-utf8-string-is-invalid
  (let ((surrogate (string (code-char #xD800))))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs (fresh-observation :source-id surrogate))
      (ok (null valid))
      (ok (equal pairs '((:source-id :invalid-source-identity)))))))

(deftest collection-and-aggregate-boundaries
  (let ((limit (make-array 4096 :initial-element "a"))
        (over (make-array 4097 :initial-element "a")))
    (ok (nth-value 0
                   (reverse:validate-evidence-record
                    (fresh-observation :artifact-refs limit))))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs (fresh-observation :artifact-refs over))
      (ok (null valid))
      (ok (equal pairs '((:artifact-refs :invalid-artifact-ref))))))
  ;; Her assumptions elemanı kendi TEXT+ sınırında; toplam kayıt sınırı aşılır.
  (let ((assumptions (make-array 4096)))
    (dotimes (index 4096)
      (setf (aref assumptions index) (make-string 256 :initial-element #\a)))
    (multiple-value-bind (valid pairs)
        (evidence-diagnostic-pairs (fresh-observation :assumptions assumptions))
      (ok (null valid))
      (ok (equal (car (last pairs)) '(:record :size-limit-exceeded))))))

(deftest claim-invalid-and-duplicate-ids-coexist
  (let ((claim (reverse::make-claim-record
                :id "C1" :source-kind :human :source-id "H1" :review-mode :manual
                :scope "scope" :assumptions :not-applicable :statement "statement"
                :evidence-ids (vector "" "E1" "E1"))))
    (multiple-value-bind (valid diagnostics) (reverse::validate-claim-record claim)
      (ok (null valid))
      (ok (equal (diagnostic-pairs diagnostics)
                 '((:evidence-ids :duplicate-evidence-id)
                   (:evidence-ids :invalid-evidence-id)))))))

(deftest run-record-domains-and-nan
  (ok (nth-value 0 (reverse::validate-run-record (valid-run))))
  (let ((nan (sb-kernel:make-double-float #x7ff80000 0)))
    (multiple-value-bind (valid diagnostics)
        (reverse::validate-run-record
         (valid-run :metrics (vector (vector :value nan))))
      (ok (null valid))
      (ok (equal (diagnostic-pairs diagnostics) '((:metrics :invalid-metrics))))))
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-run-record
       (valid-run :exact-commit "ABC" :platform "" :profile :fast
                  :fasl-cache-directory "../fasl" :seed 1.5
                  :metrics (vector (vector :x 1) (vector :x 2))))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:exact-commit :malformed-exact-commit)
                 (:platform :malformed-platform)
                 (:profile :malformed-profile)
                 (:fasl-cache-directory :malformed-fasl-cache-directory)
                 (:seed :invalid-seed)
                 (:metrics :invalid-metrics))))))

(deftest previously-unasserted-private-diagnostic-codes
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-claim-record
       (reverse::make-claim-record
        :id "C1" :source-kind :human :source-id "H1" :review-mode :manual
        :scope "scope" :assumptions :not-applicable :statement ""
        :evidence-ids #()))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics) '((:statement :invalid-statement)))))
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-report-header
       (reverse::make-report-header
        :id "RP1" :source-kind :human :source-id "H1" :review-mode :manual
        :scope "scope" :assumptions :not-applicable :title ""))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics) '((:title :invalid-title)))))
  (flet ((expect-run (record expected)
           (multiple-value-bind (valid diagnostics)
               (reverse::validate-run-record record)
             (ok (null valid))
             (ok (equal (diagnostic-pairs diagnostics) expected)))))
    (expect-run (valid-run :run-id (make-string 257 :initial-element #\r))
                '((:run-id :invalid-run-id)))
    (expect-run (valid-run :sbcl-version "")
                '((:sbcl-version :malformed-sbcl-version)))
    (expect-run (valid-run :input-version "")
                '((:input-version :invalid-input-version)))
    (expect-run (valid-run :configuration-id "")
                '((:configuration-id :invalid-configuration-id)))
    (expect-run (valid-run :exit-code :not-applicable)
                '((:exit-code :invalid-exit-code)))
    (expect-run (valid-run :failure-code 42)
                '((:failure-code :invalid-failure-code)))))

(deftest run-text-bounds-and-not-applicable-domains
  (let ((over (make-string 65537 :initial-element #\x)))
    (dolist (case `(((:sbcl-version ,over) (:sbcl-version :malformed-sbcl-version))
                    ((:platform ,over) (:platform :malformed-platform))
                    ((:input-version ,over) (:input-version :invalid-input-version))
                    ((:configuration-id ,over)
                     (:configuration-id :invalid-configuration-id))))
      (destructuring-bind ((key value) expected) case
        (multiple-value-bind (valid diagnostics)
            (reverse::validate-run-record (apply #'valid-run (list key value)))
          (ok (null valid))
          (ok (equal (diagnostic-pairs diagnostics) (list expected)))))))
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-run-record
       (valid-run :run-id :not-applicable :exact-commit :not-applicable
                  :sbcl-version :not-applicable :platform :not-applicable
                  :profile :not-applicable :fasl-cache-directory :not-applicable
                  :input-version :not-applicable :configuration-id :not-applicable
                  :exit-code :not-applicable :failure-code 42))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:run-id :invalid-run-id)
                 (:exact-commit :malformed-exact-commit)
                 (:sbcl-version :malformed-sbcl-version)
                 (:platform :malformed-platform)
                 (:profile :malformed-profile)
                 (:fasl-cache-directory :malformed-fasl-cache-directory)
                 (:input-version :invalid-input-version)
                 (:configuration-id :invalid-configuration-id)
                 (:exit-code :invalid-exit-code)
                 (:failure-code :invalid-failure-code))))))

(deftest run-text-fields-cannot-reach-aggregate-limit
  ;; Bütün run TEXT alanları kendi üst sınırındayken toplam 1 MiB'a erişemez.
  (ok (< (+ 256 40 65536 65536 4096 65536 65536) 1048577)))

(deftest a3-directory-path-domain
  (dolist (path '("build/fasl/correctness" "build/fasl/correctness/"))
    (ok (nth-value 0
                   (reverse::validate-run-record
                    (valid-run :fasl-cache-directory path)))))
  (dolist (path (list "build/fasl/correctness//" "/build/fasl/x/" "./build/"
                      "build/../x/" "/"
                      (concatenate 'string (make-string 4096 :initial-element #\x)
                                   "/")))
    (multiple-value-bind (valid diagnostics)
        (reverse::validate-run-record (valid-run :fasl-cache-directory path))
      (ok (null valid))
      (ok (equal (diagnostic-pairs diagnostics)
                 '((:fasl-cache-directory :malformed-fasl-cache-directory)))))))

(deftest private-shape-validators
  (let ((header (reverse::make-report-header
                 :id "RP1" :source-kind :human :source-id "H1" :review-mode :manual
                 :scope "scope" :assumptions :not-applicable :title "Report")))
    (ok (nth-value 0 (reverse::validate-report-header header)))))

(deftest private-validator-missing-codes
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-claim-record (reverse::make-claim-record))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:id :missing-record-id) (:source-kind :missing-source-kind)
                 (:source-id :missing-source-identity)
                 (:review-mode :missing-review-mode) (:scope :missing-scope)
                 (:assumptions :missing-assumptions)
                 (:statement :missing-statement)
                 (:evidence-ids :missing-evidence-ids)))))
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-run-record (reverse::make-verification-run-record))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:run-id :missing-run-id) (:exact-commit :missing-exact-commit)
                 (:sbcl-version :missing-sbcl-version) (:platform :missing-platform)
                 (:profile :missing-profile)
                 (:fasl-cache-directory :missing-fasl-cache-directory)
                 (:seed :missing-seed) (:input-version :missing-input-version)
                 (:configuration-id :missing-configuration-id)
                 (:metrics :missing-metrics) (:exit-code :missing-exit-code)
                 (:failure-code :missing-failure-code)))))
  (multiple-value-bind (valid diagnostics)
      (reverse::validate-report-header (reverse::make-report-header))
    (ok (null valid))
    (ok (equal (diagnostic-pairs diagnostics)
               '((:id :missing-record-id) (:source-kind :missing-source-kind)
                 (:source-id :missing-source-identity)
                 (:review-mode :missing-review-mode) (:scope :missing-scope)
                 (:assumptions :missing-assumptions) (:title :missing-title))))))

(deftest production-input-remains-unchanged
  (ok (null (input-mutation-mismatches #'production-validation-producer))))

(deftest mutation-checker-detects-case-and-assumptions-changes
  (ok (record-mutation-mismatches #'case-only-mutation-producer
                                  (fresh-observation)))
  (ok (record-mutation-mismatches #'assumptions-mutation-producer
                                  (fresh-proof))))

(deftest contract-diagnostic-code-coverage-gate
  (let ((codes (contract-s2-diagnostic-codes)))
    (ok (= (length codes) 77))
    (ok (null (structured-gate-missing codes (s2-validation-source))))))

(deftest coverage-gate-synthetic-masking-classes
  ;; GATE-PREFIX-MATCH ve G1 sınıfları aynı sentetik girdide ayrılır.
  (let ((codes (list :zz-probe :zz-probe-state))
        (source (synthetic-gate-source)))
    (ok (equal (structured-gate-missing codes source) (list :zz-probe)))
    (ok (null (text-gate-missing #'text-substring-gate codes source)))
    (ok (null (text-gate-missing #'text-token-gate codes source)))
    (ok (null (structured-gate-missing codes (synthetic-gate-source t))))))

(deftest coverage-fixture-drop
  (let ((problems (coverage-fixture-drop-problems)))
    (ok (null problems)
        (coverage-fixture-drop-problem-receipt problems))))

(deftest classification-validation-codes-are-absent
  ;; S-0018: classification kaydının sekiz doğrulama kodu kaldırıldı. Adlar
  ;; burada yalnız string olarak yazılır; iki-keyword çifti olarak yazılmaz.
  (let ((names '("invalid-kind-state" "invalid-execution-state"
                 "invalid-verdict-state" "invalid-context-state"
                 "invalid-display-label" "invalid-used-evidence-id"
                 "duplicate-used-evidence-id" "invalid-diagnostics"))
        (sources (directory
                  (merge-pathnames
                   (make-pathname :directory '(:relative "src" :wild-inferiors)
                                  :name :wild :type "lisp")
                   (asdf:system-source-directory "reverse")))))
    (ok (notany (lambda (line)
                  (intersection names (backtick-tokens line) :test #'string=))
                (read-lines (repo-file "contracts/MANUAL-CORE.md"))))
    (ok (= (length sources) 33))
    (ok (null (loop for source in sources
                    for text = (uiop:read-file-string source)
                    append (remove-if-not (lambda (name) (text-token-gate name text))
                                          names))))
    (ok (notany (lambda (name) (find-symbol name "REVERSE"))
                '("VALIDATE-CLASSIFICATION-RECORD" "DIAGNOSTIC-PAYLOAD-VALID-P"
                  "+DISPLAY-LABELS+")))))

;;; Mutant suite paketleri aynı checker'ı yalnız producer değiştirerek çağırır.

(in-package #:reverse/tests/s2-validator-drop-red)
(deftest validator-diagnostic-drop-red-001
  (ok (null (reverse/tests/s2:diagnostic-producer-mismatches
             #'reverse/tests/s2:drop-diagnostic-producer))))

(in-package #:reverse/tests/s2-validator-drop-green)
(deftest validator-diagnostic-drop-green-001
  (ok (null (reverse/tests/s2:diagnostic-producer-mismatches
             #'reverse/tests/s2:production-diagnostic-producer))))

(in-package #:reverse/tests/s2-input-mutation-red)
(deftest input-mutation-red-001
  (ok (null (reverse/tests/s2:input-mutation-mismatches
             #'reverse/tests/s2:mutation-validation-producer))))

(in-package #:reverse/tests/s2-input-mutation-green)
(deftest input-mutation-green-001
  (ok (null (reverse/tests/s2:input-mutation-mismatches
             #'reverse/tests/s2:production-validation-producer))))
