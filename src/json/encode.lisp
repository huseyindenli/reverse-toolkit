;;;; src/json/encode.lisp — review-package E1–E3, report-model R1–R3 ve
;;;; canonical JSON writer.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §5, §7.5, §8.3–8.5, §10. Encode
;;;; önce core kapısını (E1/R1), sonra adapter domain'ini (E2/R2) bitirir;
;;;; ancak ondan sonra octet üretir (E3/R3). Domain dışı hiçbir değer octet
;;;; döndürmez.

(in-package #:reverse-json)

;;; ---------------------------------------------------------------------------
;;; Alan tabloları: (JSON key, core slot sembolü, encode türü), kanonik sıra.

(defparameter +common-encode-fields+
  '(("id" reverse::id :string)
    ("source-kind" reverse::source-kind :enum)
    ("source-id" reverse::source-id :string)
    ("review-mode" reverse::review-mode :enum)
    ("scope" reverse::scope :string)
    ("assumptions" reverse::assumptions :assumptions)))

(defparameter +header-encode-fields+
  (append +common-encode-fields+ '(("title" reverse::title :string))))

(defparameter +claim-encode-fields+
  (append +common-encode-fields+
          '(("statement" reverse::statement :string)
            ("evidence-ids" reverse::evidence-ids :string-vector))))

(defparameter +evidence-encode-fields+
  (append +common-encode-fields+
          '(("claim-id" reverse::claim-id :string)
            ("kind" reverse::kind :enum)
            ("execution" reverse::execution :enum)
            ("verdict" reverse::verdict :enum)
            ("detail" reverse::detail :string)
            ("artifact-refs" reverse::artifact-refs :artifact-refs)
            ("test-id" reverse::test-id :na-string)
            ("verification-run-id" reverse::verification-run-id :na-string)
            ("proof-model" reverse::proof-model :na-string)
            ("proof-check-kind" reverse::proof-check-kind :na-enum)
            ("assessment-stance" reverse::assessment-stance :na-enum))))

(defparameter +run-encode-fields+
  '(("run-id" reverse::run-id :string)
    ("exact-commit" reverse::exact-commit :string)
    ("sbcl-version" reverse::sbcl-version :string)
    ("platform" reverse::platform :string)
    ("profile" reverse::profile :enum)
    ("fasl-cache-directory" reverse::fasl-cache-directory :string)
    ("seed" reverse::seed :seed)
    ("input-version" reverse::input-version :string)
    ("configuration-id" reverse::configuration-id :string)
    ("metrics" reverse::metrics :metrics)
    ("exit-code" reverse::exit-code :exit-code)
    ("failure-code" reverse::failure-code :failure-code)))

(defparameter +classification-encode-fields+
  '(("claim-id" reverse::claim-id :string)
    ("kind-state" reverse::kind-state :enum)
    ("execution-state" reverse::execution-state :enum)
    ("verdict-state" reverse::verdict-state :enum)
    ("context-state" reverse::context-state :enum)
    ("display-label" reverse::display-label :enum)
    ("used-evidence-ids" reverse::used-evidence-ids :string-vector)
    ("diagnostics" reverse::diagnostics :diagnostics)))

