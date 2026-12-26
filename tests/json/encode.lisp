;;;; tests/json/encode.lisp — A04, A12–A17 ve A21 golden: core cause biçimleri,
;;;; round-trip, encode domain, run cause seçimi, path sözlükleri, :record
;;;; pseudo-field'ı, iki elemanlı re-derivation cause'u ve literal golden'lar.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §5, §7.5, §8.3–8.5, §9, §10–11,
;;;; §14.4, §14.12–14.17, §14.21; governance/DECISIONS.md S-0014 §4,
;;;; S-0014-A4. Beklenen code/path/cause değerleri contract §9 tablolarından
;;;; elle yazılmıştır.

(in-package #:reverse/json-tests/acceptance)

(defun encode-package (&rest records)
  (outcome (apply #'reverse-json:encode-review-package records)))

(defun encode-model (model)
  (outcome (reverse-json:encode-report-model model)))

(defun nul-string (prefix)
  (format nil "~A~C" prefix (code-char 0)))

(defun proof-evidence (&rest overrides)
  "Golden kimlikleriyle proof/ran/supported/checker-run evidence kaydı."
  (apply #'evidence-record
         (append overrides
                 (list :kind :proof :assumptions (vector "axiom")
                       :artifact-refs (vector "proof/p.v") :test-id :not-applicable
                       :proof-model "coq" :proof-check-kind :checker-run))))

(defun proof-evidence-tree ()
  (let ((tree (golden-evidence-tree)))
    (dolist (change (list (cons "kind" "proof") (cons "assumptions" (vector "axiom"))
                          (cons "artifact-refs" (vector "proof/p.v")) (cons "test-id" :null)
                          (cons "proof-model" "coq") (cons "proof-check-kind" "checker-run")))
      (setf tree (tree-with tree (list (car change)) (cdr change))))
    tree))

(defun with-classifications (model claims evidence runs)
  "MODEL'in claims/evidence-closure/run-closure'unu değiştirir; classification'ları
aynı claims için ilk claim'in classification'ından türetilmiş kopyalarla doldurur."
  (let ((template (aref (reverse::report-model-classifications model) 0)))
    (model-with model :claims claims :evidence-closure evidence :run-closure runs
                      :classifications
                      (map 'simple-vector
                           (lambda (claim)
                             (classification-with template
                                                  :claim-id (reverse::claim-record-id claim)))
                           claims))))

(defun captured-model-condition (code payload)
  "Core'un `signal-invalid-report-model`'iyle kurulan condition nesnesi."
  (handler-case (reverse::signal-invalid-report-model code payload)
    (reverse::invalid-report-model (condition) condition)))

(defun report-failure-outcome (code payload model)
  "S-0014-A4: R1 eşlemesinin private seam'i `%report-failure`; public R1'in
render adım 3–5 nedeniyle erişemediği dört re-derivation kodu için."
  (outcome (reverse-json::%report-failure
            (captured-model-condition :report-rederivation-failed (vector code payload))
            :derivation model)))

;;; ---------------------------------------------------------------------------
;;; A04 — 16 direct, 11 relational, 15 re-derivation (B10 S2, S-0028)

(defparameter +direct-codes+
  '(:invalid-record-type :size-limit-exceeded :global-id-collision
    :invalid-report-header :invalid-claim-record :unknown-evidence-reference
    :evidence-claim-mismatch :invalid-evidence-record :incomplete-verification-run
    :malformed-verification-run-stamp :invalid-verification-run-record
    :test-run-verdict-mismatch :proof-run-verdict-mismatch :proof-context-mismatch
    :invalid-panel-participant-count :duplicate-panel-assessment)
  "Contract §9.2 direct condition-code kümesi (16).")

(defparameter +relational-codes+
  '(:invalid-record-type :size-limit-exceeded :global-id-collision
    :claim-classification-count-mismatch :claim-classification-id-mismatch
    :evidence-closure-mismatch :orphan-evidence-record :unknown-run-reference
    :run-closure-mismatch :unreferenced-run-record :classification-mismatch)
  "Contract §9.2 relational/shape kümesi (11).")

(defparameter +rederivation-codes+
  (remove :invalid-report-header +direct-codes+)
  "MANUAL-CORE §7.5 re-derivation allowlist'i (15).")

(defun core (path &rest cause)
  (list :error :core-validation path cause))

(deftest core-direct-causes-are-exact-sixteen
  (let ((fixtures
          (list
           (list (encode-package (header-record) (vector 42) #() #())
                 (core '("claims" 0) :invalid-record-type))
           (list (encode-package (header-record) (make-array 4097 :initial-element nil) #() #())
                 (core '("claims") :size-limit-exceeded))
           (list (decode-tree (tree-with (tree-with (golden-review-tree) '("claims" 0 "id") "RPT")
                                         '("evidence" 0 "claim-id") "RPT"))
                 (core '("claims" 0 "id") :global-id-collision))
           (list (decode-tree (tree-with (golden-review-tree) '("header" "scope") ""))
                 (core '("header" "scope") :invalid-report-header))
           (list (decode-tree (tree-with (golden-review-tree) '("claims" 0 "statement") ""))
                 (core '("claims" 0 "statement") :invalid-claim-record))
           (list (decode-tree (tree-with (golden-review-tree) '("claims" 0 "evidence-ids")
                                         (vector "E9")))
                 (core '("claims" 0 "evidence-ids" 0) :unknown-evidence-reference))
           (list (decode-tree (tree-with (golden-review-tree) '("claims")
                                         (vector (golden-claim-tree)
                                                 (tree-with (golden-claim-tree) '("id") "C2"))))
                 (core '("claims" 1 "evidence-ids" 0) :evidence-claim-mismatch))
           (list (decode-tree (tree-with (golden-review-tree) '("evidence" 0 "artifact-refs")
                                         (vector "/abs")))
                 (core '("evidence" 0 "artifact-refs") :invalid-evidence-record))
           (list (decode-tree (tree-with (golden-review-tree) '("evidence" 0 "verification-run-id")
                                         "RUN9"))
                 (core '("evidence" 0 "verification-run-id") :incomplete-verification-run))
           (list (encode-package (header-record) (vector (claim-record)) (vector (evidence-record))
                                 (vector (run-record :exact-commit "x")))
                 (core '("runs" 0 "exact-commit") :malformed-verification-run-stamp))
           (list (decode-tree (tree-with (golden-review-tree) '("runs" 0 "input-version") ""))
                 (core '("runs" 0 "input-version") :invalid-verification-run-record))
           (list (decode-tree (tree-with (golden-review-tree) '("runs" 0 "exit-code") 1))
                 (core '("evidence" 0 "verification-run-id") :test-run-verdict-mismatch))
           (list (decode-tree (tree-with (tree-with (tree-with (golden-review-tree)
                                                               '("evidence" 0) (proof-evidence-tree))
                                                    '("claims" 0 "assumptions") (vector "ctx"))
                                         '("runs" 0 "exit-code") 1))
                 (core '("evidence" 0 "verification-run-id") :proof-run-verdict-mismatch))
           (list (decode-tree (tree-with (golden-review-tree) '("evidence" 0) (proof-evidence-tree)))
                 (core '("evidence" 0) :proof-context-mismatch))
           (list (decode-tree (tree-with (golden-review-tree) '("header" "review-mode") "panel"))
                 (core '("header" "review-mode") :invalid-panel-participant-count))
           (list (apply #'encode-package (duplicate-panel-records))
                 (core '("evidence" 0 "source-id") :duplicate-panel-assessment)))))
    (ok (= (length fixtures) 16) "A04 sixteen direct fixtures")
    (dolist (fixture fixtures)
      (ok (equal (first fixture) (second fixture)) "A04 direct cause fixture"))
    (ok (equal (mapcar (lambda (fixture) (first (fourth (first fixture)))) fixtures)
               +direct-codes+)
        "A04 executed direct causes equal the contract set in order"))
  (note-acceptance :a04 'core-direct-causes-are-exact-sixteen))

(deftest core-relational-causes-are-exact-eleven
  (let* ((model (golden-model))
         (fixtures
           (list
            (list (encode-model (model-with model :claims (vector 42)))
                  (core '("report-model" "claims" 0) :invalid-record-type))
            (list (encode-model (model-with model :claims (make-array 4097 :initial-element nil)))
                  (core '("report-model" "claims") :size-limit-exceeded))
            (list (encode-model (model-with model :claims (vector (claim-record :id "RPT"))))
                  (core '("report-model" "claims" 0 "id") :global-id-collision))
            (list (encode-model (model-with model :classifications #()))
                  (core '("report-model" "classifications") :claim-classification-count-mismatch))
            (list (encode-model (golden-model-with-classification :claim-id "CX"))
                  (core '("report-model" "classifications" 0 "claim-id")
                        :claim-classification-id-mismatch))
            (list (encode-model (model-with model :evidence-closure #()))
                  (core '("report-model" "evidence-closure" 0) :evidence-closure-mismatch))
            (list (decode-tree (tree-with (golden-review-tree) '("evidence")
                                          (vector (golden-evidence-tree)
                                                  (tree-with (golden-evidence-tree)
                                                             '("id") "E2"))))
                  (core '("evidence" 1) :orphan-evidence-record))
            (list (encode-model (model-with model :run-closure #()))
                  (core '("report-model" "evidence-closure" 0 "verification-run-id")
                        :unknown-run-reference))
            (list (encode-model (model-with model :run-closure
                                            (vector (run-record) (run-record :run-id "RUN2"))))
                  (core '("report-model" "run-closure" 1) :run-closure-mismatch))
            (list (decode-tree (tree-with (golden-review-tree) '("runs")
                                          (vector (golden-run-tree)
                                                  (tree-with (golden-run-tree) '("run-id") "RUN2"))))
                  (core '("runs" 1) :unreferenced-run-record))
            (list (encode-model (golden-model-with-classification :display-label :observed))
                  (core '("report-model" "classifications" 0 "display-label")
                        :classification-mismatch)))))
    (ok (= (length fixtures) 11) "A04 eleven relational fixtures")
    (dolist (fixture fixtures)
      (ok (equal (first fixture) (second fixture)) "A04 relational cause fixture"))
    (ok (equal (mapcar (lambda (fixture) (first (fourth (first fixture)))) fixtures)
               +relational-codes+)
        "A04 executed relational causes equal the contract set in order"))
  (note-acceptance :a04 'core-relational-causes-are-exact-eleven))

(defun rederivation (path code)
  (list :error :core-validation path (list :report-rederivation-failed code)))

(defun rederivation-model (&key (claims (vector (claim-record))) (evidence (vector (evidence-record)))
                                (runs (vector (run-record))))
  (with-classifications (golden-model) claims evidence runs))

(deftest rederivation-codes-are-exact-fifteen
  (let* ((proof-claim (claim-record :assumptions :not-applicable))
         (public
           (list
            (list (encode-model (rederivation-model :claims (vector (claim-record :scope ""))))
                  (rederivation '("report-model" "claims" 0 "scope") :invalid-claim-record))
            (list (encode-model (rederivation-model
                                 :claims (vector (claim-record)
                                                 (claim-record :id "C2"))))
                  (rederivation '("report-model" "claims" 1 "evidence-ids" 0)
                                :evidence-claim-mismatch))
            (list (encode-model (rederivation-model
                                 :evidence (vector (evidence-record :test-id ""))))
                  (rederivation '("report-model" "evidence-closure" 0 "test-id")
                                :invalid-evidence-record))
            (list (encode-model (rederivation-model
                                 :runs (vector (run-record :exact-commit reverse::+missing+))))
                  (rederivation '("report-model" "run-closure" 0 "exact-commit")
                                :incomplete-verification-run))
            (list (encode-model (rederivation-model :runs (vector (run-record :exact-commit "x"))))
                  (rederivation '("report-model" "run-closure" 0 "exact-commit")
                                :malformed-verification-run-stamp))
            (list (encode-model (rederivation-model :runs (vector (run-record :input-version ""))))
                  (rederivation '("report-model" "run-closure" 0 "input-version")
                                :invalid-verification-run-record))
            (list (encode-model (rederivation-model :runs (vector (run-record :exit-code 1))))
                  (rederivation '("report-model" "evidence-closure" 0 "verification-run-id")
                                :test-run-verdict-mismatch))
            (list (encode-model (rederivation-model
                                 :claims (vector (claim-record :assumptions (vector "ctx")))
                                 :evidence (vector (proof-evidence))
                                 :runs (vector (run-record :exit-code 1))))
                  (rederivation '("report-model" "evidence-closure" 0 "verification-run-id")
                                :proof-run-verdict-mismatch))
            (list (encode-model (rederivation-model :claims (vector proof-claim)
                                                    :evidence (vector (proof-evidence))))
                  (rederivation '("report-model" "evidence-closure" 0) :proof-context-mismatch))
            (list (encode-model (model-with (golden-model) :review-mode :panel))
                  (rederivation '("report-model" "review-mode")
                                :invalid-panel-participant-count))
            (list (encode-model (duplicate-panel-model))
                  (rederivation '("report-model" "evidence-closure" 3 "source-id")
                                :duplicate-panel-assessment))))
         ;; Public R1'in render adım 3–5'i bu dört kodu önce yakalar (S-0014-A4).
         (seam
           (list
            (list (report-failure-outcome :invalid-record-type #()
                                          (model-with (golden-model) :claims (vector 42)))
                  (rederivation '("report-model" "claims" 0) :invalid-record-type))
            (list (report-failure-outcome :size-limit-exceeded (vector :claims) (golden-model))
                  (rederivation '("report-model" "claims") :size-limit-exceeded))
            (list (report-failure-outcome :global-id-collision (vector "RPT")
                                          (model-with (golden-model)
                                                      :claims (vector (claim-record :id "RPT"))))
                  (rederivation '("report-model" "claims" 0 "id") :global-id-collision))
            (list (report-failure-outcome :unknown-evidence-reference (vector "E9")
                                          (model-with (golden-model)
                                                      :claims (vector (claim-record
                                                                       :evidence-ids
                                                                       (vector "E9")))))
                  (rederivation '("report-model" "claims" 0 "evidence-ids" 0)
                                :unknown-evidence-reference))))
         (all (append public seam)))
    (ok (= (length public) 11) "A04 eleven re-derivation codes through public R1")
    (ok (= (length seam) 4) "A04 four re-derivation codes through the R1 mapping seam")
    (dolist (fixture all)
      (ok (equal (first fixture) (second fixture)) "A04 re-derivation fixture"))
    (ok (null (set-exclusive-or (mapcar (lambda (fixture) (second (fourth (first fixture)))) all)
                                +rederivation-codes+))
        "A04 executed re-derivation codes equal the fifteen-code allowlist")
    ;; Public R1'de aynı dört kusur render adım 3–5 kodlarıyla durur.
    (ok (equal (list (encode-model (model-with (golden-model) :claims (vector 42)))
                     (encode-model (model-with (golden-model)
                                               :claims (make-array 4097 :initial-element nil)))
                     (encode-model (model-with (golden-model)
                                               :claims (vector (claim-record :id "RPT"))))
                     (encode-model (rederivation-model
                                    :claims (vector (claim-record :evidence-ids (vector "E9"))))))
               (list (core '("report-model" "claims" 0) :invalid-record-type)
                     (core '("report-model" "claims") :size-limit-exceeded)
                     (core '("report-model" "claims" 0 "id") :global-id-collision)
                     (core '("report-model" "evidence-closure" 0) :evidence-closure-mismatch)))
        "A04 public R1 reports these four defects in relational form"))
  (note-acceptance :a04 'rederivation-codes-are-exact-fifteen))

;;; ---------------------------------------------------------------------------
;;; A12 — round-trip, report encode ve golden'lar

(defun rich-claims ()
  (list (golden-claim-tree)
        (tree-with (tree-with (tree-with (golden-claim-tree) '("id") "C2")
                              '("assumptions") (vector "needs \"x\"" "path/a\\b"))
                   '("evidence-ids") (vector "E2" "E3"))
        (tree-with (tree-with (golden-claim-tree) '("id") "C3") '("evidence-ids") (vector "E4"))
        (tree-with (tree-with (golden-claim-tree) '("id") "C4") '("evidence-ids") (vector))
        (tree-with (tree-with (golden-claim-tree) '("id") "C5") '("evidence-ids") (vector "E5"))))

(defun rich-evidence ()
  (let ((special (format nil "tab~Cq\"b\\s/ c~Cx~Cy ~C ~C end"
                         #\Tab (code-char 1) (code-char 31) (code-char 233)
                         (code-char #x1F600))))
    (list (tree-with (golden-evidence-tree) '("detail") special)
          (tree-with (tree-with (tree-with (tree-with (proof-evidence-tree) '("id") "E2")
                                           '("claim-id") "C2")
                                '("verification-run-id") "RUN2")
                     '("detail") "")
          (let ((tree (tree-with (golden-evidence-tree) '("id") "E3")))
            (dolist (change (list (cons "claim-id" "C2") (cons "kind" "observation")
                                  (cons "verdict" "contradicted")
                                  (cons "artifact-refs" (vector "log/a.txt"))
                                  (cons "test-id" :null) (cons "verification-run-id" :null)))
              (setf tree (tree-with tree (list (car change)) (cdr change))))
            tree)
          (let ((tree (tree-with (golden-evidence-tree) '("id") "E4")))
            (dolist (change (list (cons "claim-id" "C3") (cons "kind" "model-assessment")
                                  (cons "source-kind" "model") (cons "verdict" "inconclusive")
                                  (cons "artifact-refs" :null) (cons "test-id" :null)
                                  (cons "verification-run-id" :null)
                                  (cons "assessment-stance" "uncertain")))
              (setf tree (tree-with tree (list (car change)) (cdr change))))
            tree)
          (let ((tree (tree-with (golden-evidence-tree) '("id") "E5")))
            (dolist (change (list (cons "claim-id" "C5") (cons "execution" "not-run")
                                  (cons "verdict" "unresolved") (cons "verification-run-id" :null)))
              (setf tree (tree-with tree (list (car change)) (cdr change))))
            tree))))

(defun rich-runs ()
  (list (tree-with (golden-run-tree) '("seed") 42)
        (tree-with (tree-with (tree-with (golden-run-tree) '("run-id") "RUN2")
                              '("seed") -9223372036854775808)
                   '("profile") "measurement")))

(defun rich-package-tree ()
  (list (cons "format" "reverse-review-package/1")
        (cons "header" (tree-with (golden-header-tree) '("assumptions") (vector "h1" "h/2")))
        (cons "claims" (coerce (rich-claims) 'vector))
        (cons "evidence" (coerce (rich-evidence) 'vector))
        (cons "runs" (coerce (rich-runs) 'vector))))

(defun classification-tree (claim kind execution verdict context label used)
  (list (cons "claim-id" claim) (cons "kind-state" kind) (cons "execution-state" execution)
        (cons "verdict-state" verdict) (cons "context-state" context)
        (cons "display-label" label) (cons "used-evidence-ids" used)
        (cons "diagnostics" (vector))))

(defun rich-report-tree ()
  (list (cons "format" "reverse-report-model/1")
        (cons "report-model"
              (append (tree-with (golden-header-tree) '("assumptions") (vector "h1" "h/2"))
                      (list (cons "claims" (coerce (rich-claims) 'vector))
                            (cons "classifications"
                                  (vector
                                   (classification-tree "C1" "test" "ran" "supported"
                                                        "complete-not-applicable" "tested"
                                                        (vector "E1"))
                                   (classification-tree "C2" "observation" "ran" "contradicted"
                                                        "complete-with-assumptions" "contradicted"
                                                        (vector "E2" "E3"))
                                   (classification-tree "C3" "model-assessment" "ran"
                                                        "inconclusive" "complete-not-applicable"
                                                        "hypothesis" (vector "E4"))
                                   (classification-tree "C4" "claim-only" "not-run" "unresolved"
                                                        "complete-not-applicable" "hypothesis"
                                                        (vector))
                                   (classification-tree "C5" "test" "not-run" "unresolved"
                                                        "complete-not-applicable" "not-run"
                                                        (vector "E5"))))
                            (cons "evidence-closure" (coerce (rich-evidence) 'vector))
                            (cons "run-closure" (coerce (rich-runs) 'vector)))))))

(deftest round-trip-report-encode-and-goldens
  (let ((review-golden (contract-golden-octets "<!-- GOLDEN-REVIEW-BEGIN -->"))
        (report-golden (contract-golden-octets "<!-- GOLDEN-REPORT-BEGIN -->")))
    (ok (= (length review-golden) 978) "A12 review golden octet count 978")
    (ok (= (length report-golden) 1218) "A12 report golden octet count 1218")
    ;; Golden round-trip
    (let ((decoded (outcome (reverse-json:decode-review-package review-golden))))
      (ok (eq (first decoded) :ok) "A12 review golden decodes")
      (ok (equalp (second (apply #'encode-package (rest decoded))) review-golden)
          "A12 decode then encode reproduces the review golden")
      (ok (equalp (second (encode-model (apply #'reverse:build-report-model (rest decoded))))
                  report-golden)
          "A12 report encode of the decoded golden reproduces the report golden"))
    ;; Zengin paket: bütün evidence türleri, escape'ler, 4-octet scalar, seed kenarı
    (let* ((tree (rich-package-tree))
           (expected (tree-octets tree))
           (decoded (outcome (reverse-json:decode-review-package expected))))
      (ok (eq (first decoded) :ok) "A12 rich package decodes")
      (ok (equalp (second (apply #'encode-package (rest decoded))) expected)
          "A12 rich package round-trips to oracle bytes")
      (ok (equalp (second (encode-model (apply #'reverse:build-report-model (rest decoded))))
                  (tree-octets (rich-report-tree)))
          "A12 rich report-model encodes to oracle bytes"))
    ;; Kanonik olmayan girdi (whitespace, key sırası, gereksiz escape) kanonik çıktıya döner
    (let* ((text (map 'string #'code-char review-golden))
           (noisy (concatenate 'string " "
                               (replace-once
                                (replace-once
                                 (replace-once text "{\"format\":\"reverse-review-package/1\","
                                               (format nil "{~C\"for\\u006Dat\" : \"reverse-review-package\\/1\" ,"
                                                       #\Newline))
                                 "\"title\":\"Demo\"" "\"title\":\"\\u0044emo\"")
                                "\"id\":\"RPT\",\"source-kind\":\"human\""
                                "\"source-kind\":\"human\",\"id\":\"RPT\"")
                               (string #\Tab)))
           (decoded (decode-text noisy)))
      (ok (eq (first decoded) :ok) "A12 non-canonical input decodes")
      (ok (equalp (second (apply #'encode-package (rest decoded))) review-golden)
          "A12 non-canonical input re-encodes to canonical golden bytes"))
    ;; Aynı semantic paket her çağrıda byte-eş
    (ok (equalp (second (apply #'encode-package (golden-package)))
                (second (apply #'encode-package (golden-package))))
        "A12 repeated encode is byte-identical"))
  (note-acceptance :a12 'round-trip-report-encode-and-goldens))

;;; ---------------------------------------------------------------------------
;;; A13 — encode domain, core cause fixture'ları, input mutation yok

(defun package-with-run (&rest run-overrides)
  (list (header-record) (vector (claim-record))
        (vector (evidence-record :verdict :inconclusive))
        (vector (apply #'run-record run-overrides))))

(deftest encode-domain-fail-closed
  (let ((directory (scratch-dir "a13-domain")))
    ;; O-hücresi artifact-refs private missing → JSON null
    (ok (equalp (second (encode-package (header-record) (vector (claim-record))
                                        (vector (evidence-record :artifact-refs reverse::+missing+))
                                        (vector (run-record))))
                (tree-octets (tree-with (golden-review-tree) '("evidence" 0 "artifact-refs") :null)))
        "A13 private missing artifact-refs encodes as null")
    ;; S-0046: map-binutils-evidence'ın tutarsız sonuç kodu iki yönde taşınır
    (let* ((records (list (header-record) (vector (claim-record))
                          (vector (evidence-record :verdict :contradicted))
                          (vector (run-record :exit-code 1
                                              :failure-code :binutils-inconsistent))))
           (tree (reduce (lambda (tree edit) (tree-with tree (first edit) (second edit)))
                         '((("evidence" 0 "verdict") "contradicted")
                           (("runs" 0 "exit-code") 1)
                           (("runs" 0 "failure-code") "binutils-inconsistent"))
                         :initial-value (golden-review-tree)))
           (encoded (apply #'encode-package records))
           (decoded (decode-tree tree)))
      (ok (equalp (second encoded) (tree-octets tree))
          "S-0046 binutils-inconsistent encodes to oracle bytes")
      (ok (and (eq (first decoded) :ok)
               (equalp (second (apply #'encode-package (rest decoded))) (tree-octets tree)))
          "S-0046 binutils-inconsistent decodes and round-trips")
      (ok (eq (first (encode-model (apply #'reverse:build-report-model records))) :ok)
          "S-0046 binutils-inconsistent encodes in a report-model"))
    (let ((rows
            (list
             (list (package-with-run :seed 9223372036854775808)
                   (err :invalid-value '("runs" 0 "seed")))
             (list (package-with-run :seed -9223372036854775809)
                   (err :invalid-value '("runs" 0 "seed")))
             (list (package-with-run :exit-code -1) (err :invalid-value '("runs" 0 "exit-code")))
             (list (package-with-run :exit-code 2147483648)
                   (err :invalid-value '("runs" 0 "exit-code")))
             (list (package-with-run :failure-code :other)
                   (err :invalid-value '("runs" 0 "failure-code")))
             (list (package-with-run :metrics (vector (vector :m 1)))
                   (err :unsupported-metrics '("runs" 0 "metrics")))
             (list (list (header-record :title (nul-string "t")) (vector (claim-record))
                         (vector (evidence-record)) (vector (run-record)))
                   (err :invalid-value '("header" "title")))
             (list (list (header-record :assumptions (vector "ok" (nul-string "a")))
                         (vector (claim-record)) (vector (evidence-record)) (vector (run-record)))
                   (err :invalid-value '("header" "assumptions")))
             (list (list (header-record) (vector (claim-record :statement (nul-string "s")))
                         (vector (evidence-record)) (vector (run-record)))
                   (err :invalid-value '("claims" 0 "statement")))
             (list (list (header-record) (vector (claim-record))
                         (vector (evidence-record :detail (nul-string "d")))
                         (vector (run-record)))
                   (err :invalid-value '("evidence" 0 "detail")))
             (list (list (header-record) (vector (claim-record))
                         (vector (evidence-record :test-id (nul-string "T")))
                         (vector (run-record)))
                   (err :invalid-value '("evidence" 0 "test-id")))
             (list (package-with-run :configuration-id (nul-string "c"))
                   (err :invalid-value '("runs" 0 "configuration-id"))))))
      (dolist (row rows)
        (ok (equal (apply #'encode-package (first row)) (second row))
            "A13 encode-domain row fails closed with exact code and path"))
      ;; Domain dışı payload hiçbir file üretmez.
      (let ((index 0))
        (dolist (row rows)
          (let ((target (scratch-file directory (format nil "row-~D.json" (incf index)))))
            (ok (equal (outcome (apply #'reverse-json:write-review-package-file target (first row)))
                       (second row))
                "A13 out-of-domain write fails with the same code")
            (ok (not (scratch-exists-p target)) "A13 out-of-domain write creates no file")))))
    ;; Report yönü (R2)
    (let ((model (golden-model)))
      (ok (equal (encode-model (model-with model :title (nul-string "t")))
                 (err :invalid-value '("report-model" "title")))
          "A13 report NUL title is R2 invalid-value")
      (ok (equal (encode-model (apply #'reverse:build-report-model
                                      (package-with-run :seed 9223372036854775808)))
                 (err :invalid-value '("report-model" "run-closure" 0 "seed")))
          "A13 report seed out of signed-64 is R2 invalid-value")
      (ok (equal (encode-model (apply #'reverse:build-report-model
                                      (package-with-run :metrics (vector (vector :m 1)))))
                 (err :unsupported-metrics '("report-model" "run-closure" 0 "metrics")))
          "A13 report non-null metrics is R2 unsupported-metrics")
      ;; R1'i geçen domain dışı diagnostic payload erişilemez: R1 canonical boş
      ;; diagnostics ister; domain dışı payload R1'de fail-closed durur (S-0014-A4).
      (let ((target (scratch-file directory "payload.json"))
            (payload-model (golden-model-with-classification
                            :diagnostics (vector (reverse::%make-diagnostic :id :x 1.5)))))
        (ok (equal (encode-model payload-model)
                   (core '("report-model" "classifications" 0 "diagnostics")
                         :classification-mismatch))
            "A13 out-of-domain diagnostic payload fails closed in R1")
        (ok (equal (outcome (reverse-json:write-report-model-file target payload-model))
                   (core '("report-model" "classifications" 0 "diagnostics")
                         :classification-mismatch))
            "A13 out-of-domain payload write fails")
        (ok (not (scratch-exists-p target)) "A13 out-of-domain payload creates no file"))))
  (note-acceptance :a13 'encode-domain-fail-closed))

(deftest encode-core-cause-fixtures
  (let ((claims (vector (claim-record)))
        (evidence (vector (evidence-record)))
        (runs (vector (run-record))))
    ;; review-mode'un actual core cause'u (B10 S2: panel desteklenir, bogus değil)
    (ok (equal (encode-package (header-record :review-mode :panel) claims evidence runs)
               (core '("header" "review-mode") :invalid-panel-participant-count))
        "A13 header panel review-mode enters the PANEL composition gate")
    (ok (equal (encode-package (header-record :review-mode :bogus :scope "") claims evidence runs)
               (core '("header" "review-mode") :invalid-report-header))
        "A13 header review-mode with another diagnostic is invalid-report-header")
    (ok (equal (encode-package (header-record) (vector (claim-record :review-mode :bogus))
                               evidence runs)
               (core '("claims" 0 "review-mode") :invalid-claim-record))
        "A13 claim unknown review-mode is invalid-claim-record")
    (ok (equal (encode-package (header-record) claims
                               (vector (evidence-record :review-mode :bogus)) runs)
               (core '("evidence" 0 "review-mode") :invalid-evidence-record))
        "A13 evidence review-mode is invalid-evidence-record")
    (ok (equal (encode-model (model-with (golden-model) :review-mode :bogus))
               (core '("report-model" "review-mode") :invalid-report-header))
        "A13 report inline header review-mode normalizes to invalid-report-header")
    (ok (equal (encode-model (model-with (golden-model) :review-mode :panel))
               (rederivation '("report-model" "review-mode") :invalid-panel-participant-count))
        "A13 report panel header enters the re-derivation composition cause")
    (ok (equal (encode-model (rederivation-model :claims (vector (claim-record :review-mode :bogus))))
               (rederivation '("report-model" "claims" 0 "review-mode") :invalid-claim-record))
        "A13 report claim review-mode enters the re-derivation cause")
    ;; Core-rejected string ile core-valid NUL ayrımı
    (ok (equal (encode-package (header-record :title "") claims evidence runs)
               (core '("header" "title") :invalid-report-header))
        "A13 empty title is a core defect")
    (ok (equal (encode-package (header-record :title (string (code-char #xD800))) claims
                               evidence runs)
               (core '("header" "title") :invalid-report-header))
        "A13 unencodable surrogate title is a core defect")
    (ok (equal (encode-package (header-record :title (repeat-string 65537 #\x)) claims
                               evidence runs)
               (core '("header" "title") :invalid-report-header))
        "A13 field byte overflow is a core defect")
    (ok (equal (encode-package (header-record :title (nul-string "t")) claims evidence runs)
               (err :invalid-value '("header" "title")))
        "A13 core-valid NUL title is an E2 defect")
    ;; E1/R1 E2/R2'den önce kazanır
    (ok (equal (encode-package (header-record :title (nul-string "t"))
                               (vector (claim-record :scope "")) evidence runs)
               (core '("claims" 0 "scope") :invalid-claim-record))
        "A13 E1 defect wins over an earlier-path E2 defect")
    (ok (equal (encode-model (model-with (golden-model-with-classification :display-label :observed)
                                         :title (nul-string "t")))
               (core '("report-model" "classifications" 0 "display-label") :classification-mismatch))
        "A13 R1 defect wins over an R2 defect"))
  (note-acceptance :a13 'encode-core-cause-fixtures))

(deftest no-caller-input-mutation
  (let* ((golden (tree-octets (golden-review-tree)))
         (input (copy-seq golden))
         (bad (copy-seq (utf8 "[1 2]")))
         (bad-copy (copy-seq bad)))
    (ok (eq (first (outcome (reverse-json:decode-review-package input))) :ok)
        "A13 decode succeeds on the golden octets")
    (ok (equalp input golden) "A13 decode success leaves the input octets unchanged")
    (outcome (reverse-json:decode-review-package bad))
    (ok (equalp bad bad-copy) "A13 decode failure leaves the input octets unchanged"))
  (let* ((package (golden-package))
         (header (first package))
         (claims (second package))
         (claim (aref claims 0))
         (title (reverse::report-header-title header))
         (title-copy (copy-seq title))
         (ids (reverse::claim-record-evidence-ids claim))
         (model (golden-model))
         (model-claims (reverse::report-model-claims model))
         (model-claim (aref model-claims 0)))
    (apply #'reverse-json:encode-review-package package)
    (reverse-json:encode-report-model model)
    (ok (and (eq (aref claims 0) claim) (eq (reverse::report-header-title header) title)
             (string= title title-copy) (equalp ids #("E1")) (string= (aref ids 0) "E1"))
        "A13 encode leaves caller records and vectors unchanged")
    (ok (and (eq (aref model-claims 0) model-claim) (= (length model-claims) 1))
        "A13 report encode leaves the model unchanged"))
  ;; Condition reader'ları fresh değer döndürür.
  (handler-case (reverse-json:decode-review-package (utf8 "[1 2]"))
    (reverse-json:json-adapter-error (condition)
      (let ((path (reverse-json:json-adapter-error-path condition)))
        (setf (aref path 0) "mutated")
        (ok (equal (coerce (reverse-json:json-adapter-error-path condition) 'list) '("byte" 3))
            "A13 condition path reader returns a fresh vector")
        (ok (typep (reverse-json:json-adapter-error-cause condition) 'simple-vector)
            "A13 condition cause reader returns a simple-vector"))))
  ;; Decode sonuçları fresh simple değerlerdir.
  (let ((result (outcome (reverse-json:decode-review-package (tree-octets (golden-review-tree))))))
    (ok (and (typep (third result) 'simple-vector) (typep (fourth result) 'simple-vector)
             (typep (fifth result) 'simple-vector)
             (typep (reverse::report-header-id (second result)) 'simple-string))
        "A13 decode returns fresh simple vectors and strings"))
  (note-acceptance :a13 'no-caller-input-mutation))

;;; ---------------------------------------------------------------------------
;;; A14 — D12 ile E1/R1 run cause farkı

(deftest run-cause-d12-versus-e1
  (ok (equal (decode-tree (tree-with (golden-review-tree) '("runs" 0 "exact-commit") "x"))
             (core '("runs" 0 "exact-commit") :invalid-verification-run-record))
      "A14 decode D12 malformed stamp is invalid-verification-run-record")
  (ok (equal (decode-tree (tree-with (tree-with (golden-review-tree) '("runs" 0 "exact-commit") "x")
                                     '("runs" 0 "input-version") ""))
             (core '("runs" 0 "exact-commit") :invalid-verification-run-record))
      "A14 decode D12 combined diagnostics keep the first field path")
  (ok (equal (apply #'encode-package (package-with-run :exact-commit "x"))
             (core '("runs" 0 "exact-commit") :malformed-verification-run-stamp))
      "A14 E1 malformed stamp")
  (ok (equal (apply #'encode-package (package-with-run :exact-commit "x" :input-version ""))
             (core '("runs" 0 "exact-commit") :malformed-verification-run-stamp))
      "A14 E1 combined malformed and invalid diagnostics")
  (ok (equal (apply #'encode-package (package-with-run :input-version ""))
             (core '("runs" 0 "input-version") :invalid-verification-run-record))
      "A14 E1 non-stamp diagnostic")
  (ok (equal (apply #'encode-package (package-with-run :input-version ""
                                                       :fasl-cache-directory reverse::+missing+))
             (core '("runs" 0 "fasl-cache-directory") :incomplete-verification-run))
      "A14 E1 missing stamp wins by membership; path is the canonical first field")
  (ok (equal (apply #'encode-package (package-with-run :exact-commit "x"
                                                       :platform reverse::+missing+))
             (core '("runs" 0 "exact-commit") :incomplete-verification-run))
      "A14 E1 cause from whole vector, path from canonical first diagnostic")
  (ok (equal (encode-package (header-record) (vector (claim-record))
                             (vector (evidence-record :verification-run-id "RUN9"))
                             (vector (run-record)))
             (core '("evidence" 0 "verification-run-id") :incomplete-verification-run))
      "A14 E1 empty incomplete run uses the evidence path")
  (ok (equal (encode-model (rederivation-model
                            :runs (vector (run-record :exact-commit "x" :input-version ""))))
             (rederivation '("report-model" "run-closure" 0 "exact-commit")
                           :malformed-verification-run-stamp))
      "A14 R1 uses the same whole-vector selection with the report dictionary")
  (note-acceptance :a14 'run-cause-d12-versus-e1))

;;; ---------------------------------------------------------------------------
;;; A15 — package ve report path sözlükleri

(deftest path-dictionaries-use-real-keys
  (let ((pairs
          (list
           (list (decode-tree (tree-with (golden-review-tree) '("header" "scope") ""))
                 (encode-model (model-with (golden-model) :scope ""))
                 '("header" "scope") '("report-model" "scope"))
           (list (decode-tree (tree-with (golden-review-tree) '("claims" 0 "scope") ""))
                 (encode-model (rederivation-model :claims (vector (claim-record :scope ""))))
                 '("claims" 0 "scope") '("report-model" "claims" 0 "scope"))
           (list (decode-tree (tree-with (golden-review-tree) '("evidence" 0 "test-id") ""))
                 (encode-model (rederivation-model :evidence (vector (evidence-record :test-id ""))))
                 '("evidence" 0 "test-id") '("report-model" "evidence-closure" 0 "test-id"))
           (list (decode-tree (tree-with (golden-review-tree) '("runs" 0 "input-version") ""))
                 (encode-model (rederivation-model :runs (vector (run-record :input-version ""))))
                 '("runs" 0 "input-version") '("report-model" "run-closure" 0 "input-version"))
           (list (decode-tree (tree-with (tree-with (golden-review-tree) '("runs" 0 "run-id") "E1")
                                         '("evidence" 0 "verification-run-id") "E1"))
                 (encode-model (model-with (golden-model)
                                           :evidence-closure
                                           (vector (evidence-record :verification-run-id "E1"))
                                           :run-closure (vector (run-record :run-id "E1"))))
                 '("runs" 0 "run-id") '("report-model" "run-closure" 0 "run-id")))))
    (dolist (pair pairs)
      (destructuring-bind (package report package-path report-path) pair
        (ok (and (eq (second package) :core-validation) (equal (third package) package-path))
            "A15 package dictionary path")
        (ok (and (eq (second report) :core-validation) (equal (third report) report-path))
            "A15 report dictionary path for the same logical defect")
        (ok (notany (lambda (key) (member key (third report) :test #'equal))
                    '("header" "evidence" "runs"))
            "A15 report path has no package-only key"))))
  (ok (notany (lambda (observation)
                (and (eq (second observation) :report)
                     (intersection (fourth observation) '("header" "evidence" "runs")
                                   :test #'equal)))
              *observations*)
      "A15 no observed report path uses header, evidence or runs keys")
  (note-acceptance :a15 'path-dictionaries-use-real-keys))

;;; ---------------------------------------------------------------------------
;;; A16 — :record pseudo-field'ı

(defun oversized-assumptions ()
  (coerce (loop repeat 17 collect (repeat-string 65536 #\a)) 'simple-vector))

(deftest record-pseudo-field-paths
  ;; Cross-field
  (let ((observation-not-run
          (let ((tree (golden-evidence-tree)))
            (dolist (change (list (cons "kind" "observation") (cons "execution" "not-run")
                                  (cons "verdict" "unresolved") (cons "artifact-refs" (vector "a"))
                                  (cons "test-id" :null) (cons "verification-run-id" :null)))
              (setf tree (tree-with tree (list (car change)) (cdr change))))
            tree)))
    (ok (equal (decode-tree (tree-with (golden-review-tree) '("evidence" 0) observation-not-run))
               (core '("evidence" 0) :invalid-evidence-record))
        "A16 package cross-field record ends at the record object"))
  (ok (equal (encode-model (rederivation-model
                            :evidence (vector (evidence-record :kind :observation :execution :not-run
                                                               :verdict :unresolved
                                                               :artifact-refs (vector "a")
                                                               :test-id :not-applicable
                                                               :verification-run-id :not-applicable))
                            :runs #()))
             (rederivation '("report-model" "evidence-closure" 0) :invalid-evidence-record))
      "A16 report cross-field record ends at the record object")
  ;; Record aggregate size
  (ok (equal (decode-tree (tree-with (golden-review-tree) '("claims" 0 "assumptions")
                                     (oversized-assumptions)))
             (core '("claims" 0) :invalid-claim-record))
      "A16 package claim record size ends at the record object")
  (ok (equal (encode-model (rederivation-model
                            :claims (vector (claim-record :assumptions (oversized-assumptions)))))
             (rederivation '("report-model" "claims" 0) :invalid-claim-record))
      "A16 report claim record size ends at the record object")
  (ok (equal (decode-tree (tree-with (golden-review-tree) '("header" "assumptions")
                                     (oversized-assumptions)))
             (core '("header") :invalid-report-header))
      "A16 package header record size ends at the header object")
  (ok (equal (encode-model (model-with (golden-model) :assumptions (oversized-assumptions)))
             (core '("report-model") :invalid-report-header))
      "A16 report header record size ends at the report-model object")
  ;; Collection size collection path'inde kalır
  (ok (equal (encode-package (header-record) #() (make-array 4097 :initial-element nil) #())
             (core '("evidence") :size-limit-exceeded))
      "A16 package collection size stays at the collection path")
  (ok (equal (encode-model (model-with (golden-model)
                                       :run-closure (make-array 4097 :initial-element nil)))
             (core '("report-model" "run-closure") :size-limit-exceeded))
      "A16 report collection size stays at the collection path")
  ;; Kapı: hiçbir core path'inde pseudo-field kaynaklı "record" elemanı yok
  (let ((core-paths (loop for observation in *observations*
                          when (eq (first observation) :core-validation)
                            collect (fourth observation))))
    (ok (plusp (length core-paths)) "A16 core fixture paths were observed")
    (ok (notany (lambda (path) (member "record" path :test #'equal)) core-paths)
        "A16 no core fixture path contains a record element"))
  (note-acceptance :a16 'record-pseudo-field-paths))

;;; ---------------------------------------------------------------------------
;;; A17 — re-derivation cause'u yalnız iki elemanlıdır

(deftest rederivation-cause-is-two-element
  (let ((result (encode-model (rederivation-model :claims (vector (claim-record :scope ""))))))
    (ok (equal (fourth result) '(:report-rederivation-failed :invalid-claim-record))
        "A17 executed re-derivation cause has two elements"))
  (let ((rederivations (remove-if-not (lambda (observation)
                                        (member :report-rederivation-failed (fifth observation)))
                                      *observations*)))
    (ok (>= (length rederivations) 14) "A17 re-derivation causes were observed")
    (ok (every (lambda (observation)
                 (and (eq (third observation) :rederivation)
                      (= (length (fifth observation)) 2)
                      (eq (first (fifth observation)) :report-rederivation-failed)
                      (member (second (fifth observation)) +rederivation-codes+)))
               rederivations)
        "A17 every observed re-derivation cause is the two-element form")
    (ok (notany (lambda (observation) (equal (fifth observation) '(:report-rederivation-failed)))
                *observations*)
        "A17 the one-element form never occurs"))
  (note-acceptance :a17 'rederivation-cause-is-two-element))

;;; ---------------------------------------------------------------------------
;;; A21 — golden'lar literal contract byte'larıdır

(deftest goldens-are-literal-contract-bytes
  (let ((review-golden (contract-golden-octets "<!-- GOLDEN-REVIEW-BEGIN -->"))
        (report-golden (contract-golden-octets "<!-- GOLDEN-REPORT-BEGIN -->")))
    (ok (and (= (length review-golden) 978) (= (length report-golden) 1218))
        "A21 literal golden octet counts")
    (ok (and (= (aref review-golden 0) 123) (= (aref review-golden 977) 125)
             (= (aref report-golden 0) 123) (= (aref report-golden 1217) 125))
        "A21 goldens are single JSON objects without trailing LF")
    (ok (equalp (canonical-octets (golden-review-tree)) review-golden)
        "A21 independent oracle reproduces the review golden")
    (ok (equalp (canonical-octets (golden-report-tree)) report-golden)
        "A21 independent oracle reproduces the report golden")
    (ok (equalp (second (apply #'encode-package (golden-package))) review-golden)
        "A21 production review encoder equals the literal golden")
    (ok (equalp (second (encode-model (golden-model))) report-golden)
        "A21 production report encoder equals the literal golden"))
  (note-acceptance :a21 'goldens-are-literal-contract-bytes))

;;; ---------------------------------------------------------------------------
;;; B09 S2 (S-0026) — DATA-ADAPTER §14.1 SINGLE kabul deltası

(defun mode-keyword (string)
  "Test-tarafı literal eşleme; input'tan sembol üretilmez."
  (cond ((string= string "manual") :manual)
        ((string= string "single") :single)
        ((string= string "panel") :panel)
        (t (error "Beklenmeyen mod: ~A" string))))

(defun mode-tree (header claim evidence)
  (tree-with (tree-with (tree-with (golden-review-tree) '("header" "review-mode") header)
                        '("claims" 0 "review-mode") claim)
             '("evidence" 0 "review-mode") evidence))

(defun mode-report-tree (header claim evidence)
  (tree-with (tree-with (tree-with (golden-report-tree) '("report-model" "review-mode") header)
                        '("report-model" "claims" 0 "review-mode") claim)
             '("report-model" "evidence-closure" 0 "review-mode") evidence))

(defun mode-records (header claim evidence &rest claim-overrides)
  (list (header-record :review-mode header)
        (vector (apply #'claim-record :review-mode claim claim-overrides))
        (vector (evidence-record :review-mode evidence))
        (vector (run-record))))

(defun decoded-modes (outcome)
  (if (eq (first outcome) :ok)
      (destructuring-bind (header claims evidence runs) (rest outcome)
        (declare (ignore runs))
        (append (list (reverse::report-header-review-mode header))
                (map 'list #'reverse::claim-record-review-mode claims)
                (map 'list #'reverse::evidence-record-review-mode evidence)))
      outcome))

(defun decoded-report-octets (outcome)
  (when (eq (first outcome) :ok)
    (second (encode-model (apply #'reverse:build-report-model (rest outcome))))))

(defun decoded-package-octets (outcome)
  (when (eq (first outcome) :ok)
    (second (apply #'encode-package (rest outcome)))))

(defun swap-mode-octets (octets from to)
  "OCTETS'teki her `\"review-mode\":\"FROM\"` dizisini aynı uzunluktaki TO ile
değiştiren kopya; ikinci değer değişim sayısıdır."
  (let ((old (utf8 (format nil "\"review-mode\":\"~A\"" from)))
        (new (utf8 (format nil "\"review-mode\":\"~A\"" to)))
        (copy (copy-seq octets))
        (count 0))
    (assert (= (length old) (length new)))
    (loop for start = 0 then (+ position (length old))
          for position = (search old copy :start2 start)
          while position
          do (replace copy new :start1 position)
             (incf count))
    (values copy count)))

(deftest single-and-panel-package-and-report-directions
  (let* ((input (tree-octets (mode-tree "single" "single" "single")))
         (decoded (outcome (reverse-json:decode-review-package input))))
    (ok (equal (decoded-modes decoded) '(:single :single :single))
        "B1 single package decodes with single header, claim and evidence")
    (ok (equalp (decoded-package-octets decoded) input)
        "B1 decode then encode reproduces the single package bytes")
    (ok (equalp (decoded-report-octets decoded)
                (tree-octets (mode-report-tree "single" "single" "single")))
        "B1 single report-model encodes")
    (ok (equalp (second (apply #'encode-package (mode-records :single :single :single))) input)
        "B1 core single records encode to the single package bytes"))
  ;; B10 S2 (S-0028): panel aynı yönlerde pozitiftir; header panel ancak
  ;; model-assessment participant'ıyla composition kapısını geçer.
  (let* ((input (tree-octets (panel-tree "panel" "panel" "panel" :assessment-mode "panel")))
         (decoded (outcome (reverse-json:decode-review-package input))))
    (ok (equal (decoded-modes decoded) '(:panel :panel :panel :panel))
        "B1 panel package decodes with panel header, claim and evidence")
    (ok (equalp (decoded-package-octets decoded) input)
        "B1 decode then encode reproduces the panel package bytes")
    (ok (equalp (decoded-report-octets decoded)
                (tree-octets (panel-report-tree "panel" "panel" "panel"
                                                :assessment-mode "panel")))
        "B1 panel report-model encodes"))
  (dolist (path '(("claims" 0 "review-mode") ("evidence" 0 "review-mode")))
    (ok (eq (first (decode-tree (tree-with (golden-review-tree) path "panel"))) :ok)
        "B1 panel child under a manual header decodes"))
  (ok (equal (decode-tree (tree-with (golden-review-tree) '("header" "review-mode") "panel"))
             (core '("header" "review-mode") :invalid-panel-participant-count))
      "B1 panel header without a model participant is the D13 composition cause")
  (ok (equal (apply #'encode-package (mode-records :panel :manual :manual))
             (core '("header" "review-mode") :invalid-panel-participant-count))
      "B1 panel header encode without a model participant is the E1 composition cause")
  (note-acceptance :b1 'single-and-panel-package-and-report-directions))

(deftest mixed-mode-round-trip
  (let ((count 0) (problems '()))
    (dolist (h '("manual" "single"))
      (dolist (c '("manual" "single"))
        (dolist (e '("manual" "single"))
          (incf count)
          (let* ((input (tree-octets (mode-tree h c e)))
                 (decoded (outcome (reverse-json:decode-review-package input)))
                 (modes (mapcar #'mode-keyword (list h c e))))
            (cond ((not (equal (decoded-modes decoded) modes))
                   (push (list h c e :decode) problems))
                  ((not (equalp (decoded-package-octets decoded) input))
                   (push (list h c e :package) problems))
                  ((not (equalp (decoded-report-octets decoded)
                                (tree-octets (mode-report-tree h c e))))
                   (push (list h c e :report) problems))
                  ((not (equalp (second (apply #'encode-package (apply #'mode-records modes)))
                                input))
                   (push (list h c e :core) problems)))))))
    (ok (= count 8) "B2 eight header/claim/evidence mode combinations")
    (ok (null problems) "B2 mixed modes round-trip without inheritance or coercion"))
  (note-acceptance :b2 'mixed-mode-round-trip))

(deftest single-source-id-exact-and-fresh
  (let* ((ids (list "Owner Ä" "  Model-X/Ç 2 " "Rünner-B"))
         (tree (tree-with (tree-with (tree-with (mode-tree "single" "single" "single")
                                                '("header" "source-id") (first ids))
                                     '("claims" 0 "source-id") (second ids))
                          '("evidence" 0 "source-id") (third ids)))
         (report-tree
           (tree-with (tree-with (tree-with (mode-report-tree "single" "single" "single")
                                            '("report-model" "source-id") (first ids))
                                 '("report-model" "claims" 0 "source-id") (second ids))
                      '("report-model" "evidence-closure" 0 "source-id") (third ids)))
         (input (tree-octets tree))
         (snapshot (copy-seq input))
         (first-outcome (outcome (reverse-json:decode-review-package input)))
         (second-outcome (outcome (reverse-json:decode-review-package input))))
    (flet ((source-ids (outcome)
             (if (eq (first outcome) :ok)
                 (destructuring-bind (header claims evidence runs) (rest outcome)
                   (declare (ignore runs))
                   (list (reverse::report-header-source-id header)
                         (reverse::claim-record-source-id (aref claims 0))
                         (reverse::evidence-record-source-id (aref evidence 0))))
                 (list outcome))))
      (let ((first-ids (source-ids first-outcome))
            (second-ids (source-ids second-outcome)))
        (ok (equal first-ids ids) "B3 decoded source-id strings are byte-exact")
        (ok (and (eq (first second-outcome) :ok) (notany #'eq first-ids second-ids))
            "B3 each decode returns fresh source-id strings")))
    (ok (equalp input snapshot) "B3 decode leaves input octets unchanged")
    (ok (equalp (decoded-package-octets first-outcome) input)
        "B3 source-id bytes round-trip exactly")
    (ok (equalp (decoded-report-octets first-outcome) (tree-octets report-tree))
        "B3 report encode keeps source-id bytes")
    (let* ((claim (claim-record :review-mode :single :source-id (copy-seq (second ids))))
           (before (copy-seq (reverse::claim-record-source-id claim))))
      (ok (equalp (second (encode-package
                           (header-record :review-mode :single :source-id (copy-seq (first ids)))
                           (vector claim)
                           (vector (evidence-record :review-mode :single
                                                    :source-id (copy-seq (third ids))))
                           (vector (run-record))))
                  input)
          "B3 core source-ids encode byte-exact")
      (ok (string= (reverse::claim-record-source-id claim) before)
          "B3 encode leaves the caller source-id unchanged")))
  (note-acceptance :b3 'single-source-id-exact-and-fresh))

(defun invariance-trees ()
  "B4 corpus: geçerli ve geçersiz, en az bir `manual` kayıt taşıyan girdiler."
  (let ((golden (golden-review-tree)))
    (list golden
          (rich-package-tree)
          (tree-with golden '("claims" 0 "assumptions") (vector "CA"))
          (tree-with golden '("claims" 0 "statement") "")
          (tree-with golden '("header" "title") "")
          (tree-with golden '("header" "scope") "")
          (tree-with golden '("claims" 0 "scope") "")
          (tree-with golden '("evidence" 0 "scope") "")
          (tree-with golden '("claims" 0 "source-id") "")
          (tree-with golden '("evidence" 0 "source-id") "")
          (tree-with golden '("evidence" 0 "claim-id") "C9")
          (tree-with golden '("claims" 0 "evidence-ids") (vector "E9"))
          (tree-with golden '("evidence" 0 "verdict") "contradicted")
          (tree-with golden '("runs" 0 "exit-code") 1)
          (tree-with golden '("header" "source-kind") "robot")
          (tree-with golden '("claims" 0 "review-mode") "panel")
          (tree-with golden '("evidence" 0 "review-mode") "panel")
          (tree-with (tree-with golden '("claims" 0 "statement") "") '("header" "title") ""))))

(deftest single-mode-invariance-all-inputs
  (let ((count 0) (problems '()))
    (dolist (tree (invariance-trees))
      (incf count)
      (let ((input (tree-octets tree)))
        (multiple-value-bind (variant changes) (swap-mode-octets input "manual" "single")
          (let ((manual (outcome (reverse-json:decode-review-package input)))
                (single (outcome (reverse-json:decode-review-package variant))))
            (cond ((zerop changes) (push (list count :no-manual-mode) problems))
                  ((not (eq (first manual) (first single)))
                   (push (list count :kind) problems))
                  ((eq (first manual) :error)
                   (unless (equal manual single) (push (list count :error) problems)))
                  ((not (equalp (decoded-package-octets single) variant))
                   (push (list count :package) problems))
                  ((not (equalp (swap-mode-octets (decoded-report-octets single) "single" "manual")
                                (decoded-report-octets manual)))
                   (push (list count :report) problems)))))))
    (ok (= count 18) "B4 eighteen corpus inputs")
    (ok (null problems) "B4 manual to single changes only echoed review-mode bytes"))
  (let ((problems '()))
    (dolist (overrides '((:statement :missing) (:scope "") (:evidence-ids #("E9"))
                         (:source-id "") (:assumptions #())))
      (flet ((records (mode)
               (apply #'mode-records mode mode mode
                      (if (eq (second overrides) :missing)
                          (list (first overrides) reverse::+missing+)
                          overrides))))
        (let ((manual (apply #'encode-package (records :manual)))
              (single (apply #'encode-package (records :single))))
          (unless (and (eq (first manual) :error) (equal manual single))
            (push overrides problems)))))
    (ok (null problems) "B4 E1 core causes are mode-invariant"))
  (note-acceptance :b4 'single-mode-invariance-all-inputs))

(deftest single-residual-diagnostic-absent
  ;; SINGLE-RESIDUAL-DIAGNOSTIC: statement'ı eksik/boş single claim residual
  ;; unsupported-review-mode taşımaz; path statement alanıdır.
  (ok (equal (map 'list (lambda (diagnostic)
                          (list (reverse::diagnostic-field diagnostic)
                                (reverse::diagnostic-code diagnostic)))
                  (nth-value 1 (reverse::validate-claim-record
                                (claim-record :review-mode :single
                                              :statement reverse::+missing+))))
             '((:statement :missing-statement)))
      "B4 missing-statement single claim has exactly [missing-statement]")
  (ok (equal (decode-tree (tree-with (mode-tree "single" "single" "single")
                                     '("claims" 0 "statement") ""))
             (core '("claims" 0 "statement") :invalid-claim-record))
      "B4 empty-statement single claim decodes to invalid-claim-record at statement")
  (ok (equal (apply #'encode-package (mode-records :single :single :single
                                                   :statement reverse::+missing+))
             (core '("claims" 0 "statement") :invalid-claim-record))
      "B4 missing-statement single claim encodes to invalid-claim-record at statement")
  (note-acceptance :b4 'single-residual-diagnostic-absent))

(deftest panel-composition-location-first-defect
  ;; B10 S2 (S-0028): B09 §8.5 :panel negatif tablosu composition kusurlarına
  ;; ve kapalı enum dışı `:bogus`/"bogus" vakalarına dönüşür (DATA §14.1/5).
  (let ((claims (vector (claim-record)))
        (evidence (vector (evidence-record)))
        (runs (vector (run-record))))
    (dolist (row (list
                  (list (encode-package (header-record :review-mode :panel) claims evidence runs)
                        (core '("header" "review-mode") :invalid-panel-participant-count)
                        "E1 panel header without a model participant")
                  (list (apply #'encode-package (duplicate-panel-records))
                        (core '("evidence" 0 "source-id") :duplicate-panel-assessment)
                        "E1 duplicate assessment at its input index")
                  (list (encode-package (header-record :review-mode :bogus :scope "")
                                        claims evidence runs)
                        (core '("header" "review-mode") :invalid-report-header)
                        "E1 header with another diagnostic")
                  (list (encode-package (header-record)
                                        (vector (claim-record :review-mode :bogus :scope ""))
                                        evidence runs)
                        (core '("claims" 0 "review-mode") :invalid-claim-record)
                        "E1 claim with another diagnostic")
                  (list (encode-package (header-record) claims
                                        (vector (evidence-record :review-mode :bogus)) runs)
                        (core '("evidence" 0 "review-mode") :invalid-evidence-record)
                        "E1 evidence")
                  (list (encode-package (header-record :review-mode :panel)
                                        (vector (claim-record :scope "")) evidence runs)
                        (core '("claims" 0 "scope") :invalid-claim-record)
                        "E1 claim classification precedes the composition gate")
                  (list (encode-model (model-with (golden-model) :review-mode :panel))
                        (rederivation '("report-model" "review-mode")
                                      :invalid-panel-participant-count)
                        "R1 panel header")
                  (list (encode-model (duplicate-panel-model))
                        (rederivation '("report-model" "evidence-closure" 3 "source-id")
                                      :duplicate-panel-assessment)
                        "R1 duplicate assessment at its closure index")
                  (list (encode-model (model-with (golden-model) :review-mode :bogus))
                        (core '("report-model" "review-mode") :invalid-report-header)
                        "R1 header")
                  (list (encode-model (rederivation-model
                                       :claims (vector (claim-record :review-mode :bogus))))
                        (rederivation '("report-model" "claims" 0 "review-mode")
                                      :invalid-claim-record)
                        "R1 claim")
                  (list (encode-model (rederivation-model
                                       :evidence (vector (evidence-record :review-mode :bogus))))
                        (rederivation '("report-model" "evidence-closure" 0 "review-mode")
                                      :invalid-evidence-record)
                        "R1 evidence")
                  (list (encode-package (header-record :review-mode :panel) claims
                                        (vector (evidence-record)
                                                (assessment "E2" "model-a" :supports))
                                        runs)
                        (core '("evidence" 1) :orphan-evidence-record)
                        "E1 orphan assessment stops before the composition gate")
                  (list (decode-tree
                         (tree-with (golden-review-tree) '("evidence")
                                    (vector (golden-evidence-tree)
                                            (tree-with (tree-with (golden-evidence-tree)
                                                                  '("id") "E2")
                                                       '("review-mode") "bogus"))))
                        (err :invalid-value '("evidence" 1 "review-mode"))
                        "D11 unknown review-mode wins before the orphan build gate")))
      (ok (equal (first row) (second row)) (format nil "B5 ~A" (third row)))))
  (note-acceptance :b5 'panel-composition-location-first-defect))

(deftest negative-paths-produce-no-octets-or-files
  (let ((directory (scratch-dir "b09-negative")))
    (let ((target (scratch-file directory "panel-package.json")))
      (ok (equal (outcome (apply #'reverse-json:write-review-package-file target
                                 (mode-records :panel :manual :manual)))
                 (core '("header" "review-mode") :invalid-panel-participant-count))
          "B6 participant-less panel package write fails with the E1 cause")
      (ok (not (scratch-exists-p target)) "B6 panel package write creates no file"))
    (let ((target (scratch-file directory "panel-report.json")))
      (ok (equal (outcome (reverse-json:write-report-model-file
                           target (model-with (golden-model) :review-mode :panel)))
                 (rederivation '("report-model" "review-mode")
                               :invalid-panel-participant-count))
          "B6 participant-less panel report write fails with the R1 cause")
      (ok (not (scratch-exists-p target)) "B6 panel report write creates no file"))
    (let ((target (scratch-file directory "residual.json")))
      (ok (equal (outcome (apply #'reverse-json:write-review-package-file target
                                 (mode-records :single :single :single
                                               :statement reverse::+missing+)))
                 (core '("claims" 0 "statement") :invalid-claim-record))
          "B6 invalid single package write fails")
      (ok (not (scratch-exists-p target)) "B6 invalid single package write creates no file")))
  (let ((review-golden (contract-golden-octets "<!-- GOLDEN-REVIEW-BEGIN -->"))
        (report-golden (contract-golden-octets "<!-- GOLDEN-REPORT-BEGIN -->")))
    (ok (and (= (length review-golden) 978) (= (length report-golden) 1218))
        "B6 MANUAL golden octet counts unchanged")
    (ok (and (null (search (utf8 "single") review-golden))
             (null (search (utf8 "single") report-golden)))
        "B6 MANUAL goldens carry no single literal")
    (ok (equalp (second (apply #'encode-package (golden-package))) review-golden)
        "B6 MANUAL review golden still produced"))
  (note-acceptance :b6 'negative-paths-produce-no-octets-or-files))

;;; ---------------------------------------------------------------------------
;;; B10 S2 (S-0028) — DATA-ADAPTER §14.2 PANEL kabul deltası

(defun assessment (id source-id stance &rest overrides)
  "Golden kimlikli claim C1'e bağlı model-assessment/ran/inconclusive kaydı."
  (apply #'evidence-record
         (append overrides
                 (list :id id :source-kind :model :source-id source-id
                       :kind :model-assessment :verdict :inconclusive
                       :test-id :not-applicable :verification-run-id :not-applicable
                       :assessment-stance stance))))

(defun observation (id verdict &rest overrides)
  "Golden kimlikli claim C1'e bağlı observation/ran kaydı; run gerektirmez."
  (apply #'evidence-record
         (append overrides
                 (list :id id :kind :observation :verdict verdict
                       :artifact-refs (vector "obs/o.txt") :test-id :not-applicable
                       :verification-run-id :not-applicable))))

(defun assessment-tree (id source-id stance &key (claim-id "C1") (review-mode "manual"))
  (let ((tree (golden-evidence-tree)))
    (dolist (change (list (cons "id" id) (cons "source-kind" "model")
                          (cons "source-id" source-id) (cons "review-mode" review-mode)
                          (cons "claim-id" claim-id) (cons "kind" "model-assessment")
                          (cons "verdict" "inconclusive") (cons "test-id" :null)
                          (cons "verification-run-id" :null)
                          (cons "assessment-stance" stance)))
      (setf tree (tree-with tree (list (car change)) (cdr change))))
    tree))

(defun panel-tree (header claim evidence &key (assessment-mode "manual")
                                              (source "model-a") (stance "supports"))
  "Golden package; claim C1'e E1'den sonra tek model-assessment M1 bağlıdır."
  (let ((tree (tree-with (mode-tree header claim evidence)
                         '("claims" 0 "evidence-ids") (vector "E1" "M1"))))
    (tree-with tree '("evidence")
               (vector (tree-get tree '("evidence" 0))
                       (assessment-tree "M1" source stance :review-mode assessment-mode)))))

(defun panel-report-tree (header claim evidence &key (assessment-mode "manual")
                                                     (source "model-a") (stance "supports"))
  (let ((tree (mode-report-tree header claim evidence)))
    (setf tree (tree-with tree '("report-model" "claims" 0 "evidence-ids")
                          (vector "E1" "M1")))
    (setf tree (tree-with tree '("report-model" "classifications" 0 "used-evidence-ids")
                          (vector "E1" "M1")))
    (tree-with tree '("report-model" "evidence-closure")
               (vector (tree-get tree '("report-model" "evidence-closure" 0))
                       (assessment-tree "M1" source stance :review-mode assessment-mode)))))

(defun panel-package (sources &key (header :panel))
  "Core kayıtlar: golden E1 ve SOURCES sırasıyla M1… assessment'ları claim C1'e bağlı."
  (let* ((assessments (loop for source in sources
                            for index from 1
                            collect (assessment (format nil "M~D" index) source :supports)))
         (ids (cons "E1" (mapcar #'reverse::evidence-record-id assessments))))
    (list (header-record :review-mode header)
          (vector (claim-record :evidence-ids (coerce ids 'simple-vector)))
          (coerce (cons (evidence-record) assessments) 'simple-vector)
          (vector (run-record)))))

(defun panel-package-tree (sources &key (header "panel"))
  (let ((tree (tree-with (golden-review-tree) '("header" "review-mode") header))
        (ids (list "E1"))
        (items (list (golden-evidence-tree))))
    (loop for source in sources
          for index from 1
          for id = (format nil "M~D" index)
          do (setf ids (append ids (list id))
                   items (append items (list (assessment-tree id source "supports")))))
    (tree-with (tree-with tree '("claims" 0 "evidence-ids") (coerce ids 'simple-vector))
               '("evidence") (coerce items 'simple-vector))))

(defun duplicate-panel-records ()
  "PANEL header; claim C1 = (E1 M1 M2 M3); input evidence sırası (M3 E1 M1 M2).
M3, M1 ile aynı source-id'yi taşır: input index 0, closure index 3."
  (list (header-record :review-mode :panel)
        (vector (claim-record :evidence-ids (vector "E1" "M1" "M2" "M3")))
        (vector (assessment "M3" "model-a" :contradicts) (evidence-record)
                (assessment "M1" "model-a" :supports) (assessment "M2" "model-b" :supports))
        (vector (run-record))))

(defun duplicate-panel-tree ()
  (tree-with (tree-with (tree-with (golden-review-tree) '("header" "review-mode") "panel")
                        '("claims" 0 "evidence-ids") (vector "E1" "M1" "M2" "M3"))
             '("evidence")
             (vector (assessment-tree "M3" "model-a" "contradicts") (golden-evidence-tree)
                     (assessment-tree "M1" "model-a" "supports")
                     (assessment-tree "M2" "model-b" "supports"))))

(defun duplicate-panel-model ()
  "Aynı kayıtlar manual header ile kurulur, sonra header `panel` yapılır."
  (model-with (apply #'reverse:build-report-model
                     (cons (header-record) (rest (duplicate-panel-records))))
              :review-mode :panel))

(defun build-condition (records)
  "RECORDS ile `build-report-model`; condition varsa (sınıf payload) listesi."
  (handler-case (progn (apply #'reverse:build-report-model records) nil)
    (reverse::manual-contract-error (condition)
      (list (type-of condition) (reverse::condition-payload-vector condition)))))

(defun markdown-lines (model)
  (uiop:split-string (reverse:render-report model :markdown) :separator '(#\Newline)))

(defun enum-values (lines name)
  "LINES içinde exact `NAME: `değer`` satırlarının değerleri, sırasıyla."
  (let ((prefix (format nil "~A: `" name)))
    (loop for line in lines
          when (and (> (length line) (length prefix))
                    (string= prefix line :end2 (length prefix))
                    (char= (char line (1- (length line))) #\`))
            collect (subseq line (length prefix) (1- (length line))))))

(defun string-field-values (lines name)
  "LINES içinde exact `NAME:` satırından sonraki fence içindeki tek satır değerler."
  (let ((label (format nil "~A:" name)))
    (loop for tail on lines
          when (string= (first tail) label)
            collect (third tail))))

(defun production-source-texts ()
  (mapcar #'uiop:read-file-string
          (directory (merge-pathnames
                      (make-pathname :directory '(:relative "src" :wild-inferiors)
                                     :name :wild :type "lisp")
                      (asdf:system-source-directory "reverse")))))

(deftest panel-review-modes-and-retired-cause-are-exact
  ;; §14.2/1: header, claim, evidence ve report-model yönlerinde üç mode
  ;; pozitif; emekli kod kaynakta ve davranışta yok; unknown enum fail-closed.
  (dolist (mode '("manual" "single" "panel"))
    (let* ((input (tree-octets (panel-tree mode mode mode :assessment-mode mode)))
           (decoded (outcome (reverse-json:decode-review-package input)))
           (keyword (mode-keyword mode)))
      (ok (equal (decoded-modes decoded) (list keyword keyword keyword keyword))
          "C1 package decodes with the same mode on every record")
      (ok (equalp (decoded-package-octets decoded) input)
          "C1 decode then encode reproduces the package bytes")
      (ok (equalp (decoded-report-octets decoded)
                  (tree-octets (panel-report-tree mode mode mode :assessment-mode mode)))
          "C1 report-model encodes")
      (ok (equalp (second (apply #'encode-package
                                 (rest (outcome (reverse-json:decode-review-package input)))))
                  input)
          "C1 decoded core records encode to the same bytes")))
  (dolist (path '(("header" "review-mode") ("claims" 0 "review-mode")
                  ("evidence" 0 "review-mode")))
    (ok (equal (decode-tree (tree-with (golden-review-tree) path "bogus"))
               (err :invalid-value path))
        "C1 unknown review-mode literal is D11 invalid-value"))
  (ok (equal (list (encode-package (header-record :review-mode :bogus) (vector (claim-record))
                                   (vector (evidence-record)) (vector (run-record)))
                   (encode-package (header-record) (vector (claim-record :review-mode :bogus))
                                   (vector (evidence-record)) (vector (run-record)))
                   (encode-package (header-record) (vector (claim-record))
                                   (vector (evidence-record :review-mode :bogus))
                                   (vector (run-record))))
             (list (core '("header" "review-mode") :invalid-report-header)
                   (core '("claims" 0 "review-mode") :invalid-claim-record)
                   (core '("evidence" 0 "review-mode") :invalid-evidence-record)))
      "C1 unknown review-mode keyword is the record E1 cause")
  (let ((symbol (find-symbol "UNSUPPORTED-REVIEW-MODE" "REVERSE")))
    (ok (or (null symbol) (null (find-class symbol nil)))
        "C1 retired condition class is absent"))
  (ok (notany (lambda (text) (search "unsupported-review-mode" (string-downcase text)))
              (production-source-texts))
      "C1 retired code is absent from every production source")
  (ok (every (lambda (mode)
               (and (reverse::validate-claim-record (claim-record :review-mode mode))
                    (reverse::validate-report-header (header-record :review-mode mode))
                    (reverse:validate-evidence-record (evidence-record :review-mode mode))))
             '(:manual :single :panel))
      "C1 every validator accepts all three review modes")
  (note-acceptance :c1 'panel-review-modes-and-retired-cause-are-exact))

(deftest panel-participant-counts-and-no-model-resilience
  ;; §14.2/2: PANEL header altında 0/1/2/3 participant; participant yalnız
  ;; model-assessment source-id'sidir (test evidence ve header sayılmaz); aynı
  ;; kayıtlar manual/single header altında kurulur; sahte participant yok.
  (dolist (row '((() nil 0) (("model-a") "single-review") (("model-a" "model-b") "two-review")
                 (("model-a" "model-b" "model-c") nil 3)))
    (destructuring-bind (sources state &optional actual-count) row
      (let ((decoded (decode-tree (panel-package-tree sources)))
            (encoded (apply #'encode-package (panel-package sources))))
        (if actual-count
            (progn
              (ok (equal decoded (core '("header" "review-mode")
                                       :invalid-panel-participant-count))
                  "C2 D13 count defect cause and path")
              (ok (equal encoded (core '("header" "review-mode")
                                       :invalid-panel-participant-count))
                  "C2 E1 count defect cause and path")
              (ok (equalp (build-condition (panel-package sources))
                          (list 'reverse::invalid-panel-participant-count
                                (vector actual-count)))
                  "C2 core payload is the exact actual count"))
            (let ((lines (markdown-lines
                          (apply #'reverse:build-report-model (rest decoded)))))
              (ok (eq (first decoded) :ok) "C2 one or two participants decode")
              (ok (eq (first encoded) :ok) "C2 one or two participants encode")
              (ok (equal (enum-values lines "panel-state") (list state))
                  "C2 panel-state follows the distinct participant count")
              (ok (equal (append (string-field-values lines "panel-participant[1]")
                                 (string-field-values lines "panel-participant[2]")
                                 (string-field-values lines "panel-participant[3]"))
                         sources)
                  "C2 participants are exactly the model source-ids in order"))))
      (dolist (mode '(:manual :single))
        (ok (null (build-condition (panel-package sources :header mode)))
            "C2 the same records build under a non-panel header"))))
  (ok (equal (encode-model (model-with (golden-model) :review-mode :panel))
             (rederivation '("report-model" "review-mode") :invalid-panel-participant-count))
      "C2 R1 participant-less panel report cause and path")
  (ok (equal (encode-model (model-with (apply #'reverse:build-report-model
                                              (panel-package '("model-a" "model-b" "model-c")
                                                             :header :manual))
                                       :review-mode :panel))
             (rederivation '("report-model" "review-mode") :invalid-panel-participant-count))
      "C2 R1 three-participant panel report cause and path")
  (flet ((two-claim-records (first-source second-source)
           ;; C1 = (E1 M1), C2 = (M2): iki claim, iki ayrı string nesnesi.
           (list (header-record :review-mode :panel)
                 (vector (claim-record :evidence-ids (vector "E1" "M1"))
                         (claim-record :id "C2" :evidence-ids (vector "M2")))
                 (vector (evidence-record) (assessment "M1" first-source :supports)
                         (assessment "M2" second-source :supports :claim-id "C2"))
                 (vector (run-record)))))
    (dolist (row (list (list (copy-seq "Model-Z") (copy-seq "Model-Z") "single-review"
                             '("Model-Z") "C2 fresh equal source-ids are one participant")
                       (list (copy-seq "model-z") (copy-seq "Model-Z") "two-review"
                             '("model-z" "Model-Z")
                             "C2 case-different source-ids are two participants")))
      (destructuring-bind (first-source second-source state participants label) row
        (let* ((records (two-claim-records first-source second-source))
               (evidence (third records)))
          (ok (not (eq (reverse::evidence-record-source-id (svref evidence 1))
                       (reverse::evidence-record-source-id (svref evidence 2))))
              "C2 fixture source-ids are distinct string objects")
          (let ((lines (markdown-lines (apply #'reverse:build-report-model records))))
            (ok (and (equal (enum-values lines "panel-state") (list state))
                     (equal (append (string-field-values lines "panel-participant[1]")
                                    (string-field-values lines "panel-participant[2]")
                                    (string-field-values lines "panel-participant[3]"))
                            participants))
                label))))))
  (note-acceptance :c2 'panel-participant-counts-and-no-model-resilience))

(deftest panel-duplicate-assessment-paths-are-exact
  ;; §14.2/3: aynı claim/source-id ikinci assessment; E1/D13 input index'i, R1
  ;; closure index'i; payload evidence/claim/source; ilk duplicate claim sırası.
  (ok (equal (decode-tree (duplicate-panel-tree))
             (core '("evidence" 0 "source-id") :duplicate-panel-assessment))
      "C3 D13 duplicate path uses the input evidence index")
  (ok (equal (apply #'encode-package (duplicate-panel-records))
             (core '("evidence" 0 "source-id") :duplicate-panel-assessment))
      "C3 E1 duplicate path uses the input evidence index")
  (ok (equal (encode-model (duplicate-panel-model))
             (rederivation '("report-model" "evidence-closure" 3 "source-id")
                           :duplicate-panel-assessment))
      "C3 R1 duplicate path uses the closure index")
  (ok (equalp (build-condition (duplicate-panel-records))
              (list 'reverse::duplicate-panel-assessment (vector "M3" "C1" "model-a")))
      "C3 core payload is evidence-id claim-id source-id")
  (let ((two-claims
          (list (header-record :review-mode :panel)
                (vector (claim-record :evidence-ids (vector "E1" "M1"))
                        (claim-record :id "C2" :evidence-ids (vector "M2")))
                (vector (evidence-record) (assessment "M1" "model-a" :supports)
                        (assessment "M2" "model-a" :contradicts :claim-id "C2"))
                (vector (run-record))))
        (first-duplicate
          (list (header-record :review-mode :panel)
                (vector (claim-record :evidence-ids (vector "E1" "M1" "M2" "M3"))
                        (claim-record :id "C2" :evidence-ids (vector "M4" "M5")))
                (vector (evidence-record) (assessment "M1" "model-a" :supports)
                        (assessment "M2" "model-b" :supports)
                        (assessment "M3" "model-b" :uncertain)
                        (assessment "M4" "model-a" :supports :claim-id "C2")
                        (assessment "M5" "model-a" :supports :claim-id "C2"))
                (vector (run-record)))))
    (ok (null (build-condition two-claims))
        "C3 the same source-id on another claim is not a duplicate")
    (ok (equal (first (apply #'encode-package two-claims)) :ok)
        "C3 the same source-id on another claim encodes")
    (ok (equalp (build-condition first-duplicate)
                (list 'reverse::duplicate-panel-assessment (vector "M3" "C1" "model-b")))
        "C3 the first duplicate in claim and evidence order is reported"))
  (flet ((same-claim (first-source second-source)
           ;; C1 = (E1 M1 M2): aynı claim'de iki assessment, iki ayrı string nesnesi.
           (list (header-record :review-mode :panel)
                 (vector (claim-record :evidence-ids (vector "E1" "M1" "M2")))
                 (vector (evidence-record) (assessment "M1" first-source :supports)
                         (assessment "M2" second-source :contradicts))
                 (vector (run-record)))))
    (let ((fresh (same-claim (copy-seq "Model-Z") (copy-seq "Model-Z")))
          (cased (same-claim (copy-seq "model-z") (copy-seq "Model-Z"))))
      (ok (not (eq (reverse::evidence-record-source-id (svref (third fresh) 1))
                   (reverse::evidence-record-source-id (svref (third fresh) 2))))
          "C3 fixture source-ids are distinct string objects")
      (ok (equalp (build-condition fresh)
                  (list 'reverse::duplicate-panel-assessment (vector "M2" "C1" "Model-Z")))
          "C3 fresh equal source-ids on one claim are a duplicate")
      (ok (null (build-condition cased))
          "C3 case-different source-ids on one claim are not a duplicate")))
  (note-acceptance :c3 'panel-duplicate-assessment-paths-are-exact))

(deftest panel-claim-states-are-exact
  ;; §14.2/4: assessment yok, tek participant, aynı iki stance, farklı iki stance.
  (let* ((records
           (list (header-record :review-mode :panel)
                 (vector (claim-record :evidence-ids (vector "E1"))
                         (claim-record :id "C2" :evidence-ids (vector "M1"))
                         (claim-record :id "C3" :evidence-ids (vector "M2" "M3"))
                         (claim-record :id "C4" :evidence-ids (vector "M4" "M5")))
                 (vector (evidence-record)
                         (assessment "M1" "model-a" :uncertain :claim-id "C2")
                         (assessment "M2" "model-a" :supports :claim-id "C3")
                         (assessment "M3" "model-b" :supports :claim-id "C3")
                         (assessment "M4" "model-a" :supports :claim-id "C4")
                         (assessment "M5" "model-b" :contradicts :claim-id "C4"))
                 (vector (run-record))))
         (model (apply #'reverse:build-report-model records))
         (lines (markdown-lines model)))
    (ok (equal (enum-values lines "panel-claim-state")
               '("no-assessment" "single-review" "agreement" "disagreement"))
        "C4 claim states are exact and in claim order")
    (ok (equal (enum-values lines "panel-state") '("two-review"))
        "C4 report state is two-review")
    (ok (equal (append (enum-values lines "panel-assessment[1]-stance")
                       (enum-values lines "panel-assessment[2]-stance"))
               '("uncertain" "supports" "supports" "supports" "contradicts"))
        "C4 per-claim assessment numbering restarts at one")
    (ok (equal (map 'list (lambda (record)
                            (list (reverse::classification-record-kind-state record)
                                  (reverse::classification-record-verdict-state record)
                                  (reverse::classification-record-display-label record)))
                    (reverse::report-model-classifications model))
               '((:test :supported :tested)
                 (:model-assessment :inconclusive :hypothesis)
                 (:model-assessment :inconclusive :hypothesis)
                 (:model-assessment :inconclusive :hypothesis)))
        "C4 agreement and disagreement do not change the classification")
    (ok (equalp (map 'list #'reverse/tests/s3::classification-fields
                     (reverse::report-model-classifications model))
                (map 'list #'reverse/tests/s3::classification-fields
                     (reverse::report-model-classifications
                      (apply #'reverse:build-report-model
                             (cons (header-record) (rest records))))))
        "C4 classifications equal the manual-header build"))
  (note-acceptance :c4 'panel-claim-states-are-exact))

(deftest panel-technical-relation-matrix-is-exact
  ;; §14.2/5: üç stance × teknik verdict-state. supported/contradicted/
  ;; inconclusive hücreleri public render'dan okunur. `unresolved` verdict-state
  ;; model-assessment taşıyan claim'de public olarak erişilemez (R-0027 §6
  ;; not 3); bu üç hücre private `panel-technical-relation` türetmesiyle
  ;; bağlanır ve erişilemezlik ayrıca gösterilir.
  (let ((cells '((:supports :supported "consistent") (:supports :contradicted "conflicts")
                 (:supports :inconclusive "no-technical-verdict")
                 (:contradicts :supported "conflicts") (:contradicts :contradicted "consistent")
                 (:contradicts :inconclusive "no-technical-verdict")
                 (:uncertain :supported "no-technical-verdict")
                 (:uncertain :contradicted "no-technical-verdict")
                 (:uncertain :inconclusive "no-technical-verdict")))
        (problems '()))
    (dolist (cell cells)
      (destructuring-bind (stance verdict relation) cell
        (flet ((model (header evidence-ids evidence)
                 (reverse:build-report-model (header-record :review-mode header)
                                             (vector (claim-record :evidence-ids evidence-ids))
                                             evidence (vector))))
          (let* ((panel (model :panel (vector "O1" "M1")
                               (vector (observation "O1" verdict)
                                       (assessment "M1" "model-a" stance))))
                 (bare (model :manual (vector "O1") (vector (observation "O1" verdict))))
                 (classification (aref (reverse::report-model-classifications panel) 0)))
            (unless (and (eq (reverse::classification-record-verdict-state classification)
                             verdict)
                         (equal (enum-values (markdown-lines panel)
                                             "panel-assessment[1]-technical-relation")
                                (list relation))
                         (equal (subseq (reverse/tests/s3::classification-fields
                                         classification)
                                        1 6)
                                (subseq (reverse/tests/s3::classification-fields
                                         (aref (reverse::report-model-classifications bare) 0))
                                        1 6)))
              (push cell problems))))))
    (ok (= (length cells) 9) "C5 nine publicly reachable cells")
    (ok (null problems)
        "C5 public relation equals the mapping and leaves the classification unchanged"))
  (ok (equal (mapcar (lambda (stance) (reverse::panel-technical-relation stance :unresolved))
                     '(:supports :contradicts :uncertain))
             '(:no-technical-verdict :no-technical-verdict :no-technical-verdict))
      "C5 three unresolved cells by private derivation")
  (ok (eq (reverse::classification-record-verdict-state
           (aref (reverse::report-model-classifications
                  (reverse:build-report-model
                   (header-record :review-mode :panel)
                   (vector (claim-record :evidence-ids (vector "E1" "M1")))
                   (vector (evidence-record :execution :not-run :verdict :unresolved
                                            :verification-run-id :not-applicable)
                           (assessment "M1" "model-a" :supports))
                   (vector)))
                 0))
          :inconclusive)
      "C5 a ran model assessment lifts an unresolved claim to inconclusive")
  (note-acceptance :c5 'panel-technical-relation-matrix-is-exact))

(deftest panel-mixed-reuse-attribution-and-no-fabrication
  ;; §14.2/6: 27 header/claim/evidence mode birleşimi; assessment önceden
  ;; kaydedilmiş SINGLE kaydıdır ve exact source-id ile yeniden kullanılır; tek
  ;; participant'ta ikinci participant uydurulmaz.
  (let ((source (format nil "  Model-X/~C 2 " (code-char #xC7)))
        (count 0)
        (problems '()))
    (dolist (h '("manual" "single" "panel"))
      (dolist (c '("manual" "single" "panel"))
        (dolist (e '("manual" "single" "panel"))
          (incf count)
          (let* ((input (tree-octets (panel-tree h c e :assessment-mode "single"
                                                       :source source)))
                 (decoded (outcome (reverse-json:decode-review-package input))))
            (cond ((not (equal (decoded-modes decoded)
                               (mapcar #'mode-keyword (list h c e "single"))))
                   (push (list h c e :decode) problems))
                  ((not (equalp (decoded-package-octets decoded) input))
                   (push (list h c e :package) problems))
                  ((not (equalp (decoded-report-octets decoded)
                                (tree-octets (panel-report-tree h c e
                                                                :assessment-mode "single"
                                                                :source source))))
                   (push (list h c e :report) problems)))))))
    (ok (= count 27) "C6 twenty-seven header/claim/evidence mode combinations")
    (ok (null problems) "C6 mixed modes round-trip without inheritance or coercion")
    (let* ((decoded (outcome (reverse-json:decode-review-package
                              (tree-octets (panel-tree "panel" "single" "manual"
                                                       :assessment-mode "single"
                                                       :source source)))))
           (lines (markdown-lines (apply #'reverse:build-report-model (rest decoded)))))
      (ok (equal (enum-values lines "panel-state") '("single-review"))
          "C6 one participant is single-review")
      (ok (equal (string-field-values lines "panel-participant[1]") (list source))
          "C6 participant is the exact SINGLE source-id")
      (ok (null (string-field-values lines "panel-participant[2]"))
          "C6 no second participant is fabricated")
      (ok (equal (string-field-values lines "panel-assessment[1]-source-id") (list source))
          "C6 assessment attribution is the exact source-id")
      (ok (null (string-field-values lines "panel-assessment[2]-source-id"))
          "C6 no second assessment is fabricated")
      (ok (equal (enum-values lines "review-mode") '("panel" "single" "manual" "single"))
          "C6 record modes stay as given")))
  (note-acceptance :c6 'panel-mixed-reuse-attribution-and-no-fabrication))

(deftest panel-direct-and-rederivation-causes-are-exact
  ;; §14.2/7: direct 16, relational 11, re-derivation 15; count/duplicate
  ;; cause/path ve ilk-kusur sırası; negatif yollar octet/file üretmez.
  (ok (equal (list (length +direct-codes+) (length +relational-codes+)
                   (length +rederivation-codes+))
             '(16 11 15))
      "C7 closed cause set sizes")
  (ok (equal (last +rederivation-codes+ 2)
             '(:invalid-panel-participant-count :duplicate-panel-assessment))
      "C7 the two PANEL codes close the re-derivation allowlist")
  (ok (equal (list (reverse::rederivation-condition-code
                    (make-condition 'reverse::invalid-panel-participant-count :actual-count 3))
                   (reverse::rederivation-condition-code
                    (make-condition 'reverse::duplicate-panel-assessment
                                    :evidence-id "M2" :claim-id "C1" :source-id "a")))
             '(:invalid-panel-participant-count :duplicate-panel-assessment))
      "C7 core re-derivation codes")
  (ok (equalp (list (reverse::condition-payload-vector
                     (make-condition 'reverse::invalid-panel-participant-count :actual-count 3))
                    (reverse::condition-payload-vector
                     (make-condition 'reverse::duplicate-panel-assessment
                                     :evidence-id "M2" :claim-id "C1" :source-id "a")))
              (list (vector 3) (vector "M2" "C1" "a")))
      "C7 core payload vectors")
  (dolist (row (list
                (list (apply #'encode-package
                             (panel-package '("model-a" "model-a" "model-b" "model-c")))
                      (core '("header" "review-mode") :invalid-panel-participant-count)
                      "E1 count precedes duplicate")
                (list (destructuring-bind (header claims evidence runs)
                          (duplicate-panel-records)
                        (declare (ignore runs))
                        (encode-package header claims evidence
                                        (vector (run-record) (run-record :run-id "RUN9"))))
                      (core '("evidence" 0 "source-id") :duplicate-panel-assessment)
                      "E1 duplicate precedes the unreferenced run")
                (list (encode-package (header-record :review-mode :panel)
                                      (vector (claim-record))
                                      (vector (evidence-record)
                                              (assessment "M9" "model-a" :supports
                                                          :claim-id "C9"))
                                      (vector (run-record)))
                      (core '("evidence" 1) :orphan-evidence-record)
                      "E1 orphan precedes count")
                (list (encode-package (header-record :review-mode :panel :title "")
                                      (vector (claim-record)) (vector (evidence-record))
                                      (vector (run-record)))
                      (core '("header" "title") :invalid-report-header)
                      "E1 header precedes count")
                (list (decode-tree (tree-with (panel-package-tree '()) '("claims" 0 "scope") ""))
                      (core '("claims" 0 "scope") :invalid-claim-record)
                      "D12 claim precedes D13 count")
                (list (decode-tree
                       (tree-with (panel-package-tree '("model-a")) '("evidence")
                                  (vector (golden-evidence-tree)
                                          (assessment-tree "M1" "model-a" "supports")
                                          (tree-with (assessment-tree "M9" "model-b"
                                                                      "supports")
                                                     '("scope") ""))))
                      (core '("evidence" 2 "scope") :invalid-evidence-record)
                      "D12 unbound evidence precedes the D13 orphan")
                (list (decode-tree (tree-with (panel-package-tree '())
                                              '("evidence" 0 "review-mode") "bogus"))
                      (err :invalid-value '("evidence" 0 "review-mode"))
                      "D11 precedes D13 count")))
    (ok (equal (first row) (second row)) (format nil "C7 ~A" (third row))))
  (let ((directory (scratch-dir "b10-negative")))
    (dolist (row (list (list "count.json" (panel-package '()))
                       (list "duplicate.json" (duplicate-panel-records))))
      (let ((target (scratch-file directory (first row))))
        (ok (eq (first (outcome (apply #'reverse-json:write-review-package-file target
                                       (second row))))
                :error)
            "C7 composition package write fails")
        (ok (not (scratch-exists-p target)) "C7 composition package write creates no file")))
    (let ((target (scratch-file directory "duplicate-report.json")))
      (ok (equal (outcome (reverse-json:write-report-model-file target (duplicate-panel-model)))
                 (rederivation '("report-model" "evidence-closure" 3 "source-id")
                               :duplicate-panel-assessment))
          "C7 composition report write fails with the R1 cause")
      (ok (not (scratch-exists-p target)) "C7 composition report write creates no file")))
  (ok (equal (list (first (apply #'encode-package (panel-package '())))
                   (length (apply #'encode-package (panel-package '()))))
             '(:error 4))
      "C7 E1 composition outcome carries no octets")
  (note-acceptance :c7 'panel-direct-and-rederivation-causes-are-exact))

(deftest manual-single-bytes-and-goldens-unchanged
  ;; §14.2/8: MANUAL/SINGLE package, report ve Markdown byte'ları ile iki MANUAL
  ;; golden değişmez; model-assessment taşıyan MANUAL/SINGLE raporu PANEL
  ;; bölümü üretmez.
  (let ((review-golden (contract-golden-octets "<!-- GOLDEN-REVIEW-BEGIN -->"))
        (report-golden (contract-golden-octets "<!-- GOLDEN-REPORT-BEGIN -->")))
    (ok (and (= (length review-golden) 978) (= (length report-golden) 1218))
        "C8 MANUAL golden octet counts unchanged")
    (ok (and (equalp (second (apply #'encode-package (golden-package))) review-golden)
             (equalp (second (encode-model (golden-model))) report-golden))
        "C8 production encoders still produce both MANUAL goldens")
    (ok (and (null (search (utf8 "panel") review-golden))
             (null (search (utf8 "panel") report-golden)))
        "C8 MANUAL goldens carry no panel literal"))
  (ok (equalp (second (apply #'encode-package (mode-records :single :single :single)))
              (tree-octets (mode-tree "single" "single" "single")))
      "C8 SINGLE package bytes unchanged")
  (ok (string= (reverse:render-report (reverse/tests/s4::golden-model) :markdown)
               (reverse/tests/s4::golden-expected-markdown))
      "C8 MANUAL Markdown golden unchanged")
  (multiple-value-bind (header claims evidence runs) (reverse/tests/s4::golden-fixture)
    (flet ((swap (record) (reverse/tests/s3::with-review-mode record :manual :single)))
      (ok (string= (reverse:render-report
                    (reverse:build-report-model (swap header) (map 'simple-vector #'swap claims)
                                                (map 'simple-vector #'swap evidence) runs)
                    :markdown)
                   (reverse/tests/s4::mode-golden-markdown '(:single :single :single :single)))
          "C8 SINGLE Markdown unchanged")))
  (dolist (mode '(:manual :single))
    (let ((text (reverse:render-report
                 (apply #'reverse:build-report-model
                        (panel-package '("model-a" "model-b") :header mode))
                 :markdown)))
      (ok (uiop:string-prefix-p (format nil "# reverse MANUAL report~%") text)
          "C8 non-panel header keeps the MANUAL heading")
      (ok (and (null (search "## Panel" text)) (null (search "### Panel assessment" text))
               (null (search "panel-" text)))
          "C8 non-panel header renders no PANEL section")))
  (note-acceptance :c8 'manual-single-bytes-and-goldens-unchanged))
