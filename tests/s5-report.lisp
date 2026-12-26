;;;; tests/s5-report.lisp — S5: O2 rederivation kodu, çok-baytlı 4 MiB sınırı,
;;;; build faz 1 koleksiyon dalları, §12.21 ve §12.23 kapsam testleri.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0010 K4.1–K4.4 (P-0011), S-0010-A4
;;;; K4.6 ve S-0010-A5 K4.7 (P-0012). Public
;;;; işlevler `reverse:` adlarıyla çağrılır; fixture kurma ve bağımsız gözlem
;;;; private sembol kullanabilir (contract §7, O2 (a)). Pahalı üretim assertion
;;;; zamanlayıcısının dışında yapılır (F6 dersi). Assertion açıklamaları ve
;;;; test verisi ASCII'dir; iki-baytlı karakter `code-char` ile kurulur.

(defpackage #:reverse/tests/s5
  (:use #:cl #:rove))

(in-package #:reverse/tests/s5)

;;; ---------------------------------------------------------------------------
;;; K4.1 — 15 değerli rederivation kod tablosu (B10 S2, S-0028)

(defparameter +reachable-condition-classes+
  '(reverse::invalid-record-type reverse::size-limit-exceeded
    reverse::global-id-collision
    reverse::invalid-claim-record reverse::unknown-evidence-reference
    reverse::evidence-claim-mismatch reverse::invalid-evidence-record
    reverse::incomplete-verification-run reverse::malformed-verification-run-stamp
    reverse::invalid-verification-run-record reverse::test-run-verdict-mismatch
    reverse::proof-run-verdict-mismatch reverse::proof-context-mismatch
    reverse::invalid-panel-participant-count reverse::duplicate-panel-assessment)
  "Contract §7.5 adım 6 (S-0010 K1/D3; B10 S2) sırasıyla erişilebilir 15 sınıf.")

(defparameter +expected-condition-codes+
  '(:invalid-record-type :size-limit-exceeded
    :global-id-collision
    :invalid-claim-record :unknown-evidence-reference
    :evidence-claim-mismatch :invalid-evidence-record
    :incomplete-verification-run :malformed-verification-run-stamp
    :invalid-verification-run-record :test-run-verdict-mismatch
    :proof-run-verdict-mismatch :proof-context-mismatch
    :invalid-panel-participant-count :duplicate-panel-assessment)
  "Bağımsız yazılmış beklenen kodlar; production tablosundan türetilmez.")

(deftest rederivation-code-table-is-exact-15
  (let ((codes (mapcar (lambda (class)
                         (reverse::rederivation-condition-code (make-condition class)))
                       +reachable-condition-classes+)))
    (ok (= (length codes) 15))
    (ok (equal codes +expected-condition-codes+))
    (ok (every (lambda (code)
                 (and (symbolp code)
                      (eq (symbol-package code) (find-package "KEYWORD"))))
               codes))
    (ok (= (length (remove-duplicates codes)) 15))
    (ok (every (lambda (class code) (string= (symbol-name class) (symbol-name code)))
               +reachable-condition-classes+ codes))))

;;; ---------------------------------------------------------------------------
;;; K4.2 — gözlenen tanı verisinde REVERSE sembolü yok

(defun capture-report-model-condition (thunk)
  (handler-case (progn (funcall thunk) nil)
    (reverse::invalid-report-model (condition) condition)))

(defun diagnostic-symbols (value)
  "VALUE içindeki bütün sembolleri özyinelemeli toplar (dairesel vektör güvenli)."
  (let ((seen (make-hash-table :test #'eq))
        (symbols '()))
    (labels ((walk (item)
               (cond ((symbolp item) (push item symbols))
                     ((stringp item) nil)
                     ((reverse::diagnostic-p item)
                      (walk (reverse::diagnostic-field item))
                      (walk (reverse::diagnostic-code item))
                      (walk (reverse::diagnostic-payload item)))
                     ((vectorp item)
                      (unless (gethash item seen)
                        (setf (gethash item seen) t)
                        (map nil #'walk item)))
                     ((consp item) (walk (car item)) (walk (cdr item))))))
      (walk value))
    symbols))

(defun reverse-package-symbol-p (symbol)
  (eq (symbol-package symbol) (find-package "REVERSE")))

(defun rederive-evidence-model ()
  "S4 `rel-rederive` biçimi: P1 `detail` eksik."
  (let* ((base (reverse/tests/s4::golden-model))
         (closure (reverse::report-model-evidence-closure base))
         (p1 (reverse/tests/s4:make-evidence-like (aref closure 0)
                                                  :detail reverse::+missing+)))
    (reverse/tests/s4:make-model-like base :evidence-closure
                                      (vector p1 (aref closure 1)))))

(defun rederive-claim-model ()
  "S4 `malformed-closure-content-is-total` biçimi: integer evidence-id."
  (let* ((base (reverse/tests/s4::golden-model))
         (claim (reverse/tests/s4:make-claim-like
                 (aref (reverse::report-model-claims base) 0)
                 :evidence-ids (vector 1))))
    (reverse/tests/s4:make-model-like base :claims (vector claim)
                                           :evidence-closure (vector)
                                           :run-closure (vector)
                                           :classifications (vector))))

(deftest rederivation-diagnostics-carry-no-reverse-symbol
  (dolist (entry
           (list
            (list "invalid-evidence-record" (rederive-evidence-model)
                  :invalid-evidence-record
                  '(reverse::invalid-report-model
                    (:vector (:record :report-rederivation-failed
                              (:vector :invalid-evidence-record
                               (:vector "P1"
                                (:vector (:detail :missing-detail
                                          :not-applicable))))))))
            (list "invalid-claim-record" (rederive-claim-model)
                  :invalid-claim-record
                  '(reverse::invalid-report-model
                    (:vector (:record :report-rederivation-failed
                              (:vector :invalid-claim-record
                               (:vector
                                (:vector (:evidence-ids :invalid-evidence-id
                                          :not-applicable))))))))))
    (destructuring-bind (name model code expected) entry
      (let* ((condition (capture-report-model-condition
                         (lambda () (reverse:render-report model :markdown))))
             (symbols (and condition
                           (diagnostic-symbols
                            (reverse::invalid-report-model-diagnostics condition)))))
        (ok condition (format nil "~A: invalid-report-model signalled" name))
        (ok (member code symbols) (format nil "~A: code present in diagnostic data" name))
        (ok (notany #'reverse-package-symbol-p symbols)
            (format nil "~A: no REVERSE-package symbol" name))
        (ok (and condition
                 (equal (reverse/tests/s4:condition-summary condition) expected))
            (format nil "~A: exact diagnostic" name))))))

;;; ---------------------------------------------------------------------------
;;; K4.3 — çok-baytlı 4 MiB Markdown sınırı

(defparameter +markdown-limit+ 4194304)
(defparameter +two-byte-char+ (code-char #xE7) "U+00E7, UTF-8'de iki bayt.")

(defun utf8-length (string)
  "Production'dan bağımsız UTF-8 bayt uzunluğu."
  (loop for char across string
        sum (let ((code (char-code char)))
              (cond ((< code #x80) 1)
                    ((< code #x800) 2)
                    ((< code #x10000) 3)
                    (t 4)))))

(defun multibyte-size-model (target)
  "Markdown UTF-8 uzunluğu exact TARGET bayt olacak model.
Detaylar iki-baytlı karakter, gerekirse tek bir `x` taşır. Değerler: model ve
beklenen Markdown karakter sayısı."
  (let* ((count 70)
         (ids (loop for i below count collect (format nil "E~3,'0D" i)))
         (claim (reverse/tests/s3::make-claim :id "C" :evidence-ids ids))
         (header-id "HEADER")
         (make-evidence
           (lambda (details)
             (map 'simple-vector
                  (lambda (id detail)
                    (reverse/tests/s3::make-ev id :claim-id "C" :detail detail))
                  ids details)))
         (base (reverse:build-report-model
                (reverse/tests/s4:make-header :id header-id)
                (vector claim)
                (funcall make-evidence (make-list count :initial-element ""))
                (vector)))
         (base-text (reverse:render-report base :markdown))
         (remaining (- target (utf8-length base-text)))
         (added-chars 0)
         (details '()))
    (assert (<= 0 remaining (* count 65536)))
    (loop repeat count do
      (let* ((part (min 65536 remaining))
             (pairs (floor part 2))
             (detail (concatenate 'string
                                  (make-string pairs :initial-element +two-byte-char+)
                                  (make-string (- part (* 2 pairs))
                                               :initial-element #\x))))
        (push detail details)
        (incf added-chars (length detail))
        (decf remaining part)))
    (assert (zerop remaining))
    (values (reverse:build-report-model
             (reverse/tests/s4:make-header :id header-id)
             (vector claim)
             (funcall make-evidence (nreverse details))
             (vector))
            (+ (length base-text) added-chars))))

(deftest multibyte-markdown-byte-limit-below-and-equal
  (dolist (target (list (1- +markdown-limit+) +markdown-limit+))
    (multiple-value-bind (model expected-chars) (multibyte-size-model target)
      (let* ((text (reverse:render-report model :markdown))
             (bytes (utf8-length text))
             (chars (length text)))
        (ok (= bytes target) (format nil "~D-byte target" target))
        (ok (= chars expected-chars) (format nil "~D: character count" target))
        (ok (< chars target) (format nil "~D: characters < bytes" target))))))

(deftest multibyte-markdown-byte-limit-over
  (multiple-value-bind (model expected-chars)
      (multibyte-size-model (1+ +markdown-limit+))
    (let ((result (reverse/tests/s4::report-condition
                   (lambda () (reverse:render-report model :markdown)))))
      (ok (< expected-chars +markdown-limit+) "character count below the limit")
      (ok (equal result '(reverse::size-limit-exceeded :markdown))))))

;;; ---------------------------------------------------------------------------
;;; K4.4 — build faz 1 koleksiyon dalları

(defun capture-type (thunk)
  "Contract condition türü, ham CL condition türü veya değer."
  (handler-case (progn (funcall thunk) (list :value))
    (reverse::manual-contract-error (condition) (list :condition (type-of condition)))
    (error (condition) (list :raw (type-of condition)))))

(deftest build-phase-1-collection-branches-are-exact
  (let ((header (reverse/tests/s4:make-header))
        (records (list (reverse/tests/s3::make-claim :id "C")
                       (reverse/tests/s3::make-ev "E1" :claim-id "C")
                       (reverse/tests/s3::make-run "R1"))))
    (loop for name in '("claims" "evidence" "runs")
          for position from 0
          for record in records
          do (dolist (bad (list nil (list record)))
               (let ((arguments (list (vector) (vector) (vector))))
                 (setf (nth position arguments) bad)
                 (ok (equal (capture-type
                             (lambda ()
                               (apply #'reverse:build-report-model header arguments)))
                            '(:condition reverse::invalid-record-type))
                     (format nil "build phase 1 ~A ~A" name
                             (if bad "one-record list" "nil"))))))))

;;; ---------------------------------------------------------------------------
;;; K4.6 — §12.21 ikinci cümle: uydurma proved + eksik run
;;; (S-0010-A4). Adım önceliği gereği run kapanışı sınıflandırma kontrolünden
;;; önce gelir; sonuç tek `unknown-run-reference` tanısıdır.

(deftest fabricated-classification-with-missing-run-is-unknown-run-reference
  (let* ((model (reverse/tests/s4:make-model-like
                 (reverse/tests/s4::fabricated-model) :run-closure (vector)))
         (classification (aref (reverse::report-model-classifications model) 0))
         (summary (reverse/tests/s4::report-condition
                   (lambda () (reverse:render-report model :markdown)))))
    (ok (eq (reverse::classification-record-kind-state classification)
            :model-assessment)
        "fabricated classification kind-state is model-assessment")
    (ok (eq (reverse::classification-record-display-label classification) :proved)
        "fabricated classification display-label is proved")
    (ok (equal summary
               '(reverse::invalid-report-model
                 (:vector (:record :unknown-run-reference (:vector "P1" "R1")))))
        "missing run wins with a single unknown-run-reference")))

;;; ---------------------------------------------------------------------------
;;; K4.7 — §12.23 build kısmı: evidence-ids'i eksik claim (S-0010-A5).
;;; build-report-model, classify-claim'in condition'ını aynen iletir.

(deftest build-forwards-missing-evidence-ids-condition-unchanged
  (let* ((claim (reverse/tests/s3::make-claim :id "C"
                                              :evidence-ids reverse::+missing+))
         (direct (reverse/tests/s4::report-condition
                  (lambda () (reverse:classify-claim claim (vector) (vector)))))
         (built (reverse/tests/s4::report-condition
                 (lambda () (reverse:build-report-model
                             (reverse/tests/s4:make-header) (vector claim)
                             (vector) (vector))))))
    (ok (equal built
               '(reverse::invalid-claim-record
                 (:diagnostics (:vector (:evidence-ids :missing-evidence-ids
                                         :not-applicable)))))
        "build result is the exact missing-evidence-ids claim condition")
    (ok (equal built direct)
        "build result equals the direct classify-claim result")))
