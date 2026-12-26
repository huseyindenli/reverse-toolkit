;;;; tests/json/gates.lisp — oracle kaynak politikası, kabul haritası, kod
;;;; kapsama kapısı, A03/A21 kapı testleri, REACHABILITY ve diş suite'leri.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0014 §3.3 madde 4–7, §4, §5;
;;;; S-0014-A1 §3.4, §4; S-0014-A2 §2; S-0014-A3 §2. Kapılar yalnız
;;;; çalıştırılmış gözlemi ve kabul kaydını okur; kendi beklenti tablolarını
;;;; saymaz.

(in-package #:reverse/json-tests)

;;; ---------------------------------------------------------------------------
;;; Oracle kaynak politikası (A1 §4.2–4.3, A2 §2.3–2.5, A3 §2)

(defparameter +oracle-policy-kind-order+
  '(:unreadable :reader-macro :package-switch :foreign-home :not-allowlisted
    :closure :place-operator :type-position)
  "Kapalı kind kümesi (A2 §2.4).")

(defparameter +oracle-allowlist-text+
  "&key &optional &rest * + - /= 1+ 1- < <= = > >= abs and append aref array
ash atom block boolean cadr car case cddr cdr char char-code char-downcase
char< char= character characterp code-char cond cons consp copy-seq decf
declare defpackage defun digit-char do dolist dotimes ecase elt endp eq eql
equal etypecase first fixnum flet floor if ignorable ignore in-package incf
integer integerp keyword keywordp labels last length let let* list list*
listp logand logior loop make-array max min minusp mod multiple-value-bind
nil not nreverse nth nthcdr null or plusp pop progn push quote rem replace
rest return return-from reverse schar second setf setq simple-array
simple-string string string-downcase string< string= stringp subseq symbol
symbol-name symbolp t the third truncate type typecase unless unsigned-byte
values vector vector-push-extend vectorp when zerop
"
  "A2 §2.5 donmuş blok, fence satırları hariç ve son LF dahil (868 octet).")

