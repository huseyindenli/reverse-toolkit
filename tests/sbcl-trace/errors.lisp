(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(deftest x-y-c-errors-and-priority-exact
  (dolist (id (append (loop for index from 1 to 30
                            collect (intern (format nil "X~2,'0D" index) "KEYWORD"))
                      '(:Y01 :Y02 :Y03 :Y04 :Y05 :Y06)
                      (loop for index from 1 to 11
                            collect (intern (format nil "C~D" index) "KEYWORD"))))
    (ok (case-equal-p id) (string id)))
  (note-acceptance :T03 'x-y-c-errors-and-priority-exact))

(deftest provenance-v-cases-exact
  (dolist (id '(:V01 :V02 :V03 :V04 :V05))
    (ok (case-equal-p id) (string id)))
  (note-acceptance :T04 'provenance-v-cases-exact))
