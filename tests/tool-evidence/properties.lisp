;;;; tests/tool-evidence/properties.lisp - T10 input and context invariance,
;;;; T11 unique mutable outputs, T12 mutation isolation and T13 the
;;;; authoritative envelope (S-0036 5.3, 5.6 and 6).

(in-package "REVERSE/TOOL-EVIDENCE-TESTS/ACCEPTANCE")

(defun %all-case-specs ()
  "Every T04-T08 case."
  (append (reverse/tool-evidence-tests::vector-row-specs)
          (reverse/tool-evidence-tests::k2-specs)
          (reverse/tool-evidence-tests::k3-specs)
          (reverse/tool-evidence-tests::k45-specs)
          (reverse/tool-evidence-tests::k6-specs)))

(defun %run-property (specs descriptor-function)
  (dolist (spec specs)
    (let ((descriptor (funcall descriptor-function spec)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor)))))

(deftest inputs-and-context-unchanged
  (%run-property (%all-case-specs) #'input-descriptor)
  (note-acceptance :T10 'inputs-and-context-unchanged))

(deftest all-mutable-output-objects-are-unique
  (%run-property (green-specs) #'uniqueness-descriptor)
  (note-acceptance :T11 'all-mutable-output-objects-are-unique))

(deftest returned-object-mutation-is-isolated
  (%run-property (green-specs) #'mutation-descriptor)
  (note-acceptance :T12 'returned-object-mutation-is-isolated))

(deftest envelope-is-authoritative-adapter-return
  (%run-property (green-specs) #'authority-descriptor)
  (note-acceptance :T13 'envelope-is-authoritative-adapter-return))
