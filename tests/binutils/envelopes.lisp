;;;; tests/binutils/envelopes.lisp - T08 check vectors, T09 corrective probes
;;;; and T10 owner structural O-cases (S-0034 6 and 7.4).

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(deftest check-vectors-17-envelopes-exact
  (ok (= (length (check-vectors)) 17) "T08 inventory")
  (dolist (spec (check-case-specs))
    (let ((descriptor (spec-descriptor spec :T08)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T08 'check-vectors-17-envelopes-exact))

(deftest corrective-probes-p1-p8-envelopes-exact
  (ok (= (length (probe-vectors)) 8) "T09 inventory")
  (dolist (spec (probe-case-specs))
    (let ((descriptor (spec-descriptor spec :T09)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T09 'corrective-probes-p1-p8-envelopes-exact))

(deftest owner-structural-o-cases-exact
  (ok (= (length (owner-case-specs "O")) 5) "T10 inventory")
  (dolist (spec (owner-case-specs "O"))
    (let ((descriptor (spec-descriptor spec :T10)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T10 'owner-structural-o-cases-exact))
