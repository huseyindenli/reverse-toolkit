(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(deftest golden-correctness-1-exact
  (ok (case-equal-p :G1) "G1")
  (note-acceptance :T13 'golden-correctness-1-exact))

(deftest golden-measurement-1-exact
  (ok (case-equal-p :G2) "G2")
  (note-acceptance :T14 'golden-measurement-1-exact))

(deftest all-mutable-output-objects-are-unique
  (multiple-value-bind (actual expected input arguments) (run-contract-case :E01)
    (declare (ignore expected))
    (ok (null (output-sharing-violations (second actual) input arguments))
        "T16 graph"))
  (multiple-value-bind (first expected input arguments) (run-contract-case :E02)
    (declare (ignore expected))
    (multiple-value-bind (second) (run-contract-case :E02)
      (ok (null (output-sharing-violations (second first) input arguments
                                           (second second)))
          "T16 calls")))
  (note-acceptance :T16 'all-mutable-output-objects-are-unique))

(deftest returned-object-mutation-is-isolated
  (multiple-value-bind (first expected) (run-contract-case :E01)
    (let* ((envelope (second first))
           (format (getf envelope :format))
           (page-vector (getf envelope :pages)))
      (setf (char format 0) #\X)
      (setf (aref page-vector 0) :mutated)
      (multiple-value-bind (second) (run-contract-case :E01)
        (ok (equalp (second second) expected) "T17 next call"))))
  (note-acceptance :T17 'returned-object-mutation-is-isolated))
