;;;; tests/binutils/goldens.lisp - T12: the four S1/S2 goldens (S-0034 6).

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(deftest goldens-four-exact
  (ok (= (length (golden-vectors)) 4) "T12 inventory")
  (dolist (spec (golden-case-specs))
    (let ((descriptor (spec-descriptor spec :T12)))
      (ok (string= descriptor "none") (case-label (spec-id spec) descriptor))))
  ;; The C11/C12 totals are facts of the oracle goldens; production
  ;; equality with them is carried by the four CASE assertions above.
  (let ((functions 0) (n1 0) (c11-pass 0) (c12-matched 0) (c12-total 0))
    (dolist (entry (golden-vectors))
      (let* ((envelope (realize (getf entry :expected-envelope)))
             (checks (getf envelope :checks)))
        (incf functions (length (getf envelope :functions)))
        (incf n1 (count-if (lambda (row) (eq (getf row :gcc-s-n1-p) t))
                           (getf envelope :functions)))
        (when (eq (getf (svref checks 10) :status) :pass) (incf c11-pass))
        (incf c12-matched (getf (svref checks 11) :matched))
        (incf c12-total (getf (svref checks 11) :total))))
    (ok (and (= functions 13) (= n1 13) (= c11-pass 4)) "T12 oracle C11 13/13")
    (ok (and (= c12-matched 0) (= c12-total 13)) "T12 oracle C12 0/13"))
  (note-acceptance :T12 'goldens-four-exact))
