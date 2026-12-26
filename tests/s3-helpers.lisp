;;;; tests/s3-helpers.lisp — S3 paketleri, taze fixture kurucuları, producer'lar
;;;; ve ortak sonuç/değişmezlik/tazelik checker'ı.
;;;;
;;;; Kayıt: governance/DECISIONS.md S-0008 + S-0008-A1 (P-0009). Dişlerde kalıp
;;;; "aynı checker, farklı producer"dır; mutant producer'lar yalnız bu test
;;;; dosyasındadır, production kodunda kanca yoktur.

(defpackage #:reverse/tests/s3
  (:use #:cl #:rove)
  (:export #:production-producer
           #:model-consensus-upgrade-producer
           #:proof-context-bypass-producer
           #:run-verdict-mismatch-producer
           #:run-record-gate-producer
           #:oracle-summary
           #:fixture-mismatches
           #:fixtures-expecting
           #:fixtures-named
           #:all-fixtures))

(defpackage #:reverse/tests/s3-model-consensus-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-model-consensus-green
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-proof-context-bypass-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-proof-context-bypass-green
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-run-verdict-mismatch-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-run-verdict-mismatch-green
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-run-record-gate-red
  (:use #:cl #:rove))
(defpackage #:reverse/tests/s3-run-record-gate-green
  (:use #:cl #:rove))

;;; Sentetik kapsam öz-testinin hedef paketi. REVERSE'e sembol intern edilmez.
(defpackage #:reverse/tests/s3-zz
  (:use))

(in-package #:reverse/tests/s3)

;;; ---------------------------------------------------------------------------
;;; Taze kayıt kurucuları. Her string `copy-seq` ile taze ve değiştirilebilirdir;
;;; böylece tazelik denetimi kaynak literal'ine değil fixture'a bakar.

(defun fresh (string) (copy-seq string))

(defun make-claim (&key (id "C") (source-kind :human) (source-id "H1")
                        (review-mode :manual) (scope "scope")
                        (assumptions :with) (statement "statement")
                        (evidence-ids '()))
  "ASSUMPTIONS :with → tek elemanlı taze vektör; :not-applicable veya başka
değer aynen kullanılır. EVIDENCE-IDS string listesi veya hazır değerdir."
  (reverse::make-claim-record
   :id (if (stringp id) (fresh id) id)
   :source-kind source-kind
   :source-id (if (stringp source-id) (fresh source-id) source-id)
   :review-mode review-mode
   :scope (if (stringp scope) (fresh scope) scope)
   :assumptions (if (eq assumptions :with) (vector (fresh "CA1")) assumptions)
   :statement (if (stringp statement) (fresh statement) statement)
   :evidence-ids (if (listp evidence-ids)
                     (map 'simple-vector #'fresh evidence-ids)
                     evidence-ids)))

(defun run-bearing-shape-p (kind execution check)
  (and (eq execution :ran)
       (or (eq kind :test) (and (eq kind :proof) (eq check :checker-run)))))

(defun make-ev (id &key (kind :observation) (execution :ran) (verdict :supported)
                        (check :default) (stance :default) (run-id :default)
                        (source-kind :default) (claim-id "C") (assumptions :default)
                        (artifact-refs :default) (detail "detail") (scope "scope")
                        (review-mode :manual) (source-id "S1") (test-id :default)
                        (proof-model :default))
  "KIND/EXECUTION/VERDICT için geçerli bir evidence kurar; :default olmayan
anahtarlar o alanı aynen geçersiz kılar."
  (let* ((check (if (eq check :default)
                    (if (and (eq kind :proof) (eq execution :ran)) :checker-run :not-applicable)
                    check))
         (default-run (if (run-bearing-shape-p kind execution check)
                          (concatenate 'string "R-" id)
                          :not-applicable)))
    (flet ((pick (value default) (if (eq value :default) default value))
           (text (value) (if (stringp value) (fresh value) value)))
      (reverse::make-evidence-record
       :id (text id)
       :source-kind (pick source-kind
                          (cond ((eq kind :model-assessment) :model)
                                ((eq check :human-check) :human)
                                (t :tool)))
       :source-id (text source-id)
       :review-mode review-mode
       :scope (text scope)
       :assumptions (pick assumptions
                          (if (eq kind :proof) (vector (fresh "EA1")) :not-applicable))
       :claim-id (text claim-id)
       :kind kind
       :execution execution
       :verdict verdict
       :detail (text detail)
       :artifact-refs (pick artifact-refs
                            (if (or (eq kind :observation)
                                    (and (eq kind :proof) (eq execution :ran)))
                                (vector (fresh "artifacts/e.txt"))
                                reverse::+missing+))
       :test-id (text (pick test-id (if (eq kind :test) "TEST-1" :not-applicable)))
       :verification-run-id (text (pick run-id default-run))
       :proof-model (text (pick proof-model (if (eq kind :proof) "M" :not-applicable)))
       :proof-check-kind check
       :assessment-stance (pick stance
                                (if (eq kind :model-assessment) :uncertain :not-applicable))))))

(defun make-run (run-id &key (exit-code 0) (failure-code :not-applicable)
                             (exact-commit (make-string 40 :initial-element #\a))
                             (sbcl-version "2.6.3") (platform "Linux/X86-64")
                             (profile :correctness)
                             (fasl-cache-directory "build/fasl/correctness/")
                             (seed :not-applicable) (input-version "deps:v1")
                             (configuration-id "s3:fixture") (metrics :not-applicable))
  (flet ((text (value) (if (stringp value) (fresh value) value)))
    (reverse::make-verification-run-record
     :run-id (text run-id) :exact-commit (text exact-commit)
     :sbcl-version (text sbcl-version) :platform (text platform) :profile profile
     :fasl-cache-directory (text fasl-cache-directory) :seed seed
     :input-version (text input-version) :configuration-id (text configuration-id)
     :metrics metrics :exit-code exit-code :failure-code failure-code)))

(defun run-for-verdict (run-id verdict)
  "S-0008-A1 F1 run ataması."
  (ecase verdict
    (:supported (make-run run-id :exit-code 0 :failure-code :not-applicable))
    (:contradicted (make-run run-id :exit-code 1 :failure-code :tests-failed))
    (:inconclusive (make-run run-id :exit-code 0 :failure-code :not-applicable))))

;;; ---------------------------------------------------------------------------
;;; Sonuç normalizasyonu

(defun normalize-value (value)
  "Karşılaştırma için taze liste ağacı: string → string, diagnostic → (alan kod
payload), string olmayan vektör → (:vector . elemanlar)."
  (cond ((stringp value) (fresh value))
        ((typep value 'reverse::diagnostic)
         (list (reverse::diagnostic-field value)
               (reverse::diagnostic-code value)
               (normalize-value (reverse::diagnostic-payload value))))
        ((vectorp value) (cons :vector (map 'list #'normalize-value value)))
        (t value)))

(defun condition-slot-names (condition)
  (mapcar #'sb-mop:slot-definition-name
          (sb-mop:class-slots (class-of condition))))

(defun condition-payload (condition)
  "Condition'ın bütün slotları, sınıf slot sırasıyla, keyword plist olarak."
  (loop for name in (condition-slot-names condition)
        nconc (list (intern (symbol-name name) :keyword)
                    (normalize-value (slot-value condition name)))))

(defun classification-fields (record)
  (list (normalize-value (reverse::classification-record-claim-id record))
        (reverse::classification-record-kind-state record)
        (reverse::classification-record-execution-state record)
        (reverse::classification-record-verdict-state record)
        (reverse::classification-record-context-state record)
        (reverse::classification-record-display-label record)
        (normalize-value (reverse::classification-record-used-evidence-ids record))
        (normalize-value (reverse::classification-record-diagnostics record))))

(defun capture (producer claim evidence runs)
  "(values :value sonuç) veya (values :condition condition)."
  (handler-case (values :value (funcall producer claim evidence runs))
    (reverse::manual-contract-error (condition) (values :condition condition))))

(defun normalize-outcome (tag object)
  (ecase tag
    (:value (list :classification (classification-fields object)))
    (:condition (list :signals (type-of object) (condition-payload object)))))

(defun expected-outcome (expectation)
  "Fixture beklentisi: (:classification alanlar) ya da
((:signals <condition>) payload-plist). Kapsam kapısı ikinci biçimdeki iki
elemanlı `(:signals <sembol>)` verisini sayar."
  (if (eq (first expectation) :classification)
      expectation
      (destructuring-bind ((signals type) payload) expectation
        (assert (eq signals :signals))
        (list :signals type payload))))

;;; ---------------------------------------------------------------------------
;;; Derin snapshot, kimlik ve tazelik

(defun structure-slot-values (object)
  (loop for slot in (sb-mop:class-slots (class-of object))
        collect (slot-value object (sb-mop:slot-definition-name slot))))

(defun deep-snapshot (value)
  "VALUE'nun case-sensitive derin kopyası: kayıtların bütün slotları,
vektörlerin uzunluğu ve elemanları, string'ler."
  (cond ((stringp value) (list :string (fresh value)))
        ((typep value 'structure-object)
         (list* :struct (type-of value) (mapcar #'deep-snapshot (structure-slot-values value))))
        ((vectorp value)
         (list* :vector (length value)
                (and (array-has-fill-pointer-p value) (fill-pointer value))
                (map 'list #'deep-snapshot value)))
        ((consp value) (cons (deep-snapshot (car value)) (deep-snapshot (cdr value))))
        (t value)))

(defun reachable-objects (root)
  "ROOT'tan erişilen string, vektör ve kayıt nesneleri (eq kimliğiyle)."
  (let ((seen (make-hash-table :test 'eq)) (order '()))
    (labels ((walk (value)
               (when (consp value)
                 (walk (car value))
                 (walk (cdr value)))
               (when (and (or (stringp value) (vectorp value)
                              (typep value 'structure-object))
                          (not (gethash value seen)))
                 (setf (gethash value seen) t)
                 (push value order)
                 (cond ((stringp value))
                       ((vectorp value) (map nil #'walk value))
                       (t (mapc #'walk (structure-slot-values value)))))))
      (walk root))
    (values seen (nreverse order))))

(defun output-objects (tag object)
  (ecase tag
    (:value (nth-value 1 (reachable-objects object)))
    (:condition (loop for name in (condition-slot-names object)
                      append (nth-value 1 (reachable-objects (slot-value object name)))))))

;;; ---------------------------------------------------------------------------
;;; Classification çıktı alanı checker'ı (S-0018 §3.4). REVERSE paketinin
;;; işlev, predicate veya sabitlerinden hiçbiri çağrılmaz; yalnız
;;; `classification-record-*` okuyucuları kullanılır.

(defparameter *classification-domain-sets*
  '((:kind-state :claim-only :observation :test :proof :model-assessment)
    (:execution-state :not-run :ran)
    (:verdict-state :unresolved :supported :contradicted :inconclusive)
    (:context-state :complete-with-assumptions :complete-not-applicable
     :missing-scope :missing-assumptions)
    (:display-label :hypothesis :not-run :contradicted :inconclusive :observed
     :tested :proved))
  "Contract §3.5 tablosu ve §5.3 Etiket sütunu sırasıyla literal alan kümeleri.")

(defun utf-8-length-within (value low high)
  "VALUE string'se ve UTF-8 byte uzunluğu LOW–HIGH aralığındaysa o uzunluk;
aksi halde NIL. Kodlama hatası alan dışıdır."
  (when (stringp value)
    (let ((length (handler-case
                      (length (sb-ext:string-to-octets value :external-format :utf-8))
                    (error () nil))))
      (and length (<= low length high) length))))

(defun classification-domain-problems (record)
  "RECORD'un alan dışı alanlarını sabit sırada, her alanı en çok bir kez
döndürür: :claim-id :kind-state :execution-state :verdict-state
:context-state :display-label :used-evidence-ids :record."
  (let* ((claim-bytes (utf-8-length-within
                       (reverse::classification-record-claim-id record) 1 256))
         (ids (reverse::classification-record-used-evidence-ids record))
         (id-bytes (and (typep ids 'simple-vector)
                        (<= (length ids) 4096)
                        (loop with total = 0
                              for id across ids
                              for bytes = (utf-8-length-within id 1 256)
                              do (if bytes (incf total bytes) (return nil))
                              finally (return total))))
         (ids-ok (and id-bytes
                      (let ((seen (make-hash-table :test #'equal)))
                        (loop for id across ids
                              when (gethash id seen) return nil
                              do (setf (gethash id seen) t)
                              finally (return t)))))
         (states (list (cons :kind-state
                             (reverse::classification-record-kind-state record))
                       (cons :execution-state
                             (reverse::classification-record-execution-state record))
                       (cons :verdict-state
                             (reverse::classification-record-verdict-state record))
                       (cons :context-state
                             (reverse::classification-record-context-state record))
                       (cons :display-label
                             (reverse::classification-record-display-label record)))))
    (append (unless claim-bytes (list :claim-id))
            (loop for (field . value) in states
                  unless (member value (rest (assoc field *classification-domain-sets*))
                                 :test #'eq)
                    collect field)
            (unless ids-ok (list :used-evidence-ids))
            (when (and claim-bytes ids-ok (> (+ claim-bytes id-bytes) 1048576))
              (list :record)))))

;;; ---------------------------------------------------------------------------
;;; Ortak checker

(defun classification-output-problems (record)
  (let ((fields (classification-domain-problems record))
        (used (reverse::classification-record-used-evidence-ids record))
        (own (reverse::classification-record-diagnostics record)))
    (append
     (when fields
       (list (list :output-out-of-domain fields)))
     (unless (typep used 'simple-vector) (list :used-evidence-ids-not-simple-vector))
     (unless (and (typep own 'simple-vector) (zerop (length own)))
       (list :diagnostics-not-empty-simple-vector)))))

(defun check-case (producer name claim evidence runs expected)
  "PRODUCER'ı tek girdi üzerinde koşar; uyuşmazlık listesi döndürür (boş = geçti).
Sonuç, girdi değişmezliği, girdi kimliği, çıktı tazeliği ve classification
çıktısının geçerliliği denetlenir."
  (let* ((arguments (list claim evidence runs))
         (before (deep-snapshot arguments))
         (identities (nth-value 1 (reachable-objects arguments)))
         (input-table (reachable-objects arguments))
         (problems '()))
    (multiple-value-bind (tag object) (capture producer claim evidence runs)
      (let ((actual (normalize-outcome tag object)))
        (unless (equal actual expected)
          (push (list :outcome name :expected expected :actual actual) problems)))
      (unless (equal before (deep-snapshot arguments))
        (push (list :input-mutated name) problems))
      (unless (every #'eq identities (nth-value 1 (reachable-objects arguments)))
        (push (list :input-identity-changed name) problems))
      (when (some (lambda (item) (gethash item input-table)) (output-objects tag object))
        (push (list :output-shares-input name) problems))
      (when (eq tag :value)
        (dolist (problem (classification-output-problems object))
          (push (list problem name) problems))))
    (nreverse problems)))

;;; Fixture: (ad girdi-thunk beklenti). Thunk her çağrıda taze
;;; (values claim evidence runs) döndürür.

(defun fixture (name thunk expectation)
  (list name thunk (expected-outcome expectation)))

(defun fixture-name (fixture) (first fixture))
(defun fixture-expected (fixture) (third fixture))

(defun fixture-mismatches (producer fixtures)
  (loop for (name thunk expected) in fixtures
        append (multiple-value-bind (claim evidence runs) (funcall thunk)
                 (check-case producer name claim evidence runs expected))))

(defun fixtures-expecting (type fixtures)
  (remove-if-not (lambda (fixture)
                   (let ((expected (fixture-expected fixture)))
                     (and (eq (first expected) :signals) (eq (second expected) type))))
                 fixtures))

(defun fixtures-named (prefix fixtures)
  (remove-if-not (lambda (fixture)
                   (let ((name (fixture-name fixture)))
                     (and (>= (length name) (length prefix))
                          (string= prefix name :end2 (length prefix)))))
                 fixtures))

;;; ---------------------------------------------------------------------------
;;; Producer'lar

(defun production-producer (claim evidence runs)
  (reverse:classify-claim claim evidence runs))

(defun bound-records (claim evidence)
  (loop for id across (reverse::claim-record-evidence-ids claim)
        collect (find id evidence :key #'reverse::evidence-record-id :test #'equal)))

(defun claim-context (claim)
  (if (eq (reverse::claim-record-assumptions claim) :not-applicable)
      :complete-not-applicable
      :complete-with-assumptions))

(defun synthetic-classification (claim kind execution verdict context label)
  (reverse::make-classification-record
   :claim-id (fresh (reverse::claim-record-id claim))
   :kind-state kind :execution-state execution :verdict-state verdict
   :context-state context :display-label label
   :used-evidence-ids (map 'simple-vector #'fresh (reverse::claim-record-evidence-ids claim))
   :diagnostics (make-array 0)))

(defun model-consensus-upgrade-producer (claim evidence runs)
  "Mutant: sonuç model-assessment iken en az iki bağlı model `supports`
taşıyorsa verdict'i `supported`'a yükseltir."
  (let ((result (reverse:classify-claim claim evidence runs)))
    (if (and (eq (reverse::classification-record-kind-state result) :model-assessment)
             (>= (count-if (lambda (record)
                             (and (eq (reverse::evidence-record-kind record) :model-assessment)
                                  (eq (reverse::evidence-record-assessment-stance record)
                                      :supports)))
                           (bound-records claim evidence))
                 2))
        (reverse::make-classification-record
         :claim-id (reverse::classification-record-claim-id result)
         :kind-state :model-assessment
         :execution-state (reverse::classification-record-execution-state result)
         :verdict-state :supported
         :context-state (reverse::classification-record-context-state result)
         :display-label (reverse::classification-record-display-label result)
         :used-evidence-ids (reverse::classification-record-used-evidence-ids result)
         :diagnostics (reverse::classification-record-diagnostics result))
        result)))

(defun proof-context-bypass-producer (claim evidence runs)
  "Mutant: `proof-context-mismatch` yerine proof/ran/supported/…/proved döndürür."
  (handler-case (reverse:classify-claim claim evidence runs)
    (reverse::proof-context-mismatch (condition)
      (synthetic-classification claim :proof :ran :supported
                                (reverse::proof-context-mismatch-context-state condition)
                                :proved))))

(defun gate-bypass-classification (claim evidence evidence-id)
  "Kapı geçmiş gibi: EVIDENCE-ID kaydının kendi tür/yürütme/hükmüyle sonuç."
  (let ((record (find evidence-id evidence :key #'reverse::evidence-record-id
                                           :test #'equal))
        (context (claim-context claim)))
    (synthetic-classification
     claim (reverse::evidence-record-kind record) (reverse::evidence-record-execution record)
     (reverse::evidence-record-verdict record) context
     (reverse:derive-display-label (reverse::evidence-record-kind record)
                                   (reverse::evidence-record-execution record)
                                   (reverse::evidence-record-verdict record)
                                   context))))

(defun run-verdict-mismatch-producer (claim evidence runs)
  "Mutant: `*-run-verdict-mismatch` yerine kapı geçmiş gibi classification."
  (handler-case (reverse:classify-claim claim evidence runs)
    (reverse::test-run-verdict-mismatch (condition)
      (gate-bypass-classification
       claim evidence (reverse::test-run-verdict-mismatch-evidence-id condition)))
    (reverse::proof-run-verdict-mismatch (condition)
      (gate-bypass-classification
       claim evidence (reverse::proof-run-verdict-mismatch-evidence-id condition)))))

(defun run-record-gate-producer (claim evidence runs)
  "Mutant: `invalid-verification-run-record` yerine kapı geçmiş gibi classification."
  (handler-case (reverse:classify-claim claim evidence runs)
    (reverse::invalid-verification-run-record (condition)
      (gate-bypass-classification
       claim evidence (reverse::invalid-verification-run-record-evidence-id condition)))))
