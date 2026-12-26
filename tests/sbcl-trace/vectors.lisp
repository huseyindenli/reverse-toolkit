(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(defparameter +p0+
  '(:run-id "s2-example" :profile :correctness
    :source-sha256 "9d0667a221d8d4caa175486c913608c6ea983fd0d413d575750ed91c68c783af"
    :implementation "SBCL" :implementation-version "2.6.3"
    :machine "X86-64" :software "Linux"
    :compile-warnings-p nil :compile-failure-p nil))

(deftest utf8-vectors-exact
  (dolist (row (getf (reverse/sbcl-trace-tests/oracle:oracle-metadata) :utf8))
    (let* ((id (getf row :id))
           (bytes (materialize-input (list :hex (getf row :hex))))
           (prefixed (materialize-input
                      (list :concat (list :hex "0c41")
                            (list :hex (getf row :hex)))))
           (valid (getf row :valid)))
      (testing (string id)
        (let ((actual (call-parser bytes +p0+)))
          (if valid
              (ok (eq (first actual) :value) (string id))
              (ok (equal actual
                         (list :error :trace-not-utf8 nil
                               (getf row :bare-offset)))
                  (string id)))))
      (testing (string id)
        (let ((actual (call-parser prefixed +p0+)))
          (if valid
              (ok (string= (getf (second actual) :trace-sha256)
                           (getf row :prefixed-sha256))
                  (string id))
              (ok (equal actual
                         (list :error :trace-not-utf8 nil
                               (getf row :prefixed-offset)))
                  (string id)))))))
  (ok (case-equal-p :X29) "X29")
  (note-acceptance :T05 'utf8-vectors-exact))

(deftest sha256-vectors-exact
  (dolist (row (getf (reverse/sbcl-trace-tests/oracle:oracle-metadata) :sha256))
    (let ((id (getf row :id))
          (expected (getf row :sha256))
          (input (materialize-input (getf row :input))))
      (testing (string id)
        (ok (= (length input) (getf row :octets)) (string id))
        (if (zerop (length input))
            (multiple-value-bind (actual) (run-contract-case :E01)
              (ok (string= (getf (aref (getf (second actual) :pages) 0) :sha256)
                           expected)
                  (string id)))
            (let ((actual (call-parser input +p0+)))
              (ok (string= (getf (second actual) :trace-sha256) expected)
                  (string id)))))))
  (note-acceptance :T06 'sha256-vectors-exact))

(deftest boundaries-b1-through-b4-exact
  (ok (case-equal-p :E34) "B1")
  (ok (case-equal-p :X28) "B2")
  (let* ((row (third (getf (reverse/sbcl-trace-tests/oracle:oracle-metadata)
                            :boundaries)))
         (input (materialize-input (getf row :recipe)))
         (actual (call-parser input +p0+))
         (envelope (second actual)))
    (ok (and (= (length (getf envelope :pages)) (getf row :pages))
             (= (length (getf envelope :anomalies)) (getf row :anomalies))
             (string= (getf envelope :trace-sha256) (getf row :sha256)))
        "B3"))
  (ok (case-equal-p :X30) "B4")
  (note-acceptance :T12 'boundaries-b1-through-b4-exact))
