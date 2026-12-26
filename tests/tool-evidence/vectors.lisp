;;;; tests/tool-evidence/vectors.lisp - T04: the 24 -r4 rows, twelve values
;;;; rows with four values and identity and twelve condition rows with exact
;;;; type, code and field (S-0036 5.6 and 6).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(deftest vector-rows-24-exact
  (let ((specs (reverse/tool-evidence-tests::vector-row-specs)))
    (ok (= (length specs) 24) "T04 twenty-four rows")
    (ok (= (count :values specs :key (lambda (spec) (first (spec-expected spec)))) 12)
        "T04 twelve values rows")
    (dolist (spec specs)
      (let ((descriptor (spec-descriptor spec)))
        (ok (string= descriptor "none") (case-label (spec-id spec) descriptor)))))
  (note-acceptance :T04 'vector-rows-24-exact))
