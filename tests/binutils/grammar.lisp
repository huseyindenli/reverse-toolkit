;;;; tests/binutils/grammar.lisp - T07: 56 S2 grammar vectors under the
;;;; S-0034 7.6 embedding rule and the owner G01-G03 cases.

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(deftest grammar-56-vectors-and-g-cases
  (ok (and (= (length (grammar-vectors)) 56)
           (= (count "positive" (grammar-vectors)
                     :key (lambda (entry) (getf entry :polarity)) :test #'string=)
              28)
           (= (count "negative" (grammar-vectors)
                     :key (lambda (entry) (getf entry :polarity)) :test #'string=)
              28))
      "T07 inventory 28 + 28")
  (ok (= (length (owner-case-specs "G")) 3) "T07 G inventory")
  (dolist (spec (append (grammar-case-specs) (owner-case-specs "G")))
    (let ((descriptor (spec-descriptor spec :T07)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  (note-acceptance :T07 'grammar-56-vectors-and-g-cases))
