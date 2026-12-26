;;;; tests/tool-evidence/context.lisp - T05 K2 shallow shape, T06 K3 field
;;;; grammar with the TE-LISP runtime teeth and T07 K4/K5 run binding and
;;;; adapter authority (S-0036 7.2-7.5).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(defun %run-case-specs (specs)
  (dolist (spec specs)
    (let ((descriptor (spec-descriptor spec)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor)))))

(deftest context-shape-k2-cases
  (%run-case-specs (reverse/tool-evidence-tests::k2-specs))
  (note-acceptance :T05 'context-shape-k2-cases))

(deftest context-domain-k3-cases
  (%run-case-specs (reverse/tool-evidence-tests::k3-specs))
  (note-acceptance :T06 'context-domain-k3-cases))

(deftest run-binding-and-adapter-authority
  (%run-case-specs (reverse/tool-evidence-tests::k45-specs))
  (note-acceptance :T07 'run-binding-and-adapter-authority))