(defparameter +failure-code-keywords+
  (mapcar #'cdr +failure-code-table+))

;;; ---------------------------------------------------------------------------
;;; E2/R2 — adapter domain (contract §8.5)

(defun %nul-string-p (value)
  (and (stringp value) (find (code-char 0) value)))

(defun %encodable-scalar-string-p (value)
  "String surrogate code point taşımıyor ve NUL içermiyor."
  (and (stringp value)
       (every (lambda (character)
                (let ((code (char-code character)))
                  (and (/= code 0) (not (<= #xD800 code #xDFFF)))))
              value)))

(defun %payload-in-domain-p (value)
  "Contract §5.2: null, string, signed-64 integer, keyword veya bunların array'i."
  (cond ((eq value :not-applicable) t)
        ((stringp value) (%encodable-scalar-string-p value))
        ((integerp value) (<= +signed-64-min+ value +signed-64-max+))
        ((keywordp value) t)
        ((vectorp value) (every #'%payload-in-domain-p value))
        (t nil)))

(defun %domain-check-field (kind value path)
  (flet ((invalid () (%path-fail :invalid-value path)))
    (ecase kind
      ((:enum :na-enum))
      (:string (when (%nul-string-p value) (invalid)))
      (:na-string (when (%nul-string-p value) (invalid)))
      ((:assumptions :string-vector :artifact-refs)
       (when (and (vectorp value) (some #'%nul-string-p value)) (invalid)))
      (:seed
       (unless (or (eq value :not-applicable)
                   (<= +signed-64-min+ value +signed-64-max+))
         (invalid)))
      (:metrics
       (unless (eq value :not-applicable)
         (%path-fail :unsupported-metrics path)))
      (:exit-code
       (unless (<= 0 value 2147483647) (invalid)))
      (:failure-code
       (unless (or (eq value :not-applicable) (member value +failure-code-keywords+))
         (invalid)))
      (:diagnostics
       (dotimes (index (length value))
         (let ((diagnostic (aref value index)))
           (unless (and (reverse::diagnostic-p diagnostic)
                        (keywordp (reverse::diagnostic-field diagnostic))
                        (keywordp (reverse::diagnostic-code diagnostic)))
             (%path-fail :invalid-value (append path (list index))))
           (unless (%payload-in-domain-p (reverse::diagnostic-payload diagnostic))
             (%path-fail :invalid-value (append path (list index "payload"))))))))))

(defun %domain-check-record (record fields path)
  (dolist (field fields)
    (destructuring-bind (key slot kind) field
      (%domain-check-field kind (slot-value record slot) (append path (list key))))))

(defun %domain-check-records (records fields dictionary collection)
  (dotimes (index (length records))
    (%domain-check-record (aref records index) fields
                          (%record-path dictionary collection index))))

(defun %e2-package (header claims evidence runs)
  (%domain-check-record header +header-encode-fields+ (%header-path :package))
  (%domain-check-records claims +claim-encode-fields+ :package :claims)
  (%domain-check-records evidence +evidence-encode-fields+ :package :evidence)
  (%domain-check-records runs +run-encode-fields+ :package :runs))

(defun %r2-report (model)
  (%domain-check-record model +header-encode-fields+ (%header-path :report))
  (%domain-check-records (reverse::report-model-claims model) +claim-encode-fields+
                         :report :claims)
  (%domain-check-records (reverse::report-model-classifications model)
                         +classification-encode-fields+ :report :classifications)
  (%domain-check-records (reverse::report-model-evidence-closure model)
                         +evidence-encode-fields+ :report :evidence)
  (%domain-check-records (reverse::report-model-run-closure model) +run-encode-fields+
                         :report :runs))

;;; ---------------------------------------------------------------------------
;;; E3/R3 — canonical byte writer (contract §10) ve output cap

(defun %make-sink ()
  (make-array 1024 :element-type '(unsigned-byte 8) :adjustable t :fill-pointer 0))

(defun %emit-octet (sink octet)
  (when (>= (fill-pointer sink) +output-limit+)
    (%fail :output-too-large (vector "output" +output-limit+)))
  (vector-push-extend octet sink (max 1024 (array-dimension sink 0))))

(defun %emit-ascii (sink string)
  (loop for character across string
        do (%emit-octet sink (char-code character))))

(defun %emit-scalar (sink code)
  (cond ((< code #x80)
         (%emit-octet sink code))
        ((< code #x800)
         (%emit-octet sink (logior #xC0 (ash code -6)))
         (%emit-octet sink (logior #x80 (logand code #x3F))))
        ((< code #x10000)
         (when (<= #xD800 code #xDFFF)
           (error "Canonical writer iç invariantı: surrogate code point."))
         (%emit-octet sink (logior #xE0 (ash code -12)))
         (%emit-octet sink (logior #x80 (logand (ash code -6) #x3F)))
         (%emit-octet sink (logior #x80 (logand code #x3F))))
        (t
         (%emit-octet sink (logior #xF0 (ash code -18)))
         (%emit-octet sink (logior #x80 (logand (ash code -12) #x3F)))
         (%emit-octet sink (logior #x80 (logand (ash code -6) #x3F)))
         (%emit-octet sink (logior #x80 (logand code #x3F))))))

(defun %emit-string (sink string)
  "Contract §10.4–10.5: `\"` ve `\\` escape; BS/TAB/LF/FF/CR kısa escape;
diğer U+0001…U+001F uppercase `\\u00XX`; `/` escape edilmez."
  (%emit-octet sink 34)
  (loop for character across string
        for code = (char-code character)
        do (cond ((= code 34) (%emit-ascii sink "\\\""))
                 ((= code 92) (%emit-ascii sink "\\\\"))
                 ((= code 8) (%emit-ascii sink "\\b"))
                 ((= code 9) (%emit-ascii sink "\\t"))
                 ((= code 10) (%emit-ascii sink "\\n"))
                 ((= code 12) (%emit-ascii sink "\\f"))
                 ((= code 13) (%emit-ascii sink "\\r"))
                 ((zerop code)
                  (error "Canonical writer iç invariantı: NUL domain dışıdır."))
                 ((< code 32)
                  (%emit-ascii sink "\\u00")
                  (%emit-octet sink (char-code (char "0123456789ABCDEF" (ash code -4))))
                  (%emit-octet sink (char-code (char "0123456789ABCDEF" (logand code 15)))))
                 (t (%emit-scalar sink code))))
  (%emit-octet sink 34))

(defun %emit-integer (sink value)
  (%emit-ascii sink (format nil "~D" value)))

(defun %emit-null (sink)
  (%emit-ascii sink "null"))

(defun %emit-keyword (sink keyword)
  (%emit-string sink (%keyword-key keyword)))

(defun %emit-string-array (sink vector)
  (%emit-octet sink 91)
  (dotimes (index (length vector))
    (when (plusp index) (%emit-octet sink 44))
    (%emit-string sink (aref vector index)))
  (%emit-octet sink 93))

(defun %emit-payload (sink value)
  (cond ((eq value :not-applicable) (%emit-null sink))
        ((stringp value) (%emit-string sink value))
        ((integerp value) (%emit-integer sink value))
        ((keywordp value) (%emit-keyword sink value))
        (t
         (%emit-octet sink 91)
         (dotimes (index (length value))
           (when (plusp index) (%emit-octet sink 44))
           (%emit-payload sink (aref value index)))
         (%emit-octet sink 93))))

(defun %emit-diagnostics (sink diagnostics)
  (%emit-octet sink 91)
  (dotimes (index (length diagnostics))
    (let ((diagnostic (aref diagnostics index)))
      (when (plusp index) (%emit-octet sink 44))
      (%emit-ascii sink "{\"field\":")
      (%emit-keyword sink (reverse::diagnostic-field diagnostic))
      (%emit-ascii sink ",\"code\":")
      (%emit-keyword sink (reverse::diagnostic-code diagnostic))
      (%emit-ascii sink ",\"payload\":")
      (%emit-payload sink (reverse::diagnostic-payload diagnostic))
      (%emit-octet sink 125)))
  (%emit-octet sink 93))

(defun %emit-value (sink kind value)
  (ecase kind
    (:string (%emit-string sink value))
    (:enum (%emit-keyword sink value))
    (:assumptions
     (if (eq value :not-applicable) (%emit-null sink) (%emit-string-array sink value)))
    (:string-vector (%emit-string-array sink value))
    (:artifact-refs
     (if (reverse::missingp value) (%emit-null sink) (%emit-string-array sink value)))
    (:na-string
     (if (eq value :not-applicable) (%emit-null sink) (%emit-string sink value)))
    ((:na-enum :failure-code)
     (if (eq value :not-applicable) (%emit-null sink) (%emit-keyword sink value)))
    (:seed
     (if (eq value :not-applicable) (%emit-null sink) (%emit-integer sink value)))
    (:metrics (%emit-null sink))
    (:exit-code (%emit-integer sink value))
    (:diagnostics (%emit-diagnostics sink value))))

(defun %emit-fields (sink record fields)
  "RECORD'un FIELDS alanlarını `\"key\":value` biçiminde, aralarında comma ile
yazar; çevreleyen süslü parantezleri yazmaz."
  (loop for (key slot kind) in fields
        for first = t then nil
        do (unless first (%emit-octet sink 44))
           (%emit-string sink key)
           (%emit-octet sink 58)
           (%emit-value sink kind (slot-value record slot))))

(defun %emit-record (sink record fields)
  (%emit-octet sink 123)
  (%emit-fields sink record fields)
  (%emit-octet sink 125))

(defun %emit-record-array (sink records fields)
  (%emit-octet sink 91)
  (dotimes (index (length records))
    (when (plusp index) (%emit-octet sink 44))
    (%emit-record sink (aref records index) fields))
  (%emit-octet sink 93))

(defun %sink-octets (sink)
  "Fresh simple (unsigned-byte 8) vektörü."
  (subseq sink 0))

(defun %e3-package (header claims evidence runs)
  (let ((sink (%make-sink)))
    (%emit-ascii sink "{\"format\":\"reverse-review-package/1\",\"header\":")
    (%emit-record sink header +header-encode-fields+)
    (%emit-ascii sink ",\"claims\":")
    (%emit-record-array sink claims +claim-encode-fields+)
    (%emit-ascii sink ",\"evidence\":")
    (%emit-record-array sink evidence +evidence-encode-fields+)
    (%emit-ascii sink ",\"runs\":")
    (%emit-record-array sink runs +run-encode-fields+)
    (%emit-octet sink 125)
    (%sink-octets sink)))

(defun %r3-report (model)
  (let ((sink (%make-sink)))
    (%emit-ascii sink "{\"format\":\"reverse-report-model/1\",\"report-model\":{")
    (%emit-fields sink model +header-encode-fields+)
    (%emit-ascii sink ",\"claims\":")
    (%emit-record-array sink (reverse::report-model-claims model) +claim-encode-fields+)
    (%emit-ascii sink ",\"classifications\":")
    (%emit-record-array sink (reverse::report-model-classifications model)
                        +classification-encode-fields+)
    (%emit-ascii sink ",\"evidence-closure\":")
    (%emit-record-array sink (reverse::report-model-evidence-closure model)
                        +evidence-encode-fields+)
    (%emit-ascii sink ",\"run-closure\":")
    (%emit-record-array sink (reverse::report-model-run-closure model) +run-encode-fields+)
    (%emit-ascii sink "}}")
    (%sink-octets sink)))

;;; ---------------------------------------------------------------------------
;;; R1 — render-report §7.5 adım 3–7; Markdown üretilmez (contract §8.4)

(defun %report-failure (condition step model)
  "R1 condition'ını report sözlüğüyle `core-validation`a çevirir. Header
diagnostic'i `invalid-report-header`a normalize edilir; re-derivation iki
elemanlı cause verir."
  (unless (typep condition 'reverse::invalid-report-model)
    (error condition))
  (let ((header (reverse::header-from-model model))
        (claims (reverse::report-model-claims model))
        (evidence (reverse::report-model-evidence-closure model))
        (runs (reverse::report-model-run-closure model))
        (classifications (reverse::report-model-classifications model))
        (diagnostics (reverse::invalid-report-model-diagnostics condition)))
    (when (and (eq step :structure) (plusp (length (%header-diagnostics header))))
      (%core-fail (%diagnostic-path (%header-path :report) diagnostics)
                  (list :invalid-report-header)))
    (let* ((diagnostic (aref diagnostics 0))
           (code (reverse::diagnostic-code diagnostic))
           (payload (reverse::diagnostic-payload diagnostic)))
      (if (eq code :report-rederivation-failed)
          (%core-fail (%direct-location (svref payload 0) (svref payload 1)
                                        :report header claims evidence runs)
                      (list :report-rederivation-failed (svref payload 0)))
          (%core-fail (%relational-location code (reverse::diagnostic-field diagnostic)
                                            payload :report header claims evidence runs
                                            classifications)
                      (list code))))))

(defun %r1-core (model)
  (handler-case (reverse::render-check-structure model)
    (reverse::manual-contract-error (condition)
      (%report-failure condition :structure model)))
  (handler-case (reverse::render-check-evidence-closure model)
    (reverse::manual-contract-error (condition)
      (%report-failure condition :closure model)))
  (handler-case (reverse::render-check-run-closure model)
    (reverse::manual-contract-error (condition)
      (%report-failure condition :closure model)))
  (handler-case (reverse::render-check-classifications
                 model (reverse::render-canonical-model model))
    (reverse::manual-contract-error (condition)
      (%report-failure condition :derivation model))))

;;; ---------------------------------------------------------------------------
;;; Public encode işlevleri ve shallow argüman kapıları (contract §3.3)

(defun %gate-package-arguments (first-index header claims evidence runs)
  (unless (reverse::report-header-p header) (%argument-fail first-index))
  (unless (vectorp claims) (%argument-fail (+ first-index 1)))
  (unless (vectorp evidence) (%argument-fail (+ first-index 2)))
  (unless (vectorp runs) (%argument-fail (+ first-index 3))))

(defun %gate-model-argument (index model)
  (unless (reverse::report-model-p model) (%argument-fail index)))

(defun %encode-package-octets (header claims evidence runs)
  "E1–E3."
  (%build-gate header claims evidence runs)
  (%e2-package header claims evidence runs)
  (%e3-package header claims evidence runs))

(defun %encode-report-octets (model)
  "R1–R3."
  (%r1-core model)
  (%r2-report model)
  (%r3-report model))

(defun encode-review-package (header claims evidence runs)
  "Contract §3.2: canonical review-package UTF-8 octet'leri (fresh simple)."
  (%gate-package-arguments 0 header claims evidence runs)
  (%encode-package-octets header claims evidence runs))

(defun encode-report-model (model)
  "Contract §3.2: canonical report-model UTF-8 octet'leri (fresh simple)."
  (%gate-model-argument 0 model)
  (%encode-report-octets model))
