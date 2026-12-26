;;;; tests/s3-classify.lisp — `classify-claim` exact fixture'ları, kapı
;;;; önceliği, bağsız kayıtlar, tazelik/değişmezlik, condition kapsam kapısı ve
;;;; üç diş çifti (S-0008 kapsam 6–7 + S-0008-A1 F2 + P-0009 O-1).
;;;;
;;;; Beklenen condition'lar yalnız `((:signals reverse::<ad>) payload)` verisiyle
;;;; yazılır; kapsam kapısı bu dosyayı S2-C1 yapısal okuyucusuyla okuyup iki
;;;; elemanlı `(:signals <REVERSE sembolü>)` listelerini sayar.

(in-package #:reverse/tests/s3)

(defun inputs (claim evidence &optional runs)
  (values claim (coerce evidence 'simple-vector) (coerce runs 'simple-vector)))

(defun nils (count)
  (make-array count :initial-element nil))

(defmacro fx (name expectation &body body)
  `(fixture ,name (lambda () ,@body) ,expectation))

(defun f2-step7-records ()
  "F2 adım 7: farklı ve boş olmayan tanılara sahip iki bağlı evidence."
  (values (make-ev "E1" :detail reverse::+missing+)
          (make-ev "E2" :scope reverse::+missing+)))

(defun f2-step7-expectation ()
  (let ((e1 (f2-step7-records)))
    (list '(:signals reverse::invalid-evidence-record)
          (list :evidence-id "E1"
                :diagnostics (normalize-value
                              (nth-value 1 (reverse:validate-evidence-record e1)))))))

(defun all-fixtures ()
  "Taze fixture listesi. Ad önekleri: 12.* contract §12, adj.* komşu adım,
f2.* adım-içi öncelik, o1.* P-0009 O-1, unbound.* bağsız kayıt, step1.* tür."
  (list
   ;; -- §12.4: model assessment hükmü yükseltmez
   (fx "12.4a" '(:classification ("C" :model-assessment :ran :inconclusive
                                  :complete-with-assumptions :hypothesis (:vector "M1") (:vector)))
     (inputs (make-claim :evidence-ids '("M1"))
             (list (make-ev "M1" :kind :model-assessment :verdict :inconclusive
                                 :stance :supports))))
   (fx "12.4b" '(:classification ("C" :model-assessment :ran :inconclusive
                                  :complete-with-assumptions :hypothesis
                                  (:vector "M1" "M2") (:vector)))
     (inputs (make-claim :evidence-ids '("M1" "M2"))
             (list (make-ev "M1" :kind :model-assessment :verdict :unresolved
                                 :stance :supports)
                   (make-ev "M2" :kind :model-assessment :verdict :inconclusive
                                 :stance :supports))))
   (fx "12.4c" '(:classification ("C" :model-assessment :ran :inconclusive
                                  :complete-with-assumptions :hypothesis
                                  (:vector "M1" "M2" "T1") (:vector)))
     (inputs (make-claim :evidence-ids '("M1" "M2" "T1"))
             (list (make-ev "M1" :kind :model-assessment :verdict :inconclusive
                                 :stance :supports)
                   (make-ev "M2" :kind :model-assessment :verdict :inconclusive
                                 :stance :supports)
                   (make-ev "T1" :kind :test :execution :not-run :verdict :unresolved))))
   (fx "12.4d" '(:classification ("C" :model-assessment :ran :inconclusive
                                  :complete-not-applicable :hypothesis (:vector "M1") (:vector)))
     (inputs (make-claim :assumptions :not-applicable :evidence-ids '("M1"))
             (list (make-ev "M1" :kind :model-assessment :verdict :unresolved
                                 :stance :contradicts))))
   ;; -- §12.6: §6 kombinasyonları, mismatch, used-evidence-ids sırası
   (fx "12.6a" '(:classification ("C" :model-assessment :ran :inconclusive
                                  :complete-with-assumptions :hypothesis
                                  (:vector "T1" "M1") (:vector)))
     (inputs (make-claim :evidence-ids '("T1" "M1"))
             (list (make-ev "T1" :kind :test :execution :not-run :verdict :inconclusive)
                   (make-ev "M1" :kind :model-assessment :verdict :inconclusive))))
   (fx "12.6b" '((:signals reverse::evidence-claim-mismatch)
                 (:evidence-id "E1" :claim-id "C" :evidence-claim-id "C-OTHER"))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1" :claim-id "C-OTHER"))))
   (fx "12.6c" '(:classification ("C" :observation :ran :contradicted
                                  :complete-with-assumptions :contradicted
                                  (:vector "E2" "E1") (:vector)))
     (inputs (make-claim :evidence-ids '("E2" "E1"))
             (list (make-ev "E1" :verdict :contradicted)
                   (make-ev "E2" :verdict :supported))))
   (fx "12.6d" '(:classification ("C" :claim-only :not-run :unresolved
                                  :complete-with-assumptions :hypothesis (:vector) (:vector)))
     (inputs (make-claim) '()))
   (fx "12.6e" '(:classification ("C" :test :ran :supported :complete-with-assumptions
                                  :tested (:vector "O1" "T1") (:vector)))
     (inputs (make-claim :evidence-ids '("O1" "T1"))
             (list (make-ev "O1") (make-ev "T1" :kind :test))
             (list (make-run "R-T1"))))
   (fx "12.6f" '(:classification ("C" :proof :not-run :unresolved :complete-with-assumptions
                                  :not-run (:vector "T1" "P1") (:vector)))
     (inputs (make-claim :evidence-ids '("T1" "P1"))
             (list (make-ev "T1" :kind :test :execution :not-run :verdict :inconclusive)
                   (make-ev "P1" :kind :proof :execution :not-run :verdict :unresolved))))
   ;; -- §12.7: proved'un önkoşulları (classification kısmı)
   (fx "12.7a" '((:signals reverse::invalid-evidence-record)
                 (:evidence-id "P1"
                  :diagnostics (:vector (:artifact-refs :artifact-refs-required :not-applicable)
                                        (:record :proof-run-provenance-missing :not-applicable))))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :artifact-refs (vector)))
             (list (make-run "R-P1"))))
   (fx "12.7b" '((:signals reverse::invalid-evidence-record)
                 (:evidence-id "P1"
                  :diagnostics (:vector (:proof-model :proof-model-required :not-applicable))))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :proof-model reverse::+missing+))
             (list (make-run "R-P1"))))
   (fx "12.7c" '((:signals reverse::invalid-evidence-record)
                 (:evidence-id "P1"
                  :diagnostics (:vector (:record :proof-assumptions-required :not-applicable))))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :assumptions :not-applicable))
             (list (make-run "R-P1"))))
   (fx "12.7d" '((:signals reverse::proof-context-mismatch)
                 (:evidence-id "P1" :context-state :complete-not-applicable))
     (inputs (make-claim :assumptions :not-applicable :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof))
             (list (make-run "R-P1"))))
   (fx "12.7e" '((:signals reverse::invalid-evidence-record)
                 (:evidence-id "P1"
                  :diagnostics (:vector (:record :proof-run-provenance-missing :not-applicable))))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :check :human-check :source-kind :tool))))
   (fx "12.7f" '((:signals reverse::invalid-evidence-record)
                 (:evidence-id "P1"
                  :diagnostics (:vector (:proof-check-kind :proof-check-kind-required
                                         :not-applicable)
                                        (:record :proof-run-provenance-missing :not-applicable))))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :check :not-applicable))))
   (fx "12.7g" '(:classification ("C" :proof :ran :supported :complete-with-assumptions
                                  :proved (:vector "P1") (:vector)))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof))
             (list (make-run "R-P1"))))
   (fx "12.7h" '(:classification ("C" :proof :ran :supported :complete-with-assumptions
                                  :proved (:vector "P1") (:vector)))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :check :human-check))))
   ;; -- §12.8: run exit/failure ile hüküm tutarlılığı
   (fx "12.8a" '((:signals reverse::test-run-verdict-mismatch)
                 (:evidence-id "T1" :run-id "R-T1" :verdict :supported :exit-code 1
                  :failure-code :tests-failed))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :exit-code 1 :failure-code :tests-failed))))
   (fx "12.8b" '((:signals reverse::test-run-verdict-mismatch)
                 (:evidence-id "T1" :run-id "R-T1" :verdict :supported :exit-code 0
                  :failure-code :tests-failed))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :exit-code 0 :failure-code :tests-failed))))
   (fx "12.8c" '((:signals reverse::test-run-verdict-mismatch)
                 (:evidence-id "T1" :run-id "R-T1" :verdict :contradicted :exit-code 0
                  :failure-code :not-applicable))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test :verdict :contradicted))
             (list (make-run "R-T1"))))
   (fx "12.8d" '((:signals reverse::test-run-verdict-mismatch)
                 (:evidence-id "T1" :run-id "R-T1" :verdict :contradicted :exit-code 1
                  :failure-code :not-applicable))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test :verdict :contradicted))
             (list (make-run "R-T1" :exit-code 1 :failure-code :not-applicable))))
   (fx "12.8e" '((:signals reverse::proof-run-verdict-mismatch)
                 (:evidence-id "P1" :run-id "R-P1" :verdict :supported :exit-code 1
                  :failure-code :tests-failed))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof))
             (list (make-run "R-P1" :exit-code 1 :failure-code :tests-failed))))
   (fx "12.8f" '((:signals reverse::proof-run-verdict-mismatch)
                 (:evidence-id "P1" :run-id "R-P1" :verdict :contradicted :exit-code 0
                  :failure-code :not-applicable))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :verdict :contradicted))
             (list (make-run "R-P1"))))
   (fx "12.8g" '(:classification ("C" :test :ran :supported :complete-with-assumptions
                                  :tested (:vector "T1") (:vector)))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1"))))
   (fx "12.8h" '(:classification ("C" :test :ran :contradicted :complete-with-assumptions
                                  :contradicted (:vector "T1") (:vector)))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test :verdict :contradicted))
             (list (make-run "R-T1" :exit-code 1 :failure-code :tests-failed))))
   (fx "12.8i" '(:classification ("C" :proof :ran :contradicted :complete-with-assumptions
                                  :contradicted (:vector "P1") (:vector)))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :verdict :contradicted))
             (list (make-run "R-P1" :exit-code 2 :failure-code :checker-failed))))
   ;; -- §12.16: öncelik vakaları (f build-report-model'dir, S4)
   (fx "12.16a" '((:signals reverse::global-id-collision) (:id "E1"))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1") (make-ev "E1"))))
   (fx "12.16b" '((:signals reverse::global-id-collision) (:id "C"))
     (inputs (make-claim) '() (list (make-run "C"))))
   (fx "12.16c" '((:signals reverse::invalid-evidence-record)
                  (:evidence-id "E2"
                   :diagnostics (:vector (:detail :missing-detail :not-applicable))))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :kind :test)
                   (make-ev "E2" :detail reverse::+missing+))
             (list (make-run "R-E1" :exit-code 1 :failure-code :tests-failed))))
   (fx "12.16d" '((:signals reverse::evidence-claim-mismatch)
                  (:evidence-id "E1" :claim-id "C" :evidence-claim-id "C-OTHER"))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :claim-id "C-OTHER"))))
   ;; B10 S2 (S-0028): geçerli `panel` claim kabul edilir; statement'ı eksik
   ;; `panel` claim yalnız exact `[missing-statement]` verir.
   (fx "12.16e1" '(:classification ("C" :claim-only :not-run :unresolved
                                    :complete-with-assumptions :hypothesis (:vector) (:vector)))
     (inputs (make-claim :review-mode :panel) '()))
   (fx "12.16e2" '((:signals reverse::invalid-claim-record)
                   (:diagnostics (:vector (:statement :missing-statement :not-applicable))))
     (inputs (make-claim :review-mode :panel :statement reverse::+missing+) '()))
   ;; B09 S2 (S-0026): SINGLE-RESIDUAL-DIAGNOSTIC — manual ve single aynı exact vektör
   (fx "12.16e3" '((:signals reverse::invalid-claim-record)
                   (:diagnostics (:vector (:statement :missing-statement :not-applicable))))
     (inputs (make-claim :statement reverse::+missing+) '()))
   (fx "12.16e4" '((:signals reverse::invalid-claim-record)
                   (:diagnostics (:vector (:statement :missing-statement :not-applicable))))
     (inputs (make-claim :review-mode :single :statement reverse::+missing+) '()))
   ;; -- §12.17: run kapısı
   (fx "12.17a" '((:signals reverse::invalid-verification-run-record)
                  (:evidence-id "T1" :run-id "R-T1"
                   :diagnostics (:vector (:seed :missing-seed :not-applicable)
                                         (:input-version :missing-input-version :not-applicable)
                                         (:configuration-id :missing-configuration-id
                                          :not-applicable))))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :seed reverse::+missing+
                                    :input-version reverse::+missing+
                                    :configuration-id reverse::+missing+))))
   (fx "12.17b" '((:signals reverse::invalid-verification-run-record)
                  (:evidence-id "T1" :run-id "R-T1"
                   :diagnostics (:vector (:exit-code :missing-exit-code :not-applicable))))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test :verdict :inconclusive))
             (list (make-run "R-T1" :exit-code reverse::+missing+))))
   (fx "12.17c" '((:signals reverse::incomplete-verification-run)
                  (:evidence-id "T1" :run-id "R-T1" :diagnostics (:vector)))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))))
   (fx "12.17d" '((:signals reverse::incomplete-verification-run)
                  (:evidence-id "T1" :run-id "R-T1"
                   :diagnostics (:vector (:exact-commit :malformed-exact-commit :not-applicable)
                                         (:platform :missing-platform :not-applicable))))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :exact-commit "XYZ" :platform reverse::+missing+))))
   (fx "12.17e" '((:signals reverse::malformed-verification-run-stamp)
                  (:evidence-id "T1" :run-id "R-T1"
                   :diagnostics (:vector (:exact-commit :malformed-exact-commit :not-applicable))))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :exact-commit "XYZ"))))
   ;; -- §12.18: kind seçimi
   (fx "12.18" '(:classification ("C" :test :ran :contradicted :complete-with-assumptions
                                  :contradicted (:vector "T" "P") (:vector)))
     (inputs (make-claim :evidence-ids '("T" "P"))
             (list (make-ev "T" :kind :test :verdict :contradicted)
                   (make-ev "P" :kind :proof))
             (list (make-run "R-T" :exit-code 1 :failure-code :tests-failed)
                   (make-run "R-P"))))
   ;; -- §12.23: eksik evidence-ids
   (fx "12.23" '((:signals reverse::invalid-claim-record)
                 (:diagnostics (:vector (:evidence-ids :missing-evidence-ids :not-applicable))))
     (inputs (make-claim :evidence-ids reverse::+missing+) '()))

   ;; -- Komşu kapı adımı önceliği (S-0008 kapsam 6.2)
   (fx "adj.1/2" '((:signals reverse::invalid-record-type) ())
     (values :not-a-claim (nils 4097) (vector)))
   (fx "adj.2/3" '((:signals reverse::size-limit-exceeded) (:collection :runs))
     (values (make-claim) (vector :not-a-record) (nils 4097)))
   (fx "adj.3/4" '((:signals reverse::invalid-record-type) ())
     (inputs (make-claim) (list (make-ev "E1") (make-ev "E1")) (list :not-a-run)))
   (fx "adj.4/5" '((:signals reverse::global-id-collision) (:id "E1"))
     (inputs (make-claim :statement reverse::+missing+ :evidence-ids '("E1"))
             (list (make-ev "E1") (make-ev "E1"))))
   (fx "adj.5/6" '((:signals reverse::invalid-claim-record)
                   (:diagnostics (:vector (:statement :missing-statement :not-applicable))))
     (inputs (make-claim :statement reverse::+missing+ :evidence-ids '("E9")) '()))
   (fx "adj.6/7" '((:signals reverse::unknown-evidence-reference) (:evidence-id "E2"))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :detail reverse::+missing+))))
   (fx "adj.7/8" '((:signals reverse::invalid-evidence-record)
                   (:evidence-id "E2"
                    :diagnostics (:vector (:detail :missing-detail :not-applicable))))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :kind :test)
                   (make-ev "E2" :detail reverse::+missing+))))
   (fx "adj.8/9" '((:signals reverse::incomplete-verification-run)
                   (:evidence-id "E2" :run-id "R-E2" :diagnostics (:vector)))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :kind :test) (make-ev "E2" :kind :test))
             (list (make-run "R-E1" :exit-code 1 :failure-code :tests-failed))))
   (fx "adj.9/10" '((:signals reverse::test-run-verdict-mismatch)
                    (:evidence-id "T1" :run-id "R-T1" :verdict :supported :exit-code 1
                     :failure-code :tests-failed))
     (inputs (make-claim :assumptions :not-applicable :evidence-ids '("P1" "T1"))
             (list (make-ev "P1" :kind :proof :check :human-check)
                   (make-ev "T1" :kind :test))
             (list (make-run "R-T1" :exit-code 1 :failure-code :tests-failed))))
   (fx "adj.6-input-major" '((:signals reverse::unknown-evidence-reference)
                             (:evidence-id "E2"))
     (inputs (make-claim :evidence-ids '("E2" "E1"))
             (list (make-ev "E1" :claim-id "C-OTHER"))))
   (fx "adj.8-input-major" '((:signals reverse::invalid-verification-run-record)
                             (:evidence-id "E1" :run-id "R-E1"
                              :diagnostics (:vector (:seed :missing-seed :not-applicable))))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E1" :kind :test) (make-ev "E2" :kind :test))
             (list (make-run "R-E1" :seed reverse::+missing+))))

   ;; -- S-0008-A1 F2: adım-içi öncelik
   (fx "f2.step2" '((:signals reverse::size-limit-exceeded) (:collection :evidence))
     (values (make-claim) (nils 4097) (nils 4097)))
   (fx "f2.step4a" '((:signals reverse::global-id-collision) (:id "Y"))
     (inputs (make-claim)
             (list (make-ev "X") (make-ev "Y") (make-ev "Y") (make-ev "X"))))
   (fx "f2.step4b" '((:signals reverse::global-id-collision) (:id "E1"))
     (inputs (make-claim) (list (make-ev "E1") (make-ev "E1")) (list (make-run "C"))))
   (fixture "f2.step7"
            (lambda ()
              (multiple-value-bind (e1 e2) (f2-step7-records)
                (inputs (make-claim :evidence-ids '("E1" "E2")) (list e2 e1))))
            (f2-step7-expectation))
   (fx "f2.step9" '((:signals reverse::test-run-verdict-mismatch)
                    (:evidence-id "E1" :run-id "R1" :verdict :supported :exit-code 1
                     :failure-code :tests-failed))
     (inputs (make-claim :evidence-ids '("E1" "E2"))
             (list (make-ev "E2" :kind :proof :verdict :contradicted :run-id "R2")
                   (make-ev "E1" :kind :test :run-id "R1"))
             (list (make-run "R2" :exit-code 0 :failure-code :not-applicable)
                   (make-run "R1" :exit-code 1 :failure-code :tests-failed))))
   (fx "f2.step10" '((:signals reverse::proof-context-mismatch)
                     (:evidence-id "E1" :context-state :complete-not-applicable))
     (inputs (make-claim :assumptions :not-applicable :evidence-ids '("E1" "E2"))
             (list (make-ev "E2" :kind :proof :check :human-check)
                   (make-ev "E1" :kind :proof :check :human-check))))

   ;; -- P-0009 O-1: sıfırdan farklı exit'li inconclusive
   (fx "o1.a" '(:classification ("C" :test :ran :inconclusive :complete-with-assumptions
                                 :inconclusive (:vector "T1") (:vector)))
     (inputs (make-claim :evidence-ids '("T1"))
             (list (make-ev "T1" :kind :test :verdict :inconclusive))
             (list (make-run "R-T1" :exit-code 1 :failure-code :tests-failed))))
   (fx "o1.b" '(:classification ("C" :proof :ran :inconclusive :complete-with-assumptions
                                 :inconclusive (:vector "P1") (:vector)))
     (inputs (make-claim :evidence-ids '("P1"))
             (list (make-ev "P1" :kind :proof :verdict :inconclusive))
             (list (make-run "R-P1" :exit-code 1 :failure-code :tests-failed))))

   ;; -- Bağsız kayıtlar yalnız adım 1, 3 ve 4'ü etkiler (S-0008 kapsam 6.3)
   (fx "unbound.invalid-evidence" '(:classification ("C" :observation :ran :supported
                                                     :complete-with-assumptions :observed
                                                     (:vector "E1") (:vector)))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "U1" :detail reverse::+missing+) (make-ev "E1"))))
   (fx "unbound.other-claim" '(:classification ("C" :observation :ran :supported
                                                :complete-with-assumptions :observed
                                                (:vector "E1") (:vector)))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1") (make-ev "U1" :claim-id "C-OTHER"))))
   (fx "unbound.invalid-run" '(:classification ("C" :observation :ran :supported
                                                :complete-with-assumptions :observed
                                                (:vector "E1") (:vector)))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1"))
             (list (make-run "R9" :seed reverse::+missing+ :exact-commit "XYZ"))))
   (fx "unbound.invalid-ids" '(:classification ("C" :observation :ran :supported
                                                :complete-with-assumptions :observed
                                                (:vector "E1") (:vector)))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1") (make-ev "") (make-ev ""))
             (list (make-run reverse::+missing+) (make-run reverse::+missing+))))
   (fx "unbound.collision" '((:signals reverse::global-id-collision) (:id "E1"))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1") (make-ev "E1" :claim-id "C-OTHER"))))
   (fx "unbound.run-collision" '((:signals reverse::global-id-collision) (:id "E1"))
     (inputs (make-claim :evidence-ids '("E1"))
             (list (make-ev "E1"))
             (list (make-run "E1"))))
   (fx "unbound.non-record" '((:signals reverse::invalid-record-type) ())
     (inputs (make-claim :evidence-ids '("E1")) (list (make-ev "E1") 42)))

   ;; -- Adım 1 ve CL `vector` yorumu
   (fx "step1.claim-type" '((:signals reverse::invalid-record-type) ())
     (values (make-ev "E1") (vector) (vector)))
   (fx "step1.evidence-list" '((:signals reverse::invalid-record-type) ())
     (values (make-claim) (list) (vector)))
   (fx "step1.runs-list" '((:signals reverse::invalid-record-type) ())
     (values (make-claim) (vector) (list)))
   (fx "step1.fill-pointer-vector" '(:classification ("C" :observation :ran :supported
                                                      :complete-with-assumptions :observed
                                                      (:vector "E1") (:vector)))
     (values (make-claim :evidence-ids '("E1"))
             (make-array 1 :adjustable t :fill-pointer 1 :initial-element (make-ev "E1"))
             (make-array 0 :adjustable t :fill-pointer 0)))))

(defun group-mismatches (prefix expected-count)
  (let ((fixtures (fixtures-named prefix (all-fixtures))))
    (values (= (length fixtures) expected-count)
            (fixture-mismatches #'production-producer fixtures))))

;;; ---------------------------------------------------------------------------
;;; Fixture testleri

(deftest contract-section-12-fixtures
  (multiple-value-bind (count-ok mismatches) (group-mismatches "12." 42)
    (ok count-ok)
    (ok (null mismatches))))

(deftest adjacent-gate-step-precedence
  (multiple-value-bind (count-ok mismatches) (group-mismatches "adj." 11)
    (ok count-ok)
    (ok (null mismatches))))

(deftest within-step-precedence-f2
  (multiple-value-bind (e1 e2) (f2-step7-records)
    (let ((d1 (normalize-value (nth-value 1 (reverse:validate-evidence-record e1))))
          (d2 (normalize-value (nth-value 1 (reverse:validate-evidence-record e2)))))
      ;; A1 F2.4 önkoşulu: iki tanı vektörü boş değildir ve farklıdır.
      (ok (and (rest d1) (rest d2)))
      (ok (not (equal d1 d2)))))
  (multiple-value-bind (count-ok mismatches) (group-mismatches "f2." 6)
    (ok count-ok)
    (ok (null mismatches))))

(deftest nonzero-exit-inconclusive-o1
  (multiple-value-bind (count-ok mismatches) (group-mismatches "o1." 2)
    (ok count-ok)
    (ok (null mismatches))))

(deftest unbound-records-affect-only-steps-1-3-4
  (multiple-value-bind (count-ok mismatches) (group-mismatches "unbound." 7)
    (ok count-ok)
    (ok (null mismatches))))

(deftest argument-types-and-vector-interpretation
  (multiple-value-bind (count-ok mismatches) (group-mismatches "step1." 4)
    (ok count-ok)
    (ok (null mismatches))))

;;; ---------------------------------------------------------------------------
;;; B09 S2 (S-0026): SINGLE pozitif ve all-input invariance

(defun with-review-mode (record from to)
  "RECORD claim/evidence/report-header kaydıysa ve `review-mode`'u FROM ise
yalnız bu alanı TO olan yeni kayıt; aksi halde RECORD'un kendisi."
  (let ((constructor (typecase record
                       (reverse::claim-record #'reverse::make-claim-record)
                       (reverse::evidence-record #'reverse::make-evidence-record)
                       (reverse::report-header #'reverse::make-report-header))))
    (if (and constructor (eq (slot-value record 'reverse::review-mode) from))
        (apply constructor
               (loop for slot in (sb-mop:class-slots (class-of record))
                     for name = (sb-mop:slot-definition-name slot)
                     nconc (list (intern (symbol-name name) :keyword)
                                 (if (eq name 'reverse::review-mode)
                                     to
                                     (slot-value record name)))))
        record)))

(defun single-variant (claim evidence)
  "CLAIM'in ve EVIDENCE vektöründeki `manual` kayıtların `single` biçimi; vektör
yerinde güncellenir. İkinci değer değişen kayıt sayısıdır."
  (mode-variant claim evidence :single))

(defun mode-variant (claim evidence mode)
  "CLAIM'in ve EVIDENCE vektöründeki `manual` kayıtların MODE biçimi; vektör
yerinde güncellenir. İkinci değer değişen kayıt sayısıdır."
  (let ((count 0))
    (flet ((swap (record)
             (let ((new (with-review-mode record :manual mode)))
               (unless (eq new record) (incf count))
               new)))
      (let ((variant (swap claim)))
        (when (vectorp evidence)
          (dotimes (index (length evidence))
            (setf (aref evidence index) (swap (aref evidence index)))))
        (values variant count)))))

(defun production-outcome (claim evidence runs)
  (multiple-value-call #'normalize-outcome
    (capture #'production-producer claim evidence runs)))

(deftest single-claim-classifies-like-manual
  ;; Yalnız claim modu değişir; bağlı evidence `manual` kalır.
  (let ((rows
          (list (lambda (mode)
                  (inputs (make-claim :review-mode mode :evidence-ids '("E1"))
                          (list (make-ev "E1"))))
                (lambda (mode)
                  (inputs (make-claim :review-mode mode :evidence-ids '("T1"))
                          (list (make-ev "T1" :kind :test))
                          (list (make-run "R-T1"))))
                (lambda (mode)
                  (inputs (make-claim :review-mode mode :source-kind :model
                                      :evidence-ids '("M1"))
                          (list (make-ev "M1" :kind :model-assessment
                                              :verdict :inconclusive :stance :supports)))))))
    (dolist (row rows)
      (let ((manual (multiple-value-call #'production-outcome (funcall row :manual)))
            (single (multiple-value-call #'production-outcome (funcall row :single))))
        (ok (eq (first manual) :classification))
        (ok (equal manual single))))))

(deftest single-mode-classification-invariance
  ;; S-0025-A1 F2: bütün fixture girdilerinde manual → single değişimi
  ;; classification, condition türü ve payload'unu değiştirmez.
  (let ((changed 0) (mismatches '()))
    (loop for (name thunk) in (all-fixtures)
          do (let ((baseline (multiple-value-call #'production-outcome (funcall thunk))))
               (multiple-value-bind (claim evidence runs) (funcall thunk)
                 (multiple-value-bind (variant count) (single-variant claim evidence)
                   (when (plusp count) (incf changed))
                   (unless (equal baseline (production-outcome variant evidence runs))
                     (push name mismatches))))))
    (ok (= changed 68))
    (ok (null mismatches))))

(deftest panel-mode-classification-invariance
  ;; B10 S2 (S-0028), MANUAL §2.1.2: bütün fixture girdilerinde manual → panel
  ;; değişimi classification, condition türü ve payload'unu değiştirmez.
  (let ((changed 0) (mismatches '()))
    (loop for (name thunk) in (all-fixtures)
          do (let ((baseline (multiple-value-call #'production-outcome (funcall thunk))))
               (multiple-value-bind (claim evidence runs) (funcall thunk)
                 (multiple-value-bind (variant count) (mode-variant claim evidence :panel)
                   (when (plusp count) (incf changed))
                   (unless (equal baseline (production-outcome variant evidence runs))
                     (push name mismatches))))))
    (ok (= changed 68))
    (ok (null mismatches))))

(deftest outputs-are-fresh-across-calls
  (flet ((call ()
           (multiple-value-bind (claim evidence runs)
               (inputs (make-claim :evidence-ids '("E1")) (list (make-ev "E1")))
             (reverse:classify-claim claim evidence runs))))
    (let ((first (call)) (second (call)))
      (ok (not (eq (reverse::classification-record-claim-id first)
                   (reverse::classification-record-claim-id second))))
      (ok (not (eq (reverse::classification-record-used-evidence-ids first)
                   (reverse::classification-record-used-evidence-ids second))))
      (ok (not (eq (reverse::classification-record-diagnostics first)
                   (reverse::classification-record-diagnostics second)))))))

(deftest case-checker-detects-mutation-and-sharing
  ;; Ortak checker'ın kendi dişi: girdi mutasyonu, kimlik değişimi ve girdiyle
  ;; paylaşılan çıktı ayrı ayrı yakalanır; production temizdir.
  (let ((fixtures (fixtures-named "12.6c" (all-fixtures))))
    (flet ((kinds (producer)
             (mapcar #'first (fixture-mismatches producer fixtures))))
      (ok (= (length fixtures) 1))
      (ok (null (kinds #'production-producer)))
      (ok (member :input-mutated
                  (kinds (lambda (claim evidence runs)
                           (let ((scope (reverse::claim-record-scope claim)))
                             (setf (char scope 0) (char-upcase (char scope 0))))
                           (reverse:classify-claim claim evidence runs)))))
      (ok (member :input-identity-changed
                  (kinds (lambda (claim evidence runs)
                           (rotatef (aref evidence 0) (aref evidence 1))
                           (reverse:classify-claim claim evidence runs)))))
      (ok (equal '(:output-shares-input)
                 (kinds (lambda (claim evidence runs)
                          (let ((result (reverse:classify-claim claim evidence runs)))
                            (reverse::make-classification-record
                             :claim-id (reverse::classification-record-claim-id result)
                             :kind-state (reverse::classification-record-kind-state result)
                             :execution-state
                             (reverse::classification-record-execution-state result)
                             :verdict-state (reverse::classification-record-verdict-state result)
                             :context-state (reverse::classification-record-context-state result)
                             :display-label (reverse::classification-record-display-label result)
                             :used-evidence-ids (reverse::claim-record-evidence-ids claim)
                             :diagnostics (make-array 0))))))))))

(deftest classification-domain-sets-match-contract
  ;; S-0018 §3.5.1: contract §3.5'in dört state satırının ikinci hücresi ve
  ;; §5.3 Etiket sütunu, checker'ın literal kümelerine eşittir.
  (let ((lines (reverse/tests/s2::read-lines
                (reverse/tests/s2::repo-file "contracts/MANUAL-CORE.md")))
        (section nil)
        (states '())
        (label-tokens '()))
    (flet ((cells (line)
             (butlast (rest (uiop:split-string line :separator "|"))))
           (keywords (tokens)
             (mapcar (lambda (token) (intern (string-upcase token) :keyword)) tokens)))
      (dolist (line lines)
        (cond ((uiop:string-prefix-p "### " line)
               (setf section (cond ((string= line "### 3.5 `classification-record`") :s35)
                                   ((string= line "### 5.3 Etiket tablosu") :s53))))
              ((and (eq section :s35) (uiop:string-prefix-p "| `" line))
               (let ((field (first (reverse/tests/s2::backtick-tokens
                                    (first (cells line))))))
                 (when (member field '("kind-state" "execution-state" "verdict-state"
                                       "context-state")
                               :test #'string=)
                   (push (cons (intern (string-upcase field) :keyword)
                               (keywords (reverse/tests/s2::backtick-tokens
                                          (second (cells line)))))
                         states))))
              ((and (eq section :s53) (uiop:string-prefix-p "|" line))
               (let ((tokens (reverse/tests/s2::backtick-tokens
                              (car (last (cells line))))))
                 (when (= (length tokens) 1)
                   (pushnew (first tokens) label-tokens :test #'string=))))))
      (let ((contract (append (nreverse states)
                              (list (cons :display-label (keywords (reverse label-tokens)))))))
        (ok (equal (mapcar (lambda (entry) (length (rest entry))) contract)
                   '(5 2 4 4 7)))
        (ok (equal contract *classification-domain-sets*))))))

(deftest classification-domain-checker-detects-out-of-domain
  ;; S-0018 §3.5.2: test-tarafı alan checker'ı geçerli kaydı ve production
  ;; çıktısını kabul eder; her tek-kusurlu kaydı exact alanıyla bildirir.
  (flet ((record (&rest overrides)
           (apply #'reverse::make-classification-record
                  (append overrides
                          (list :claim-id "C1" :kind-state :test :execution-state :ran
                                :verdict-state :supported
                                :context-state :complete-not-applicable
                                :display-label :tested :used-evidence-ids #("E1")
                                :diagnostics #())))))
    (ok (null (classification-domain-problems (record))))
    (let ((fixtures (fixtures-named "12.6c" (all-fixtures))))
      (ok (= (length fixtures) 1))
      (multiple-value-bind (claim evidence runs) (funcall (second (first fixtures)))
        (ok (null (classification-domain-problems
                   (reverse:classify-claim claim evidence runs))))))
    (let ((ids (make-array 4096)))
      (dotimes (index (length ids))
        (setf (aref ids index)
              (concatenate 'string (format nil "~8,'0D" index)
                           (make-string 248 :initial-element #\x))))
      (dolist (case (list (list (record :claim-id "") '(:claim-id))
                          (list (record :claim-id (make-string 257 :initial-element #\c))
                                '(:claim-id))
                          (list (record :kind-state :bad) '(:kind-state))
                          (list (record :execution-state :bad) '(:execution-state))
                          (list (record :verdict-state :bad) '(:verdict-state))
                          (list (record :context-state :bad) '(:context-state))
                          (list (record :display-label :bad) '(:display-label))
                          (list (record :used-evidence-ids #(42)) '(:used-evidence-ids))
                          (list (record :used-evidence-ids #("E1" "E1"))
                                '(:used-evidence-ids))
                          (list (record :used-evidence-ids (list "E1"))
                                '(:used-evidence-ids))
                          (list (record :claim-id (make-string 256 :initial-element #\c)
                                        :used-evidence-ids ids)
                                '(:record))
                          (list (reverse::make-classification-record)
                                '(:claim-id :kind-state :execution-state :verdict-state
                                  :context-state :display-label :used-evidence-ids))))
        (ok (equal (classification-domain-problems (first case)) (second case)))))))

;;; ---------------------------------------------------------------------------
;;; Condition kapsam kapısı (S-0008 kapsam 6.5)

(defparameter +s3-condition-names+
  '("invalid-record-type" "size-limit-exceeded" "global-id-collision"
    "invalid-claim-record" "unknown-evidence-reference"
    "evidence-claim-mismatch" "invalid-evidence-record" "incomplete-verification-run"
    "malformed-verification-run-stamp" "invalid-verification-run-record"
    "test-run-verdict-mismatch" "proof-run-verdict-mismatch" "proof-context-mismatch")
  "Girdiyle tetiklenebilen 13 `classify-claim` condition'ı (S-0008 olgu 4;
B10 S2/S-0028 `unsupported-review-mode`u emekli eder).")

(defun line-prefix-p (prefix line)
  (and (>= (length line) (length prefix)) (string= prefix line :end2 (length prefix))))

(defun contract-classify-condition-names ()
  "(values 13-ad kesişim-ham): §7.2 Condition paragrafı ∩ §4.3 tablo adları,
`invalid-display-label-tuple` çıkarılmış ve çıkarılmamış."
  (let* ((lines (coerce (reverse/tests/s2::read-lines
                         (reverse/tests/s2::repo-file "contracts/MANUAL-CORE.md"))
                        'vector))
         (s72 (position "### 7.2 `classify-claim`" lines :test #'string=))
         (start (position-if (lambda (line) (line-prefix-p "- **Condition:**" line))
                             lines :start s72))
         (end (position-if (lambda (line) (line-prefix-p "- **Davranış:**" line))
                           lines :start start))
         (paragraph (loop for index from start below end
                          append (reverse/tests/s2::backtick-tokens (aref lines index))))
         (s43 (position "### 4.3 Sinyalli condition türleri" lines :test #'string=))
         (s5 (position-if (lambda (line) (line-prefix-p "## 5." line)) lines :start s43))
         (table (loop for index from s43 below s5
                      for line = (aref lines index)
                      when (line-prefix-p "| `" line)
                        collect (first (reverse/tests/s2::backtick-tokens line))))
         (raw (remove-duplicates
               (remove-if-not (lambda (token) (member token table :test #'string=))
                              paragraph)
               :test #'string= :from-end t)))
    (values (remove "invalid-display-label-tuple" raw :test #'string=) raw)))

(defun signals-pair-names (tree package)
  "TREE içindeki iki elemanlı `(:signals <sembol>)` listelerinden, sembolün
paketi PACKAGE olanların adları."
  (let ((names '()))
    (labels ((walk (node)
               (when (consp node)
                 (when (and (eq (first node) :signals)
                            (consp (rest node))
                            (null (cddr node))
                            (symbolp (second node))
                            (eq (symbol-package (second node)) package))
                   (pushnew (symbol-name (second node)) names :test #'string=))
                 (loop for cell = node then (cdr cell)
                       while (consp cell)
                       do (walk (car cell))))))
      (walk tree))
    names))

(defun signals-gate-missing (names text package)
  "NAMES içinden TEXT'in yapısal `(:signals …)` verisinde PACKAGE sembolü
olarak geçmeyenler."
  (let ((present (signals-pair-names (reverse/tests/s2::read-source-forms text) package)))
    (remove-if (lambda (name) (member (string-upcase name) present :test #'string=))
               names)))

(defun synthetic-signals-source (&optional with-exact-pair)
  "String literal, yorum, yanlış paketli çıplak sembol, üç elemanlı liste ve
yanlış anahtar; WITH-EXACT-PAIR doğruysa exact çift eklenir."
  (concatenate 'string
               "(in-package #:reverse/tests/s3)
(list \"(:signals reverse/tests/s3-zz::zz-probe)\"
      '(:signals zz-probe)
      '(:signals reverse/tests/s3-zz::zz-probe :extra)
      '(:signal reverse/tests/s3-zz::zz-probe))
; (:signals reverse/tests/s3-zz::zz-probe)
"
               (if with-exact-pair "'(:signals reverse/tests/s3-zz::zz-probe)" "")))

(deftest contract-condition-names-are-exact-13
  (multiple-value-bind (names raw) (contract-classify-condition-names)
    (ok (= (length raw) 14))
    (ok (member "invalid-display-label-tuple" raw :test #'string=))
    (ok (= (length names) 13))
    (ok (null (set-exclusive-or names +s3-condition-names+ :test #'string=)))))

(deftest condition-coverage-gate
  (let ((missing (signals-gate-missing
                  (contract-classify-condition-names)
                  (uiop:read-file-string (reverse/tests/s2::repo-file "tests/s3-classify.lisp"))
                  (find-package "REVERSE"))))
    (ok (null missing))))

(deftest condition-coverage-gate-synthetic
  (let ((package (find-package "REVERSE/TESTS/S3-ZZ")))
    (ok (equal (signals-gate-missing '("zz-probe") (synthetic-signals-source) package)
               '("zz-probe")))
    (ok (null (signals-gate-missing '("zz-probe") (synthetic-signals-source t) package)))))

(deftest condition-classes-are-private-read-only-contract-errors
  (dolist (name +s3-condition-names+)
    (multiple-value-bind (symbol status) (find-symbol (string-upcase name) "REVERSE")
      (ok (eq status :internal))
      (ok (subtypep symbol 'reverse::manual-contract-error))
      (dolist (slot (sb-mop:class-direct-slots (find-class symbol)))
        (ok (= (length (sb-mop:slot-definition-readers slot)) 1))
        (ok (null (sb-mop:slot-definition-writers slot)))))))

;;; ---------------------------------------------------------------------------
;;; Diş çiftleri (aynı checker, farklı producer)

(in-package #:reverse/tests/s3-proof-context-bypass-red)
(deftest proof-context-bypass-red-001
  (let ((fixtures (reverse/tests/s3:fixtures-expecting
                   'reverse::proof-context-mismatch (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 2))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:proof-context-bypass-producer fixtures)))))

(in-package #:reverse/tests/s3-proof-context-bypass-green)
(deftest proof-context-bypass-green-001
  (let ((fixtures (reverse/tests/s3:fixtures-expecting
                   'reverse::proof-context-mismatch (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 2))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:production-producer fixtures)))))

(in-package #:reverse/tests/s3-run-verdict-mismatch-red)
(deftest run-verdict-mismatch-red-001
  (let ((fixtures (reverse/tests/s3:fixtures-named "12.8" (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 9))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:run-verdict-mismatch-producer fixtures)))))

(in-package #:reverse/tests/s3-run-verdict-mismatch-green)
(deftest run-verdict-mismatch-green-001
  (let ((fixtures (reverse/tests/s3:fixtures-named "12.8" (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 9))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:production-producer fixtures)))))

(in-package #:reverse/tests/s3-run-record-gate-red)
(deftest run-record-gate-red-001
  (let ((fixtures (reverse/tests/s3:fixtures-named "12.17a" (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 1))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:run-record-gate-producer fixtures)))))

(in-package #:reverse/tests/s3-run-record-gate-green)
(deftest run-record-gate-green-001
  (let ((fixtures (reverse/tests/s3:fixtures-named "12.17a" (reverse/tests/s3:all-fixtures))))
    (ok (= (length fixtures) 1))
    (ok (null (reverse/tests/s3:fixture-mismatches
               #'reverse/tests/s3:production-producer fixtures)))))
