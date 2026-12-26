(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(defun %check-envelope-range (first last)
  (loop for index from first to last
        for id = (intern (format nil "E~2,'0D" index) "KEYWORD")
        do (ok (case-equal-p id) (string id))))

(deftest envelopes-e01-through-e12-exact
  (%check-envelope-range 1 12)
  (note-acceptance :T07 'envelopes-e01-through-e12-exact))
(deftest envelopes-e13-through-e15-exact
  (%check-envelope-range 13 15)
  (note-acceptance :T08 'envelopes-e13-through-e15-exact))
(deftest envelopes-e16-through-e20-exact
  (%check-envelope-range 16 20)
  (note-acceptance :T09 'envelopes-e16-through-e20-exact))
(deftest envelopes-e21-through-e30-exact
  (%check-envelope-range 21 30)
  (note-acceptance :T10 'envelopes-e21-through-e30-exact))
(deftest envelopes-e31-through-e34-exact
  (%check-envelope-range 31 34)
  (note-acceptance :T11 'envelopes-e31-through-e34-exact))
