;;;; src/json/decode.lisp — review-package decode hattı D1–D13 ve core kusur
;;;; eşlemesi.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §4, §6, §7.2, §8.1–8.2, §9. Enum
;;;; eşlemesi literal string→literal keyword tablolarıdır; input'tan sembol
;;;; üretilmez veya aranmaz. Raw shasht değeri caller'a verilmez.

(in-package #:reverse-json)

;;; ---------------------------------------------------------------------------
;;; Literal tablolar (contract §6.1)

(defparameter +source-kind-table+
  '(("human" . :human) ("model" . :model) ("tool" . :tool) ("system" . :system)))

(defparameter +review-mode-table+
  '(("manual" . :manual) ("single" . :single) ("panel" . :panel)))

(defparameter +evidence-kind-table+
  '(("observation" . :observation) ("test" . :test) ("proof" . :proof)
    ("model-assessment" . :model-assessment)))

(defparameter +execution-table+
  '(("not-run" . :not-run) ("ran" . :ran)))

(defparameter +verdict-table+
  '(("unresolved" . :unresolved) ("supported" . :supported)
    ("contradicted" . :contradicted) ("inconclusive" . :inconclusive)))

(defparameter +assessment-stance-table+
  '(("supports" . :supports) ("contradicts" . :contradicts) ("uncertain" . :uncertain)))

(defparameter +proof-check-kind-table+
  '(("checker-run" . :checker-run) ("human-check" . :human-check)))

(defparameter +profile-table+
  '(("correctness" . :correctness) ("measurement" . :measurement)))

(defparameter +failure-code-table+
  '(("bad-arguments" . :bad-arguments) ("dirty-worktree" . :dirty-worktree)
    ("git-unavailable" . :git-unavailable) ("load-failed" . :load-failed)
    ("dependency-path-violation" . :dependency-path-violation)
    ("policy-probe-failed" . :policy-probe-failed) ("tests-failed" . :tests-failed)
    ("binutils-inconsistent" . :binutils-inconsistent)))

(defun %table-keyword (string table)
  (cdr (assoc string table :test #'string=)))

;;; ---------------------------------------------------------------------------
;;; Şema alan tabloları (contract §4.1–4.4); D10 JSON türleri

(defparameter +top-level-keys+ '("format" "header" "claims" "evidence" "runs"))

(defparameter +common-field-types+
  '(("id" :string) ("source-kind" :string) ("source-id" :string)
    ("review-mode" :string) ("scope" :string) ("assumptions" :null-or-string-array)))

(defparameter +header-field-types+
  (append +common-field-types+ '(("title" :string))))

(defparameter +claim-field-types+
  (append +common-field-types+
          '(("statement" :string) ("evidence-ids" :string-array))))

(defparameter +evidence-field-types+
  (append +common-field-types+
          '(("claim-id" :string) ("kind" :string) ("execution" :string)
            ("verdict" :string) ("detail" :string)
            ("artifact-refs" :null-or-string-array) ("test-id" :null-or-string)
            ("verification-run-id" :null-or-string) ("proof-model" :null-or-string)
            ("proof-check-kind" :null-or-string)
            ("assessment-stance" :null-or-string))))

(defparameter +run-field-types+
  '(("run-id" :string) ("exact-commit" :string) ("sbcl-version" :string)
    ("platform" :string) ("profile" :string) ("fasl-cache-directory" :string)
    ("seed" :null-or-integer) ("input-version" :string)
    ("configuration-id" :string) ("metrics" :any) ("exit-code" :integer)
    ("failure-code" :null-or-string)))

;;; ---------------------------------------------------------------------------
;;; Parsed JSON gösterimi (shasht :alist/:vector, :true/:false/:null)

(defun %json-null-p (value) (eq value :null))
(defun %json-object-p (value) (listp value))
(defun %json-array-p (value) (and (vectorp value) (not (stringp value))))

(defun %json-type-ok-p (type value)
  (ecase type
    (:string (stringp value))
    (:null-or-string (or (%json-null-p value) (stringp value)))
    (:integer (integerp value))
    (:null-or-integer (or (%json-null-p value) (integerp value)))
    (:string-array (and (%json-array-p value) (every #'stringp value)))
    (:null-or-string-array
     (or (%json-null-p value)
         (and (%json-array-p value) (every #'stringp value))))
    (:any t)))

(defun %member-value (object key)
  "OBJECT alist'inde KEY'in değeri; D7 sonrası key'ler tekildir."
  (cdr (assoc key object :test #'string=)))

(defun %path-vector (list)
  (coerce list 'simple-vector))

(defun %path-fail (code path-list)
  (%fail code (%path-vector path-list)))

;;; ---------------------------------------------------------------------------
;;; D3 — strict UTF-8 ve byte round-trip (contract §7.2)

(defun %utf8-first-invalid (octets)
  "OCTETS'te geçerli UTF-8 önekini ilk bozan octet'in offset'i. Son dizi EOF'ta
eksikse eksik dizinin başlangıcı. Bütün input geçerliyse NIL. RFC 3629 kuralları:
overlong, surrogate ve U+10FFFF üstü geçersizdir."
  (let ((length (length octets))
        (index 0))
    (loop
      (when (>= index length) (return nil))
      (let* ((lead (aref octets index))
             (ranges
               (cond ((< lead #x80) '())
                     ((<= #xC2 lead #xDF) '((#x80 . #xBF)))
                     ((= lead #xE0) '((#xA0 . #xBF) (#x80 . #xBF)))
                     ((or (<= #xE1 lead #xEC) (<= #xEE lead #xEF))
                      '((#x80 . #xBF) (#x80 . #xBF)))
                     ((= lead #xED) '((#x80 . #x9F) (#x80 . #xBF)))
                     ((= lead #xF0) '((#x90 . #xBF) (#x80 . #xBF) (#x80 . #xBF)))
                     ((<= #xF1 lead #xF3) '((#x80 . #xBF) (#x80 . #xBF) (#x80 . #xBF)))
                     ((= lead #xF4) '((#x80 . #x8F) (#x80 . #xBF) (#x80 . #xBF)))
                     (t (return index)))))
        (loop for range in ranges
              for position from (1+ index)
              do (when (>= position length) (return-from %utf8-first-invalid index))
                 (unless (<= (car range) (aref octets position) (cdr range))
                   (return-from %utf8-first-invalid position)))
        (incf index (1+ (length ranges)))))))

(defun %decode-utf8 (octets)
  "D3: contract'ın exact çağrısı; condition ilk geçersiz octette `invalid-utf8`.
Başarılı decode yeniden encode edilip input'la bayt bayt karşılaştırılır."
  (let ((text (handler-case (sb-ext:octets-to-string octets :external-format :utf-8)
                (sb-int:character-decoding-error ()
                  (let ((offset (%utf8-first-invalid octets)))
                    (unless offset
                      (error "D3 iç invariantı: SBCL decode reddetti, strict tarayıcı kabul etti."))
                    (%fail :invalid-utf8 (%byte-path offset)))))))
    (let ((difference (mismatch (sb-ext:string-to-octets text :external-format :utf-8)
                                octets)))
      (when difference
        (%fail :invalid-utf8 (%byte-path difference))))
    text))

;;; ---------------------------------------------------------------------------
;;; D6 — exact shasht çağrısı ve defense mapping (contract §8.2)

(defvar *shasht-call-count* 0
  "S-0014 §3.2: her `%d6-parse` çağrısında shasht'tan önce tam 1 artar.")

(defvar *invariant-breach-count* 0
  "S-0014 §3.2: her D6 defense hit'inde tam 1 artar.")

(defun %d6-breach (code path)
  (incf *invariant-breach-count*)
  (%fail code path))

(defun %d6-parse (text)
  "D6: D5'in kabul ettiği decoded TEXT'i contract §8.2'deki exact ayarla parse
eder. D5'te erişilemeyen shasht condition'ları total tabloyla eşlenir; raw
condition sızmaz. Handler yalnız shasht çağrısını kapsar."
  (incf *shasht-call-count*)
  (with-input-from-string (input text)
    (handler-case
        (shasht:read-json* :stream input :eof-error t :single-value t
                           :object-format :alist :array-format :vector
                           :true-value :true :false-value :false :null-value :null
                           :float-format 'double-float :level 16 :length 4097)
      (shasht:shasht-read-level-exceeded ()
        (%d6-breach :depth-limit (vector)))
      (shasht:shasht-read-length-exceeded ()
        (%d6-breach :collection-limit (vector)))
      (shasht:shasht-invalid-char ()
        (%d6-breach :invalid-json (%byte-path 0)))
      (end-of-file ()
        (%d6-breach :invalid-json (%byte-path 0)))
      (error ()
        (%d6-breach :invalid-json (%byte-path 0))))))

;;; ---------------------------------------------------------------------------
;;; D7 — duplicate key (depth-first, input encounter order)

(defun %d7-duplicates (value path)
  (cond ((%json-object-p value)
         (let ((seen (make-hash-table :test #'equal)))
           (dolist (member value)
             (let ((key (car member)))
               (when (gethash key seen)
                 (%path-fail :duplicate-key (append path (list key))))
               (setf (gethash key seen) t)
               (%d7-duplicates (cdr member) (append path (list key)))))))
        ((%json-array-p value)
         (dotimes (index (length value))
           (%d7-duplicates (aref value index) (append path (list index)))))))

;;; ---------------------------------------------------------------------------
;;; D9 — format

(defun %d9-format (root)
  (let ((member (assoc "format" root :test #'string=)))
    (cond ((null member) (%path-fail :missing-field '("format")))
          ((not (stringp (cdr member))) (%path-fail :wrong-type '("format")))
          ((not (string= (cdr member) "reverse-review-package/1"))
           (%fail :unknown-format (vector "format"))))))

;;; ---------------------------------------------------------------------------
;;; D10 — schema: tür, unknown key (input sırası), missing key (kanonik sıra),
;;; alan türleri (kanonik sıra); array artan indeks.

(defun %d10-keys (object path canonical-keys)
  (dolist (member object)
    (unless (member (car member) canonical-keys :test #'string=)
      (%path-fail :unknown-field (append path (list (car member))))))
  (dolist (key canonical-keys)
    (unless (assoc key object :test #'string=)
      (%path-fail :missing-field (append path (list key))))))

(defun %d10-record (value path field-types)
  (unless (%json-object-p value)
    (%path-fail :wrong-type path))
  (%d10-keys value path (mapcar #'first field-types))
  (dolist (entry field-types)
    (unless (%json-type-ok-p (second entry) (%member-value value (first entry)))
      (%path-fail :wrong-type (append path (list (first entry)))))))

(defun %d10-record-array (value key field-types)
  (unless (%json-array-p value)
    (%path-fail :wrong-type (list key)))
  (dotimes (index (length value))
    (%d10-record (aref value index) (list key index) field-types)))

(defun %d10-schema (root)
  (%d10-keys root '() +top-level-keys+)
  (%d10-record (%member-value root "header") '("header") +header-field-types+)
  (%d10-record-array (%member-value root "claims") "claims" +claim-field-types+)
  (%d10-record-array (%member-value root "evidence") "evidence" +evidence-field-types+)
  (%d10-record-array (%member-value root "runs") "runs" +run-field-types+))

;;; ---------------------------------------------------------------------------
;;; D11 — adapter değer kapıları (contract §4.3, §8.1 madde 11)

(defun %d11-enum (object key table path)
  (unless (%table-keyword (%member-value object key) table)
    (%path-fail :invalid-value (append path (list key)))))

(defun %d11-nullable-enum (object key table path)
  (let ((value (%member-value object key)))
    (unless (or (%json-null-p value) (%table-keyword value table))
      (%path-fail :invalid-value (append path (list key))))))

(defun %d11-common (object path)
  (%d11-enum object "source-kind" +source-kind-table+ path)
  (%d11-enum object "review-mode" +review-mode-table+ path))

(defun %d11-evidence (object path)
  ;; Alt-geçiş 1: kanonik alan sırasında broad değer kapıları.
  (%d11-common object path)
  (%d11-enum object "kind" +evidence-kind-table+ path)
  (%d11-enum object "execution" +execution-table+ path)
  (%d11-enum object "verdict" +verdict-table+ path)
  (%d11-nullable-enum object "proof-check-kind" +proof-check-kind-table+ path)
  (%d11-nullable-enum object "assessment-stance" +assessment-stance-table+ path)
  ;; Alt-geçiş 2: koşullu nullability matrisi, exact bağımlılık sırası.
  (let* ((kind (%table-keyword (%member-value object "kind") +evidence-kind-table+))
         (ran (eq (%table-keyword (%member-value object "execution") +execution-table+)
                  :ran))
         (check-kind (%member-value object "proof-check-kind")))
    (labels ((field-path (key) (append path (list key)))
             (require-value (key)
               (when (%json-null-p (%member-value object key))
                 (%path-fail :wrong-type (field-path key))))
             (require-null (key)
               (unless (%json-null-p (%member-value object key))
                 (%path-fail :invalid-value (field-path key))))
             (require-nonempty-artifacts ()
               (let ((value (%member-value object "artifact-refs")))
                 (when (%json-null-p value)
                   (%path-fail :wrong-type (field-path "artifact-refs")))
                 (when (zerop (length value))
                   (%path-fail :invalid-value (field-path "artifact-refs"))))))
      ;; artifact-refs
      (case kind
        (:observation (require-nonempty-artifacts))
        (:proof (when ran (require-nonempty-artifacts))))
      ;; test-id
      (if (eq kind :test) (require-value "test-id") (require-null "test-id"))
      ;; proof-model
      (if (eq kind :proof) (require-value "proof-model") (require-null "proof-model"))
      ;; proof-check-kind
      (if (and (eq kind :proof) ran)
          (require-value "proof-check-kind")
          (require-null "proof-check-kind"))
      ;; assessment-stance
      (if (eq kind :model-assessment)
          (require-value "assessment-stance")
          (require-null "assessment-stance"))
      ;; verification-run-id
      (if (or (and (eq kind :test) ran)
              (and (eq kind :proof) ran
                   (eq (%table-keyword check-kind +proof-check-kind-table+) :checker-run)))
          (require-value "verification-run-id")
          (require-null "verification-run-id")))))

(defun %d11-run (object path)
  (%d11-enum object "profile" +profile-table+ path)
  (let ((seed (%member-value object "seed")))
    (unless (or (%json-null-p seed) (<= +signed-64-min+ seed +signed-64-max+))
      (%path-fail :invalid-value (append path (list "seed")))))
  (unless (%json-null-p (%member-value object "metrics"))
    (%path-fail :unsupported-metrics (append path (list "metrics"))))
  (unless (<= 0 (%member-value object "exit-code") 2147483647)
    (%path-fail :invalid-value (append path (list "exit-code"))))
  (%d11-nullable-enum object "failure-code" +failure-code-table+ path))

(defun %d11-values (root)
  (%d11-common (%member-value root "header") '("header"))
  (let ((claims (%member-value root "claims")))
    (dotimes (index (length claims))
      (%d11-common (aref claims index) (list "claims" index))))
  (let ((evidence (%member-value root "evidence")))
    (dotimes (index (length evidence))
      (%d11-evidence (aref evidence index) (list "evidence" index))))
  (let ((runs (%member-value root "runs")))
    (dotimes (index (length runs))
      (%d11-run (aref runs index) (list "runs" index)))))

;;; ---------------------------------------------------------------------------
;;; D12 — private kayıt kurulumu (D11 sonrası değerler domain içindedir)

(defun %copy-string (string)
  "Fresh simple-string kopya."
  (let ((copy (make-string (length string))))
    (replace copy string)
    copy))

(defun %string-vector (array)
  (map 'simple-vector #'%copy-string array))

(defun %na-or-string (value)
  (if (%json-null-p value) :not-applicable (%copy-string value)))

(defun %na-or-keyword (value table)
  (if (%json-null-p value) :not-applicable (%table-keyword value table)))

(defun %assumptions-value (value)
  (if (%json-null-p value) :not-applicable (%string-vector value)))

(defun %build-header (object)
  (flet ((field (key) (%member-value object key)))
    (reverse::make-report-header
     :id (%copy-string (field "id"))
     :source-kind (%table-keyword (field "source-kind") +source-kind-table+)
     :source-id (%copy-string (field "source-id"))
     :review-mode (%table-keyword (field "review-mode") +review-mode-table+)
     :scope (%copy-string (field "scope"))
     :assumptions (%assumptions-value (field "assumptions"))
     :title (%copy-string (field "title")))))

(defun %build-claim (object)
  (flet ((field (key) (%member-value object key)))
    (reverse::make-claim-record
     :id (%copy-string (field "id"))
     :source-kind (%table-keyword (field "source-kind") +source-kind-table+)
     :source-id (%copy-string (field "source-id"))
     :review-mode (%table-keyword (field "review-mode") +review-mode-table+)
     :scope (%copy-string (field "scope"))
     :assumptions (%assumptions-value (field "assumptions"))
     :statement (%copy-string (field "statement"))
     :evidence-ids (%string-vector (field "evidence-ids")))))

(defun %build-evidence (object)
  (flet ((field (key) (%member-value object key)))
    (reverse::make-evidence-record
     :id (%copy-string (field "id"))
     :source-kind (%table-keyword (field "source-kind") +source-kind-table+)
     :source-id (%copy-string (field "source-id"))
     :review-mode (%table-keyword (field "review-mode") +review-mode-table+)
     :scope (%copy-string (field "scope"))
     :assumptions (%assumptions-value (field "assumptions"))
     :claim-id (%copy-string (field "claim-id"))
     :kind (%table-keyword (field "kind") +evidence-kind-table+)
     :execution (%table-keyword (field "execution") +execution-table+)
     :verdict (%table-keyword (field "verdict") +verdict-table+)
     :detail (%copy-string (field "detail"))
     ;; Contract §4.3: null yalnız bu alanda private missing'e dönüşür.
     :artifact-refs (if (%json-null-p (field "artifact-refs"))
                        reverse::+missing+
                        (%string-vector (field "artifact-refs")))
     :test-id (%na-or-string (field "test-id"))
     :verification-run-id (%na-or-string (field "verification-run-id"))
     :proof-model (%na-or-string (field "proof-model"))
     :proof-check-kind (%na-or-keyword (field "proof-check-kind") +proof-check-kind-table+)
     :assessment-stance (%na-or-keyword (field "assessment-stance")
                                        +assessment-stance-table+))))

(defun %build-run (object)
  (flet ((field (key) (%member-value object key)))
    (reverse::make-verification-run-record
     :run-id (%copy-string (field "run-id"))
     :exact-commit (%copy-string (field "exact-commit"))
     :sbcl-version (%copy-string (field "sbcl-version"))
     :platform (%copy-string (field "platform"))
     :profile (%table-keyword (field "profile") +profile-table+)
     :fasl-cache-directory (%copy-string (field "fasl-cache-directory"))
     :seed (if (%json-null-p (field "seed")) :not-applicable (field "seed"))
     :input-version (%copy-string (field "input-version"))
     :configuration-id (%copy-string (field "configuration-id"))
     :metrics :not-applicable
     :exit-code (field "exit-code")
     :failure-code (%na-or-keyword (field "failure-code") +failure-code-table+))))

;;; ---------------------------------------------------------------------------
;;; Core path sözlükleri ve cause eşlemesi (contract §9.2–9.5)

(defun %keyword-key (keyword)
  "Trusted core field keyword'ünün JSON key'i (lowercase-hyphen)."
  (string-downcase (symbol-name keyword)))

(defun %root-prefix (dictionary)
  (if (eq dictionary :report) (list "report-model") '()))

(defun %header-path (dictionary)
  (if (eq dictionary :report) (list "report-model") (list "header")))

(defun %collection-key (dictionary collection)
  (ecase collection
    (:claims "claims")
    (:classifications "classifications")
    (:evidence (if (eq dictionary :report) "evidence-closure" "evidence"))
    (:runs (if (eq dictionary :report) "run-closure" "runs"))))

(defun %collection-path (dictionary collection)
  (append (%root-prefix dictionary) (list (%collection-key dictionary collection))))

(defun %record-path (dictionary collection index)
  (append (%collection-path dictionary collection) (list index)))

(defun %field-path (record-path field)
  "Contract §9.4: `:record` pseudo-field'ı path'e eleman eklemez."
  (if (eq field :record)
      record-path
      (append record-path (list (%keyword-key field)))))

(defun %diagnostic-path (record-path diagnostics)
  (if (zerop (length diagnostics))
      record-path
      (%field-path record-path (reverse::diagnostic-field (aref diagnostics 0)))))

(defun %core-fail (path-list cause-list)
  (%fail :core-validation (%path-vector path-list) (%path-vector cause-list)))

(defun %header-diagnostics (header)
  (nth-value 1 (reverse::validate-report-header header)))

(defun %identity-index (records accessor-type identity)
  "RECORDS içinde id'si IDENTITY olan ilk kaydın indeksi."
  (position-if (lambda (record)
                 (ecase accessor-type
                   (:evidence (and (reverse::evidence-record-p record)
                                   (reverse::identity= (reverse::evidence-record-id record)
                                                       identity)))
                   (:run (and (reverse::verification-run-record-p record)
                              (reverse::identity= (reverse::verification-run-record-run-id
                                                   record)
                                                  identity)))))
               records))

(defun %required-index (index)
  (or index (error "Core path iç invariantı: kusurlu kayıt bulunamadı.")))

(defun %failing-claim-index (claims evidence runs)
  "Build'in claim döngüsünde condition sinyalleyen ilk claim'in indeksi;
`classify-claim` saf olduğu için aynı girdilerle yeniden sınanır."
  (%required-index
   (dotimes (index (length claims) nil)
     (when (handler-case (progn (reverse:classify-claim (aref claims index) evidence runs)
                                nil)
             (reverse::manual-contract-error () t))
       (return index)))))

(defun %second-identity-path (dictionary identity header claims evidence runs)
  "Global-id sırasında (header → claims → evidence → runs) IDENTITY'nin ikinci
geçtiği yerin path'i."
  (let ((seen 0))
    (flet ((visit (value path)
             (when (reverse::identity= value identity)
               (incf seen)
               (when (= seen 2)
                 (return-from %second-identity-path path)))))
      (visit (reverse::report-header-id header)
             (append (%header-path dictionary) (list "id")))
      (dotimes (index (length claims))
        (visit (reverse::claim-record-id (aref claims index))
               (append (%record-path dictionary :claims index) (list "id"))))
      (dotimes (index (length evidence))
        (visit (reverse::evidence-record-id (aref evidence index))
               (append (%record-path dictionary :evidence index) (list "id"))))
      (dotimes (index (length runs))
        (visit (reverse::verification-run-record-run-id (aref runs index))
               (append (%record-path dictionary :runs index) (list "run-id"))))))
  (error "Core path iç invariantı: ikinci kimlik bulunamadı."))

(defun %first-invalid-record-path (dictionary header claims evidence runs)
  "Contract §9.4: ilk beklenen record/collection path'i."
  (unless (reverse::report-header-p header)
    (return-from %first-invalid-record-path (%header-path dictionary)))
  (loop for (collection vector predicate)
          in (list (list :claims claims #'reverse::claim-record-p)
                   (list :evidence evidence #'reverse::evidence-record-p)
                   (list :runs runs #'reverse::verification-run-record-p))
        do (unless (vectorp vector)
             (return-from %first-invalid-record-path
               (%collection-path dictionary collection)))
           (let ((index (position-if-not predicate vector)))
             (when index
               (return-from %first-invalid-record-path
                 (%record-path dictionary collection index)))))
  (error "Core path iç invariantı: geçersiz kayıt bulunamadı."))

(defun %claim-reference-path (dictionary claims evidence runs evidence-id)
  (let* ((claim-index (%failing-claim-index claims evidence runs))
         (ids (reverse::claim-record-evidence-ids (aref claims claim-index))))
    (append (%record-path dictionary :claims claim-index)
            (list "evidence-ids"
                  (%required-index
                   (position-if (lambda (value) (reverse::identity= value evidence-id))
                                ids))))))

(defun %direct-location (code payload dictionary header claims evidence runs)
  "Contract §9.4: direct/nested core condition'ının mantıksal path'i. PAYLOAD,
core'un `condition-payload-vector` biçimidir."
  (flet ((evidence-path (identity)
           (%record-path dictionary :evidence
                         (%required-index (%identity-index evidence :evidence identity))))
         (run-path (identity)
           (%record-path dictionary :runs
                         (%required-index (%identity-index runs :run identity))))
         (claim-path ()
           (%record-path dictionary :claims (%failing-claim-index claims evidence runs))))
    (ecase code
      (:invalid-record-type
       (%first-invalid-record-path dictionary header claims evidence runs))
      (:size-limit-exceeded
       (%collection-path dictionary (svref payload 0)))
      (:global-id-collision
       (%second-identity-path dictionary (svref payload 0) header claims evidence runs))
      (:invalid-claim-record
       (%diagnostic-path (claim-path) (svref payload 0)))
      ((:unknown-evidence-reference :evidence-claim-mismatch)
       (%claim-reference-path dictionary claims evidence runs (svref payload 0)))
      (:invalid-evidence-record
       (%diagnostic-path (evidence-path (svref payload 0)) (svref payload 1)))
      (:incomplete-verification-run
       (if (zerop (length (svref payload 2)))
           (append (evidence-path (svref payload 0)) (list "verification-run-id"))
           (%diagnostic-path (run-path (svref payload 1)) (svref payload 2))))
      ((:malformed-verification-run-stamp :invalid-verification-run-record)
       (%diagnostic-path (run-path (svref payload 1)) (svref payload 2)))
      ((:test-run-verdict-mismatch :proof-run-verdict-mismatch)
       (append (evidence-path (svref payload 0)) (list "verification-run-id")))
      (:proof-context-mismatch
       (evidence-path (svref payload 0)))
      (:invalid-panel-participant-count
       (append (%header-path dictionary) (list "review-mode")))
      (:duplicate-panel-assessment
       (append (evidence-path (svref payload 0)) (list "source-id"))))))

(defparameter +shape-collections+
  '((:claims . :claims) (:classifications . :classifications)
    (:evidence-closure . :evidence) (:run-closure . :runs)))

(defun %relational-location (code field payload dictionary header claims evidence runs
                             classifications)
  "Contract §9.4: `invalid-report-model` tek-diagnostic biçiminin path'i."
  (flet ((shape-collection () (cdr (assoc field +shape-collections+))))
    (ecase code
      (:invalid-record-type
       (if (integerp payload)
           (%record-path dictionary (shape-collection) payload)
           (%collection-path dictionary (shape-collection))))
      (:size-limit-exceeded
       (%collection-path dictionary (shape-collection)))
      (:global-id-collision
       (%second-identity-path dictionary (svref payload 0) header claims evidence runs))
      ((:orphan-evidence-record :evidence-closure-mismatch)
       (%record-path dictionary :evidence (svref payload 1)))
      ((:unreferenced-run-record :run-closure-mismatch)
       (%record-path dictionary :runs (svref payload 1)))
      (:unknown-run-reference
       (append (%record-path
                dictionary :evidence
                (%required-index
                 (position-if (lambda (record)
                                (reverse::identity=
                                 (reverse::evidence-record-verification-run-id record)
                                 (svref payload 1)))
                              evidence)))
               (list "verification-run-id")))
      (:claim-classification-count-mismatch
       (%collection-path dictionary :classifications))
      (:claim-classification-id-mismatch
       (append (%record-path
                dictionary :classifications
                (%required-index
                 (dotimes (index (length classifications) nil)
                   (unless (reverse::identity=
                            (reverse::classification-record-claim-id
                             (aref classifications index))
                            (reverse::claim-record-id (aref claims index)))
                     (return index)))))
               (list "claim-id")))
      (:classification-mismatch
       (append (%record-path
                dictionary :classifications
                (%required-index
                 (position-if (lambda (record)
                                (reverse::identity=
                                 (reverse::classification-record-claim-id record)
                                 (svref payload 0)))
                              classifications)))
               (list (%keyword-key (svref payload 1))))))))

(defun %direct-condition-p (condition)
  "Re-derivation allowlist'indeki 15 condition sınıfı."
  (typep condition '(or reverse::invalid-record-type reverse::size-limit-exceeded
                     reverse::global-id-collision
                     reverse::invalid-claim-record reverse::unknown-evidence-reference
                     reverse::evidence-claim-mismatch reverse::invalid-evidence-record
                     reverse::incomplete-verification-run
                     reverse::malformed-verification-run-stamp
                     reverse::invalid-verification-run-record
                     reverse::test-run-verdict-mismatch
                     reverse::proof-run-verdict-mismatch
                     reverse::proof-context-mismatch
                     reverse::invalid-panel-participant-count
                     reverse::duplicate-panel-assessment)))

(defun %build-failure (condition header claims evidence runs)
  "D13/E1: `build-report-model` condition'ını package sözlüğüyle
`core-validation`a çevirir. Bilinmeyen core condition'ı aynen yeniden sinyallenir."
  (typecase condition
    (reverse::invalid-report-header
     (%core-fail (%diagnostic-path (%header-path :package)
                                   (reverse::invalid-report-header-diagnostics condition))
                 (list :invalid-report-header)))
    (reverse::invalid-report-model
     (let ((diagnostic (aref (reverse::invalid-report-model-diagnostics condition) 0)))
       (%core-fail (%relational-location (reverse::diagnostic-code diagnostic)
                                         (reverse::diagnostic-field diagnostic)
                                         (reverse::diagnostic-payload diagnostic)
                                         :package header claims evidence runs #())
                   (list (reverse::diagnostic-code diagnostic)))))
    (t
     (unless (%direct-condition-p condition)
       (error condition))
     (let ((code (reverse::rederivation-condition-code condition)))
       (%core-fail (%direct-location code (reverse::condition-payload-vector condition)
                                     :package header claims evidence runs)
                   (list code))))))

(defun %build-gate (header claims evidence runs)
  "D13/E1: MANUAL-CORE §7.4 exact sırası."
  (handler-case (reverse:build-report-model header claims evidence runs)
    (reverse::manual-contract-error (condition)
      (%build-failure condition header claims evidence runs))))

;;; ---------------------------------------------------------------------------
;;; D12 — kayıt doğrulaması

(defun %d12-validate (header claims evidence runs)
  (multiple-value-bind (valid diagnostics) (reverse::validate-report-header header)
    (unless valid
      (%core-fail (%diagnostic-path (%header-path :package) diagnostics)
                  (list :invalid-report-header))))
  (dotimes (index (length claims))
    (multiple-value-bind (valid diagnostics) (reverse::validate-claim-record (aref claims index))
      (unless valid
        (%core-fail (%diagnostic-path (%record-path :package :claims index) diagnostics)
                    (list :invalid-claim-record)))))
  (dotimes (index (length evidence))
    (multiple-value-bind (valid diagnostics)
        (reverse:validate-evidence-record (aref evidence index))
      (unless valid
        (%core-fail (%diagnostic-path (%record-path :package :evidence index) diagnostics)
                    (list :invalid-evidence-record)))))
  (dotimes (index (length runs))
    (multiple-value-bind (valid diagnostics) (reverse::validate-run-record (aref runs index))
      (unless valid
        (%core-fail (%diagnostic-path (%record-path :package :runs index) diagnostics)
                    (list :invalid-verification-run-record))))))

;;; ---------------------------------------------------------------------------
;;; Decode hattı

(defun %decode-octets (octets)
  "D2–D13: OCTETS'i (D1'den geçmiş octet vektörü) doğrular ve dört değeri döndürür."
  ;; D2
  (when (> (length octets) +input-limit+)
    (%fail :input-too-large (%byte-path +input-limit+)))
  ;; D3
  (let ((text (%decode-utf8 octets)))
    ;; D4
    (when (and (plusp (length text)) (= (char-code (char text 0)) #xFEFF))
      (%fail :bom-forbidden (%byte-path 0)))
    ;; D5
    (%recognize text (length octets))
    ;; D6
    (let ((root (%d6-parse text)))
      ;; D7
      (%d7-duplicates root '())
      ;; D8
      (unless (%json-object-p root)
        (%fail :wrong-type (vector)))
      ;; D9–D11
      (%d9-format root)
      (%d10-schema root)
      (%d11-values root)
      ;; D12
      (let ((header (%build-header (%member-value root "header")))
            (claims (map 'simple-vector #'%build-claim (%member-value root "claims")))
            (evidence (map 'simple-vector #'%build-evidence (%member-value root "evidence")))
            (runs (map 'simple-vector #'%build-run (%member-value root "runs"))))
        (%d12-validate header claims evidence runs)
        ;; D13
        (%build-gate header claims evidence runs)
        (values header claims evidence runs)))))

(defun decode-review-package (octets)
  "Contract §3.2: doğrulanmış review-package JSON octet'lerinden dört değer
(report-header, claims, evidence, runs) döndürür. Input değiştirilmez."
  (unless (typep octets '(vector (unsigned-byte 8)))
    (%argument-fail 0))
  (%decode-octets octets))
