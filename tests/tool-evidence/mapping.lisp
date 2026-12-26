;;;; tests/tool-evidence/mapping.lisp - T08 binutils K6 and detail and T09
;;;; core reachability of every GREEN case (S-0036 7.6 and 7.7).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(deftest binutils-k6-and-detail
  (%run-case-specs (reverse/tool-evidence-tests::k6-specs))
  (note-acceptance :T08 'binutils-k6-and-detail))

(deftest core-reachability-section-7
  (let ((specs (green-specs)))
    (ok (= (length specs) 17) "T09 seventeen GREEN cases")
    (dolist (spec specs)
      (let ((descriptor (core-descriptor spec)))
        (ok (string= descriptor "none") (case-label (spec-id spec) descriptor)))))
  (note-acceptance :T09 'core-reachability-section-7))