(defparameter +oracle-allowlist+
  (uiop:split-string (string-trim '(#\Newline) +oracle-allowlist-text+)
                     :separator '(#\Space #\Newline))
  "132 küçük harfli CL adı.")

(defparameter +place-operators+
  '(aref cadr car cddr cdr char elt first nth rest schar second third)
  "O6'nın 13 CL place operatörü.")

(define-condition oracle-reader-macro (error)
  ((character :initarg :character :reader oracle-reader-macro-character)))

(defun oracle-policy-readtable ()
  "Standart readtable kopyası; `#.`, `#+`, `#-`, `#=`, `##`, `#s` politika
condition'ı sinyaller (O1)."
  (let ((table (copy-readtable nil)))
    (dolist (sub-character '(#\. #\+ #\- #\= #\# #\S))
      (set-dispatch-macro-character
       #\# sub-character
       (lambda (stream character argument)
         (declare (ignore stream argument))
         (error 'oracle-reader-macro :character character))
       table))
    table))

(defun read-policy-forms (text package)
  "O1: (values forms read-violation-or-nil)."
  (let ((forms '()))
    (with-standard-io-syntax
      (let ((*read-eval* nil)
            (*package* package)
            (*readtable* (oracle-policy-readtable)))
        (with-input-from-string (stream text)
          (handler-case
              (loop
                (let ((form (read stream nil stream)))
                  (when (eq form stream)
                    (return (values (nreverse forms) nil)))
                  (push form forms)))
            (oracle-reader-macro (condition)
              (values (nreverse forms)
                      (list :reader-macro
                            (string (oracle-reader-macro-character condition)))))
            (error (condition)
              (values (nreverse forms)
                      (list :unreadable (symbol-name (type-of condition)))))))))))

(defun walk-symbols (form function)
  "FORM'daki her sembol: cons car/cdr, string olmayan array row-major (O3)."
  (labels ((walk (node)
             (cond ((symbolp node) (funcall function node))
                   ((consp node) (walk (car node)) (walk (cdr node)))
                   ((and (arrayp node) (not (stringp node)))
                    (dotimes (index (array-total-size node))
                      (walk (row-major-aref node index)))))))
    (walk form)))

(defun walk-conses (form function)
  (labels ((walk (node)
             (cond ((consp node)
                    (funcall function node)
                    (walk (car node))
                    (walk (cdr node)))
                   ((and (arrayp node) (not (stringp node)))
                    (dotimes (index (array-total-size node))
                      (walk (row-major-aref node index)))))))
    (walk form)))

(defun proper-list-length (value)
  (and (listp value) (handler-case (list-length value) (error () nil))))

(defun designator-names-p (designator name)
  (and (or (symbolp designator) (stringp designator))
       (string= (string designator) name)))

(defun package-form-violations (forms package)
  "O2 (A2 §2.3)."
  (let* ((name (package-name package))
         (violations '())
         (head (first forms))
         (switch (second forms)))
    (flet ((bad (detail) (push (list :package-switch detail) violations)))
      (unless (and (consp head) (eq (first head) 'defpackage)
                   (member (proper-list-length head) '(3 4))
                   (designator-names-p (second head) name)
                   (let ((use (third head)))
                     (and (eql (proper-list-length use) 2) (eq (first use) :use)
                          (or (symbolp (second use)) (stringp (second use)))
                          (member (string (second use)) '("CL" "COMMON-LISP")
                                  :test #'string=)))
                   (or (= (length head) 3)
                       (let ((export (fourth head)))
                         (and (proper-list-length export) (eq (first export) :export)
                              (every (lambda (entry)
                                       (or (stringp entry)
                                           (and (symbolp entry)
                                                (null (symbol-package entry)))))
                                     (rest export))))))
        (bad "first-form"))
      (unless (and (consp switch) (eq (first switch) 'in-package)
                   (eql (proper-list-length switch) 2)
                   (designator-names-p (second switch) name))
        (bad "second-form"))
      (dolist (form (nthcdr 2 forms))
        (walk-symbols form (lambda (symbol)
                             (when (member symbol '(defpackage in-package))
                               (bad (symbol-name symbol))))))
      (when (consp head)
        (walk-symbols (rest head) (lambda (symbol)
                                    (when (member symbol '(defpackage in-package))
                                      (bad "nested-in-first-form")))))
      (when (consp switch)
        (walk-symbols (rest switch) (lambda (symbol)
                                      (when (member symbol '(defpackage in-package))
                                        (bad "nested-in-second-form"))))))
    (nreverse violations)))

(defun home-allowed-p (symbol package)
  (let ((home (symbol-package symbol)))
    (or (null home) (eq home package)
        (eq home (find-package "COMMON-LISP"))
        (eq home (find-package "KEYWORD")))))

(defun symbol-violations (forms package)
  "O3 ve O4."
  (let ((violations '())
        (seen '())
        (common-lisp (find-package "COMMON-LISP")))
    (dolist (form forms)
      (walk-symbols form
                    (lambda (symbol)
                      (unless (member symbol seen :test #'eq)
                        (push symbol seen)
                        (unless (home-allowed-p symbol package)
                          (push (list :foreign-home (symbol-name symbol)) violations))
                        (when (and (eq (symbol-package symbol) common-lisp)
                                   (not (member (string-downcase (symbol-name symbol))
                                                +oracle-allowlist+ :test #'string=)))
                          (push (list :not-allowlisted (symbol-name symbol)) violations))))))
    (nreverse violations)))

(defun package-home-symbols (package)
  (let ((symbols '()))
    (do-symbols (symbol package)
      (when (eq (symbol-package symbol) package)
        (pushnew symbol symbols :test #'eq)))
    symbols))

(defun closure-violations (forms package snapshot)
  "O5 a–d (A2 §2.3, A3 §2.3)."
  (let ((defined (loop for form in forms
                       when (and (consp form) (eq (first form) 'defun) (symbolp (second form)))
                         collect (second form)))
        (violations '()))
    (flet ((bad (detail symbol)
             (push (list :closure (format nil "~A:~A" detail (symbol-name symbol))) violations)))
      (dolist (symbol (package-home-symbols package))
        ;; a
        (when (and (fboundp symbol) (not (member symbol defined :test #'eq)))
          (bad "fbound-outside-text" symbol))
        ;; c
        (when (boundp symbol) (bad "bound" symbol))
        ;; d
        (when (compiler-macro-function symbol) (bad "compiler-macro" symbol)))
      ;; b
      (when snapshot
        (let ((snapshot-symbols (mapcar #'car snapshot)))
          (unless (and (subsetp snapshot-symbols defined :test #'eq)
                       (subsetp defined snapshot-symbols :test #'eq))
            (push (list :closure "snapshot-set") violations))
          (dolist (pair snapshot)
            (let ((symbol (car pair)))
              (unless (eq (find-symbol (symbol-name symbol) package) symbol)
                (bad "snapshot-lookup" symbol))
              (unless (and (fboundp symbol) (eq (symbol-function symbol) (cdr pair)))
                (bad "snapshot-identity" symbol)))))))
    (nreverse violations)))

(defun place-violations (forms package)
  "O6."
  (let ((violations '()))
    (flet ((check (place)
             (unless (or (and (symbolp place)
                              (or (null (symbol-package place))
                                  (eq (symbol-package place) package)))
                         (and (consp place)
                              (member (first place) +place-operators+ :test #'eq)))
               (push (list :place-operator
                           (if (and (consp place) (symbolp (first place)))
                               (symbol-name (first place))
                               "place"))
                     violations))))
      (dolist (form forms)
        (walk-conses form
                     (lambda (node)
                       (case (first node)
                         ((setf)
                          (loop for rest on (rest node) by #'cddr
                                do (check (first rest))))
                         ((incf decf pop)
                          (when (consp (rest node)) (check (second node))))
                         ((push)
                          (when (consp (cddr node)) (check (third node)))))))))
    (nreverse violations)))

(defun type-position-violations (forms package)
  "O7."
  (let ((violations '())
        (common-lisp (find-package "COMMON-LISP")))
    (labels ((bad (detail) (push (list :type-position detail) violations))
             (check-spec (spec)
               (walk-symbols spec (lambda (symbol)
                                    (when (eq (symbol-package symbol) package)
                                      (bad (symbol-name symbol)))))))
      (dolist (form forms)
        (walk-symbols form (lambda (symbol)
                             (when (and (eq (symbol-package symbol) package)
                                        (string= (symbol-name symbol) "OF-TYPE"))
                               (bad "OF-TYPE"))))
        (walk-conses form
                     (lambda (node)
                       (case (first node)
                         ((the)
                          (when (consp (rest node)) (check-spec (second node))))
                         ((typecase etypecase)
                          (when (consp (rest node))
                            (dolist (clause (cddr node))
                              (when (consp clause) (check-spec (first clause))))))
                         ((declare)
                          (dolist (clause (rest node))
                            (when (consp clause)
                              (unless (and (symbolp (first clause))
                                           (eq (symbol-package (first clause)) common-lisp))
                                (bad "declare-clause"))
                              (when (and (eq (first clause) 'type) (consp (rest clause)))
                                (check-spec (second clause))))))
                         ((make-array)
                          (loop for rest on (cddr node) by #'cddr
                                when (eq (first rest) :element-type)
                                  do (let ((value (second rest)))
                                       (if (and (eql (proper-list-length value) 2)
                                                (eq (first value) 'quote))
                                           (check-spec (second value))
                                           (bad "element-type-not-quoted"))))))))))
    (nreverse violations)))

(defun oracle-policy-violations (text package snapshot)
  "A1 §4.2: `(kind detail)` listesi. Okuma hatasında o ana kadar okunan
formların ihlallerine okuma ihlali eklenir."
  (multiple-value-bind (forms read-violation) (read-policy-forms text package)
    (append (package-form-violations forms package)
            (symbol-violations forms package)
            (closure-violations forms package snapshot)
            (place-violations forms package)
            (type-position-violations forms package)
            (when read-violation (list read-violation)))))

(defun oracle-policy-kinds (violations)
  "Tekrarsız kind kümesi, kapalı kümenin sırasıyla."
  (remove-if-not (lambda (kind) (member kind violations :key #'first))
                 +oracle-policy-kind-order+))

(defun read-oracle-source ()
  "İkinci salt-okunur repo okuması (A1 §3.1): `tests/json/oracle.lisp` metni."
  (with-open-file (stream (uiop:subpathname (repo-root) "tests/json/oracle.lisp")
                          :direction :input :external-format :utf-8)
    (let ((text (make-string (file-length stream))))
      (subseq text 0 (read-sequence text stream)))))

;;; Sentetik rotalar (A2 §2.6, A3 §2.4)

(defparameter +probe-package-name+ "REVERSE/JSON-TESTS/ORACLE-POLICY-PROBE")

(defparameter +probe-header+
  "(defpackage #:reverse/json-tests/oracle-policy-probe (:use #:cl))
(in-package #:reverse/json-tests/oracle-policy-probe)
")

(defparameter +oracle-policy-routes+
  '((:clean "(defun oracle-entry (n) (if (zerop n) 0 (1+ n)))" ())
    (:qualified "(defun oracle-entry (m) (reverse-json:encode-report-model m))"
     (:foreign-home))
    (:lookup "(defun oracle-entry () (find-symbol \"ENCODE-REPORT-MODEL\" \"REVERSE-JSON\"))"
     (:not-allowlisted))
    (:coercion "(defun oracle-entry (m) (funcall (coerce 'encode 'function) m))"
     (:not-allowlisted))
    (:reader "(defun oracle-entry (m) #.(reverse-json:encode-report-model m))"
     (:reader-macro))
    (:package-switch "(in-package #:reverse-json)
(defun oracle-entry (m) (encode-report-model m))"
     (:package-switch))
    (:closure "(defun oracle-entry (m) (helper m))" (:closure))
    (:setf-closure "(defun oracle-entry (m) (setf (production-proxy m) 1))"
     (:place-operator))
    (:value-closure "(defun oracle-entry () production-table)" (:closure))
    (:compiler-macro-closure "(defun oracle-entry (m) m)" (:closure))
    (:type-position "(defun oracle-entry (m) (etypecase m (production-node 1)))"
     (:type-position))
    (:function-redefinition "(defun oracle-entry (n) (if (zerop n) 0 (1+ n)))" (:closure)))
  "(rota iki-başlık-sonrası-formlar beklenen-kind-kümesi).")

(defun install-route-fixture (route package)
  "Test kodundaki fixture; sembolü probe package'ına intern eder. SNAPSHOT'u
döndürür (yalnız FUNCTION-REDEFINITION için NIL değildir)."
  (flet ((probe (name) (intern name package)))
    (case route
      (:closure
       (setf (symbol-function (probe "HELPER")) (lambda (value) value))
       nil)
      (:setf-closure
       (setf (fdefinition (list 'setf (probe "PRODUCTION-PROXY")))
             (lambda (value object) (declare (ignore object)) value))
       nil)
      (:value-closure
       (setf (symbol-value (probe "PRODUCTION-TABLE")) (list :table))
       nil)
      (:compiler-macro-closure
       (setf (compiler-macro-function (probe "ORACLE-ENTRY"))
             (lambda (form environment) (declare (ignore environment)) form))
       nil)
      (:function-redefinition
       (let* ((entry (probe "ORACLE-ENTRY"))
              (first-function (lambda (n) n)))
         (setf (symbol-function entry) first-function)
         (let ((snapshot (list (cons entry first-function))))
           (setf (symbol-function entry) (lambda (n) (1+ n)))
           snapshot)))
      (t nil))))

(defun probe-route-violations (route)
  "ROUTE girdisini taze probe package'ında politikaya verir; package
unwind-protect içinde silinir. Önceden varsa hata."
  (let ((entry (assoc route +oracle-policy-routes+)))
    (unless entry (error "Bilinmeyen rota."))
    (when (find-package +probe-package-name+)
      (error "Probe package'ı önceden var."))
    (let ((package (make-package +probe-package-name+ :use '("COMMON-LISP"))))
      (unwind-protect
           (let ((snapshot (install-route-fixture route package)))
             (oracle-policy-violations (concatenate 'string +probe-header+ (second entry))
                                       package snapshot))
        (delete-package package)))))

(defun route-expected-kinds (route)
  (third (assoc route +oracle-policy-routes+)))

;;; ---------------------------------------------------------------------------
;;; Kabul haritası (S-0014 §4, §3.3 madde 5)

(defparameter +acceptance-map+
  '((:a01 . "EXPORT-SURFACE-IS-EXACT-TEN") (:a01 . "CORE-SURFACE-AND-CLOSURE-UNCHANGED")
    (:a02 . "FIELD-TABLE-ROWS-COUNTED-ONCE")
    (:a03 . "ADAPTER-CODE-COVERAGE-FROM-EXECUTED-FIXTURES")
    (:a04 . "CORE-DIRECT-CAUSES-ARE-EXACT-SIXTEEN")
    (:a04 . "CORE-RELATIONAL-CAUSES-ARE-EXACT-ELEVEN")
    (:a04 . "REDERIVATION-CODES-ARE-EXACT-FIFTEEN")
    (:a05 . "STRUCTURAL-CASES-EXACT-OFFSETS") (:a05 . "ESCAPE-PRECEDENCE-AND-EOF-CUT-ESCAPE")
    (:a05 . "HIGH-SURROGATE-SUCCESSOR-TRIPLE")
    (:a06 . "RESOURCE-LIMITS-BOTH-DIRECTIONS") (:a06 . "STRING-LIMIT-SOURCE-FORMS")
    (:a07 . "NON-ASCII-NUMBER-PRECEDENCE")
    (:a08 . "UTF8-BOM-NUL-SURROGATE-STAGES") (:a08 . "S1-DEFENSE-INPUTS-STOP-BEFORE-SHASHT")
    (:a09 . "SCHEMA-KEYS-TYPES-AND-NULLS")
    (:a10 . "EVIDENCE-NULLABILITY-MATRIX") (:a10 . "D11-TRAVERSAL-COUNTEREXAMPLES")
    (:a11 . "SIGNED64-EDGES-AND-METRICS")
    (:a12 . "ROUND-TRIP-REPORT-ENCODE-AND-GOLDENS")
    (:a13 . "ENCODE-DOMAIN-FAIL-CLOSED") (:a13 . "ENCODE-CORE-CAUSE-FIXTURES")
    (:a13 . "NO-CALLER-INPUT-MUTATION")
    (:a14 . "RUN-CAUSE-D12-VERSUS-E1")
    (:a15 . "PATH-DICTIONARIES-USE-REAL-KEYS")
    (:a16 . "RECORD-PSEUDO-FIELD-PATHS")
    (:a17 . "REDERIVATION-CAUSE-IS-TWO-ELEMENT")
    (:a18 . "D6-DEFENSE-MAPPING-AND-BREACH-COUNTER")
    (:a19 . "READER-FILE-FIXTURES") (:a19 . "WRITER-REAL-FILESYSTEM-OUTCOMES")
    (:a19 . "WRITER-SEAM-FAULT-OUTCOMES") (:a19 . "WRITER-FORBIDDEN-OPERATIONS-STATIC")
    (:a20 . "NO-SYMBOL-CREATED-FROM-INPUT") (:a20 . "PRODUCTION-FORBIDDEN-OPERATIONS-STATIC")
    (:a21 . "GOLDENS-ARE-LITERAL-CONTRACT-BYTES")
    (:a21 . "ORACLE-SOURCE-INDEPENDENT-OF-PRODUCTION")
    (:a22 . "PUBLIC-ARGUMENT-GATES") (:a22 . "WRITER-GATE-ORDER-OPENS-NOTHING")
    (:a22 . "GENERAL-VECTOR-OCTETS-REJECTED")
    (:x1 . "INSTALLED-SBCL-EXCLUSIVE-OPEN-AND-ABORT-UNLINK")
    (:x2 . "HIGH-SURROGATE-SUCCESSOR-TRIPLE") (:x2 . "ESCAPE-PRECEDENCE-AND-EOF-CUT-ESCAPE")
    (:b1 . "SINGLE-AND-PANEL-PACKAGE-AND-REPORT-DIRECTIONS")
    (:b2 . "MIXED-MODE-ROUND-TRIP")
    (:b3 . "SINGLE-SOURCE-ID-EXACT-AND-FRESH")
    (:b4 . "SINGLE-MODE-INVARIANCE-ALL-INPUTS") (:b4 . "SINGLE-RESIDUAL-DIAGNOSTIC-ABSENT")
    (:b5 . "PANEL-COMPOSITION-LOCATION-FIRST-DEFECT")
    (:b6 . "NEGATIVE-PATHS-PRODUCE-NO-OCTETS-OR-FILES")
    (:c1 . "PANEL-REVIEW-MODES-AND-RETIRED-CAUSE-ARE-EXACT")
    (:c2 . "PANEL-PARTICIPANT-COUNTS-AND-NO-MODEL-RESILIENCE")
    (:c3 . "PANEL-DUPLICATE-ASSESSMENT-PATHS-ARE-EXACT")
    (:c4 . "PANEL-CLAIM-STATES-ARE-EXACT")
    (:c5 . "PANEL-TECHNICAL-RELATION-MATRIX-IS-EXACT")
    (:c6 . "PANEL-MIXED-REUSE-ATTRIBUTION-AND-NO-FABRICATION")
    (:c7 . "PANEL-DIRECT-AND-REDERIVATION-CAUSES-ARE-EXACT")
    (:c8 . "MANUAL-SINGLE-BYTES-AND-GOLDENS-UNCHANGED"))
  "S-0014 §4 tablosunun (id . test-adı) çiftleri; :b1–:b6 DATA-ADAPTER §14.1
maddeleri 1–6'dır (B09 S2, S-0026); :c1–:c8 §14.2 maddeleri 1–8'dir (B10 S2,
S-0028).")

(defun acceptance-map-violations (map log)
  "MAP'teki her çift LOG'da kayıtlı olmalı; LOG'da MAP'te olmayan id veya
çift olmamalı."
  (let ((violations '()))
    (dolist (pair map)
      (unless (member pair log :test #'equal)
        (push (list :not-executed (car pair) (cdr pair)) violations)))
    (dolist (pair log)
      (unless (assoc (car pair) map)
        (push (list :unmapped-id (car pair) (cdr pair)) violations))
      (unless (member pair map :test #'equal)
        (push (list :unmapped-pair (car pair) (cdr pair)) violations)))
    (nreverse violations)))

;;; ---------------------------------------------------------------------------
;;; Kod kapsama kapısı (contract §9.1, §14.3; S-0014 §3.3 madde 4)

(defparameter +adapter-codes+
  '((:invalid-argument (:argument) (:empty))
    (:file-not-found (:file) (:empty))
    (:file-exists (:file) (:empty))
    (:file-io (:file) (:empty))
    (:input-too-large (:byte) (:empty))
    (:output-too-large (:output) (:empty))
    (:invalid-utf8 (:byte) (:empty))
    (:bom-forbidden (:byte) (:empty))
    (:non-ascii-token (:byte) (:empty))
    (:invalid-unicode-escape (:byte) (:empty))
    (:nul-forbidden (:byte) (:empty))
    (:string-limit (:byte) (:empty))
    (:number-token-too-long (:byte) (:empty))
    (:invalid-number (:byte) (:empty))
    (:invalid-json (:byte) (:empty))
    (:depth-limit (:package :root) (:empty))
    (:collection-limit (:package :root) (:empty))
    (:duplicate-key (:package) (:empty))
    (:unknown-format (:package) (:empty))
    (:unknown-field (:package) (:empty))
    (:missing-field (:package) (:empty))
    (:wrong-type (:package :root) (:empty))
    (:invalid-value (:package :report) (:empty))
    (:unsupported-metrics (:package :report) (:empty))
    (:core-validation (:package :report) (:one :rederivation)))
  "(code izinli-path-türleri izinli-cause-biçimleri); contract §9.1–9.2.
Her izinli cause biçimi en az bir gözlemle karşılanır.")

(defun code-coverage-violations (observations)
  "OBSERVATIONS (code path-kind cause-form …) listesinden kapsama ihlalleri."
  (let ((violations '()))
    (dolist (observation observations)
      (destructuring-bind (code kind form &rest ignored) observation
        (declare (ignore ignored))
        (let ((row (assoc code +adapter-codes+)))
          (cond ((null row) (push (list :unknown-code code) violations))
                (t
                 (unless (member kind (second row))
                   (push (list :path-kind code kind) violations))
                 (unless (member form (third row))
                   (push (list :cause-form code form) violations)))))))
    (dolist (row +adapter-codes+)
      (dolist (form (third row))
        (unless (find-if (lambda (observation)
                           (and (eq (first observation) (first row))
                                (member (second observation) (second row))
                                (eq (third observation) form)))
                         observations)
          (push (list :missing (first row) form) violations))))
    (nreverse violations)))

(defun synthetic-complete-observations ()
  "Her code ve izinli cause biçimi için tek sentetik gözlem (C2)."
  (loop for row in +adapter-codes+
        nconc (loop for form in (third row)
                    collect (list (first row) (first (second row)) form '() '()))))

;;; ---------------------------------------------------------------------------
;;; Oracle byte sapması (C3)

(defun oracle-drift-octets (drift)
  "Golden paketin production byte'ları. DRIFT T ise header'ın ilk iki key'i
yer değiştirir ve `/` `\\/` yazılır."
  (let ((octets (golden-review-octets)))
    (if drift
        (let* ((text (map 'string #'code-char octets))
               (old "\"header\":{\"id\":\"RPT\",\"source-kind\":\"human\",")
               (new "\"header\":{\"source-kind\":\"human\",\"id\":\"RPT\",")
               (position (search old text)))
          (unless position (error "Drift fixture metni bulunamadı."))
          (let ((swapped (concatenate 'string (subseq text 0 position) new
                                      (subseq text (+ position (length old))))))
            (utf8 (with-output-to-string (stream)
                    (loop for character across swapped
                          do (if (char= character #\/)
                                 (write-string "\\/" stream)
                                 (write-char character stream)))))))
        octets)))

;;; ---------------------------------------------------------------------------
;;; Scratch kapısı fixture'ları (A1 §3.4)

(defvar *escape-parent-created* nil)

(defun direct-escape-path ()
  (uiop:subpathname (repo-root) "STATUS.md"))

(defun lexical-escape-path ()
  (uiop:parse-native-namestring
   (concatenate 'string (uiop:native-namestring (scratch-root)) "../escape-target")))

(defun escape-parent-path ()
  "`ln -s .. R/escape-parent` (süreçte bir kez); P = R/escape-parent/escape-target."
  (unless *escape-parent-created*
    (scratch-symlink ".." (uiop:subpathname (scratch-root) "escape-parent"))
    (setf *escape-parent-created* t))
  (uiop:subpathname (scratch-root) "escape-parent/escape-target"))

(defun native-starts-with-root-p (path)
  (let ((native (uiop:native-namestring path))
        (root (uiop:native-namestring (scratch-root))))
    (and (>= (length native) (length root))
         (string= root native :end2 (length root)))))

(defun lexical-premise-p (path)
  (and (native-starts-with-root-p path)
       (member ".." (uiop:split-string (uiop:native-namestring path) :separator "/")
               :test #'string=)
       t))

(defun symlink-parent-premise-p (path)
  (let ((parent (truename (uiop:subpathname (scratch-root) "escape-parent/")))
        (root (namestring (scratch-root))))
    (and (native-starts-with-root-p path)
         (not (and (>= (length (namestring parent)) (length root))
                   (string= root (namestring parent) :end2 (length root)))))))

(defun scratch-escape-signaled-p (path)
  (handler-case (progn (scratch-path path) nil)
    (scratch-escape () t)))

;;; ---------------------------------------------------------------------------
;;; Kabul paketi: A21 oracle bağımsızlığı ve en son A03 kod kapsaması

(in-package #:reverse/json-tests/acceptance)

(deftest oracle-source-independent-of-production
  (ok (= (length +oracle-allowlist+) 132)
      "A21 oracle allowlist has 132 names")
  (ok (= (length +oracle-allowlist-text+) 868)
      "A21 oracle allowlist block is 868 octets")
  (ok (null (oracle-policy-violations (read-oracle-source)
                                      (find-package "REVERSE/JSON-TESTS/ORACLE")
                                      *oracle-function-snapshot*))
      "A21 oracle source satisfies the policy")
  (ok (= (length *oracle-function-snapshot*) 9) "A21 oracle snapshot has the nine functions")
  (note-acceptance :a21 'oracle-source-independent-of-production))

;;; A03 bu package'ın son testidir: önceki bütün kabul fixture'larının
;;; çalıştırılmış gözlemini okur.
(deftest adapter-code-coverage-from-executed-fixtures
  (ok (= (length +adapter-codes+) 25) "A03 closed code set has 25 codes")
  (ok (plusp (length *observations*)) "A03 executed observations exist")
  (ok (null (code-coverage-violations *observations*))
      "A03 every code observed with exact path kind and cause form")
  (note-acceptance :a03 'adapter-code-coverage-from-executed-fixtures))

;;; ---------------------------------------------------------------------------
;;; REACHABILITY — aynı süreçte en son koşar

(in-package #:reverse/json-tests/reachability)

(deftest acceptance-map-fully-executed
  (ok (= (length +acceptance-map+) 57) "REACHABILITY acceptance map has 57 pairs")
  (ok (null (acceptance-map-violations +acceptance-map+ *acceptance-log*))
      "REACHABILITY every mapped test executed and no unmapped id"))

(defparameter +single-acceptance-items+ '(:b1 :b2 :b3 :b4 :b5 :b6)
  "DATA-ADAPTER §14.1 maddeleri 1–6 (B09 S2, S-0026).")

(defun single-coverage-gaps (map log)
  "Her §14.1 maddesi MAP'te en az bir teste sahip ve o testlerin hepsi LOG'da
çalışmış olmalı; eksikler fail-closed listelenir."
  (let ((gaps '()))
    (dolist (item +single-acceptance-items+)
      (let ((pairs (remove-if-not (lambda (pair) (eq (car pair) item)) map)))
        (if (null pairs)
            (push (list :unmapped-item item) gaps)
            (dolist (pair pairs)
              (unless (member pair log :test #'equal)
                (push (list :not-executed item (cdr pair)) gaps))))))
    (nreverse gaps)))

(deftest single-acceptance-coverage-gate
  (ok (equal (single-coverage-gaps (remove :b4 +acceptance-map+ :key #'car) *acceptance-log*)
             '((:unmapped-item :b4)))
      "SINGLE-COVERAGE-GAP-RED-001 dropped §14.1 item is reported")
  (ok (equal (single-coverage-gaps +acceptance-map+ (remove :b2 *acceptance-log* :key #'car))
             '((:not-executed :b2 "MIXED-MODE-ROUND-TRIP")))
      "SINGLE-COVERAGE-GAP-RED-001 unexecuted §14.1 test is reported")
  (ok (null (single-coverage-gaps +acceptance-map+ *acceptance-log*))
      "SINGLE-COVERAGE-GAP-GREEN-001 every §14.1 item mapped and executed"))

(defparameter +panel-acceptance-items+ '(:c1 :c2 :c3 :c4 :c5 :c6 :c7 :c8)
  "DATA-ADAPTER §14.2 maddeleri 1–8 (B10 S2, S-0028).")

(defun panel-coverage-gaps (map log)
  "Her §14.2 maddesi MAP'te en az bir teste sahip ve o testlerin hepsi LOG'da
çalışmış olmalı; eksikler fail-closed listelenir."
  (let ((gaps '()))
    (dolist (item +panel-acceptance-items+)
      (let ((pairs (remove-if-not (lambda (pair) (eq (car pair) item)) map)))
        (if (null pairs)
            (push (list :unmapped-item item) gaps)
            (dolist (pair pairs)
              (unless (member pair log :test #'equal)
                (push (list :not-executed item (cdr pair)) gaps))))))
    (nreverse gaps)))

(deftest panel-acceptance-coverage-gate
  (ok (equal (panel-coverage-gaps (remove :c5 +acceptance-map+ :key #'car) *acceptance-log*)
             '((:unmapped-item :c5)))
      "PANEL-ACCEPTANCE-COVERAGE-RED-001 dropped §14.2 item is reported")
  (ok (equal (panel-coverage-gaps +acceptance-map+ (remove :c2 *acceptance-log* :key #'car))
             '((:not-executed :c2 "PANEL-PARTICIPANT-COUNTS-AND-NO-MODEL-RESILIENCE")))
      "PANEL-ACCEPTANCE-COVERAGE-RED-002 unexecuted §14.2 test is reported")
  (ok (null (panel-coverage-gaps +acceptance-map+ *acceptance-log*))
      "PANEL-ACCEPTANCE-COVERAGE-GREEN-001 every §14.2 item mapped and executed"))

;;; ---------------------------------------------------------------------------
;;; C1 — kabul kapısı

(in-package #:reverse/json-tests/acceptance-gate-green)

(deftest acceptance-gate-accepts-executed-map
  (let ((*acceptance-log* (list (cons :s2 "SYNTHETIC-TWO") (cons :s1 "SYNTHETIC-ONE"))))
    (ok (null (acceptance-map-violations
               (list (cons :s1 "SYNTHETIC-ONE") (cons :s2 "SYNTHETIC-TWO"))
               *acceptance-log*))
        "C1 green executed synthetic map has no violation")))

(in-package #:reverse/json-tests/acceptance-gate-red)

(deftest acceptance-gate-red
  (let ((*acceptance-log* (list (cons :s1 "SYNTHETIC-ONE"))))
    (ok (null (acceptance-map-violations
               (list (cons :s1 "SYNTHETIC-ONE") (cons :s2 "SYNTHETIC-NEVER-RUN"))
               *acceptance-log*))
        "C1 red synthetic map with a never-run test")))

;;; ---------------------------------------------------------------------------
;;; C2 — kod kapısı

(in-package #:reverse/json-tests/code-gate-green)

(deftest code-gate-accepts-complete-observations
  (ok (null (code-coverage-violations (synthetic-complete-observations)))
      "C2 green complete synthetic observations"))

(in-package #:reverse/json-tests/code-gate-red)

(deftest code-gate-red
  (ok (null (code-coverage-violations
             (remove :string-limit (synthetic-complete-observations) :key #'first)))
      "C2 red synthetic observations without string-limit"))

;;; ---------------------------------------------------------------------------
;;; C3 — oracle byte sapması

(in-package #:reverse/json-tests/oracle-drift-green)

(deftest oracle-drift-accepts-production-bytes
  (ok (equalp (oracle-drift-octets nil) (canonical-octets (golden-review-tree)))
      "C3 green production bytes equal oracle bytes"))

(in-package #:reverse/json-tests/oracle-drift-red)

(deftest oracle-drift-red
  (ok (equalp (oracle-drift-octets t) (canonical-octets (golden-review-tree)))
      "C3 red drifted bytes compared with oracle bytes"))

;;; ---------------------------------------------------------------------------
;;; C5 — fault seam

(in-package #:reverse/json-tests/fault-seam-green)

(deftest fault-seam-injects
  (multiple-value-bind (result injections present aborts) (run-fault-seam-f1 "c5-green" t)
    (ok (= injections 1) "C5 green injection count is one")
    (ok (eq (second result) :file-io) "C5 green public code is file-io")
    (ok (and (not present) (= aborts 1)) "C5 green target absent after one abort"))
  (ok (writer-seams-original-p) "C5 green seams restored"))

(in-package #:reverse/json-tests/fault-seam-red)

(deftest fault-seam-red
  (multiple-value-bind (result injections) (run-fault-seam-f1 "c5-red" nil)
    (ok (= injections 1) "C5 red injection count is one")
    (ok (eq (second result) :file-io) "C5 red public code is file-io")))

;;; ---------------------------------------------------------------------------
;;; C4 — scratch kapısı (A1 §3.4)

(in-package #:reverse/json-tests/scratch-guard-green)

(deftest scratch-guard-admits-fresh-path
  (let ((directory (scratch-dir "sg")))
    (ok (pathnamep (scratch-path (scratch-file directory "fresh.json")))
        "C4 fresh path under an existing parent is admitted")
    (ok (pathnamep (scratch-path (uiop:subpathname directory "missing/out.json")))
        "C4 path with one missing parent is admitted")))

(deftest scratch-guard-rejects-direct-escape
  (ok (scratch-escape-signaled-p (direct-escape-path))
      "C4 repository STATUS.md path is rejected"))

(deftest scratch-guard-rejects-lexical-traversal
  (let ((path (lexical-escape-path)))
    (ok (lexical-premise-p path)
        "C4 lexical premise: path starts with R and has a dot-dot segment")
    (ok (scratch-escape-signaled-p path)
        "C4 lexical traversal is rejected")))

(deftest scratch-guard-rejects-symlinked-parent
  (let ((path (escape-parent-path)))
    (ok (symlink-parent-premise-p path)
        "C4 symlink premise: path starts with R and its parent resolves outside R")
    (ok (scratch-escape-signaled-p path)
        "C4 symlinked parent is rejected")))

(in-package #:reverse/json-tests/scratch-guard-direct-red)

(deftest scratch-guard-direct-red
  (ok (pathnamep (scratch-path (direct-escape-path)))
      "C4 red direct escape returns a pathname"))

(in-package #:reverse/json-tests/scratch-guard-lexical-red)

(deftest scratch-guard-lexical-red
  (ok (pathnamep (scratch-path (lexical-escape-path)))
      "C4 red lexical traversal returns a pathname"))

(in-package #:reverse/json-tests/scratch-guard-symlink-parent-red)

(deftest scratch-guard-symlink-parent-red
  (ok (pathnamep (scratch-path (escape-parent-path)))
      "C4 red symlinked parent returns a pathname"))

;;; ---------------------------------------------------------------------------
;;; C9 — oracle politikası

(in-package #:reverse/json-tests/oracle-policy-green)

(deftest oracle-policy-classifies-synthetic-routes
  (ok (= (length +oracle-policy-routes+) 12)
      "C9 twelve synthetic routes")
  (dolist (entry +oracle-policy-routes+)
    (ok (equal (oracle-policy-kinds (probe-route-violations (first entry)))
               (third entry))
        "C9 synthetic route kind set")))

(in-package #:reverse/json-tests/oracle-policy-qualified-red)

(deftest oracle-policy-qualified-red
  (ok (null (probe-route-violations :qualified))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-lookup-red)

(deftest oracle-policy-lookup-red
  (ok (null (probe-route-violations :lookup))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-coercion-red)

(deftest oracle-policy-coercion-red
  (ok (null (probe-route-violations :coercion))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-reader-red)

(deftest oracle-policy-reader-red
  (ok (null (probe-route-violations :reader))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-package-switch-red)

(deftest oracle-policy-package-switch-red
  (ok (null (probe-route-violations :package-switch))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-closure-red)

(deftest oracle-policy-closure-red
  (ok (null (probe-route-violations :closure))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-setf-closure-red)

(deftest oracle-policy-setf-closure-red
  (ok (null (probe-route-violations :setf-closure))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-value-closure-red)

(deftest oracle-policy-value-closure-red
  (ok (null (probe-route-violations :value-closure))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-compiler-macro-closure-red)

(deftest oracle-policy-compiler-macro-closure-red
  (ok (null (probe-route-violations :compiler-macro-closure))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-type-position-red)

(deftest oracle-policy-type-position-red
  (ok (null (probe-route-violations :type-position))
      "C9 red route has no violation"))

(in-package #:reverse/json-tests/oracle-policy-function-redefinition-red)

(deftest oracle-policy-function-redefinition-red
  (ok (null (probe-route-violations :function-redefinition))
      "C9 red route has no violation"))
