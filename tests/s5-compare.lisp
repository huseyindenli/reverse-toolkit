;;;; tests/s5-compare.lisp — S5 profil karşılaştırıcısı fixture'ları (K4.5).
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0010-A1 K4.5 + K5 ve S-0010-A2.
;;;; Fixture'lar bellek-içi sentetik koşucu çıktılarıdır; dosya yazılmaz. Her
;;;; vaka verdict, failure-code, beş sayısal/indeks alanı ve exit'i exact
;;;; assert eder. Test verisi ASCII'dir; ✓ `code-char` ile kurulur.

(in-package #:reverse/tests/s5)

(defparameter +na+ "not-applicable")
(defparameter +check-mark+ (string (code-char #x2713)))
(defparameter +fixture-commit+ "0123456789abcdef0123456789abcdef01234567")
(defparameter +fixture-deps+ "deps:89abcdef0123456789abcdef0123456789abcdef")

(defun check-line (text) (format nil "    ~A ~A" +check-mark+ text))

(defun default-body ()
  (list ";; testing 'reverse/tests/zz'" "  case-a" (check-line "one") (check-line "two")))

(defun receipt-fields (profile overrides)
  (let ((fields (list (cons "run-id" "run-20261213T120000Z-123")
                      (cons "exact-commit" +fixture-commit+)
                      (cons "sbcl-version" "2.6.3")
                      (cons "platform" "Linux/7.0.0-44-generic/X86-64")
                      (cons "profile" profile)
                      (cons "fasl-cache-directory"
                            (format nil "build/fasl/~A/" profile))
                      (cons "seed" +na+)
                      (cons "input-version" +fixture-deps+)
                      (cons "configuration-id" "s5:S5-INVENTORY")
                      (cons "metrics" +na+)
                      (cons "exit-code" "0")
                      (cons "failure-code" +na+))))
    (loop for (key value) on overrides by #'cddr
          for entry = (assoc key fields :test #'string=)
          do (assert entry)
             (setf (cdr entry) value))
    fields))

(defun receipt-line (fields)
  (format nil "REV-RUN/1~{~C~A~}"
          (loop for (key . value) in fields
                append (list #\Tab (format nil "~A=~A" key value)))))

(defun run-output (&key (profile "correctness") (body (default-body)) overrides
                        (receipts 1) tail swap-seed-metrics)
  "Sentetik koşucu stdout'u: banner, AUX, gövde, AUX, makbuz(lar), kuyruk."
  (let* ((fields (receipt-fields profile overrides))
         (fields (if swap-seed-metrics
                     (let ((copy (copy-alist fields)))
                       (rotatef (nth 6 copy) (nth 9 copy))
                       copy)
                     fields))
         (lines (append (list "This is SBCL 2.6.3, an implementation of ANSI Common Lisp."
                              (format nil "REV-AUX/1~Csystem~Cname=reverse" #\Tab #\Tab))
                        body
                        (list (format nil "REV-AUX/1~Cdeps-root~Cx" #\Tab #\Tab))
                        (loop repeat receipts collect (receipt-line fields))
                        tail)))
    (format nil "~{~A~%~}" lines)))

(defun measurement-output (&rest arguments)
  (apply #'run-output :profile "measurement" arguments))

(defun outcome (result)
  (list (reverse-compare:result-field result :verdict)
        (reverse-compare:result-field result :failure-code)
        (reverse-compare:result-field result :removed-a)
        (reverse-compare:result-field result :removed-b)
        (reverse-compare:result-field result :body-lines-a)
        (reverse-compare:result-field result :body-lines-b)
        (reverse-compare:result-field result :first-difference)
        (reverse-compare:result-exit result)))

(defun rejected-outcome (code) (list "rejected" code +na+ +na+ +na+ +na+ +na+ 2))

(defmacro check-cases (&body cases)
  "Her vaka (ad A B beklenen-outcome)."
  `(dolist (entry (list ,@(mapcar (lambda (c) `(list ,@c)) cases)))
     (destructuring-bind (name a b expected) entry
       (ok (equal (outcome (reverse-compare:compare-texts a b)) expected) name))))

(defun body-with (index line &optional (body (default-body)))
  (let ((copy (copy-list body)))
    (setf (nth index copy) line)
    copy))

;;; ---------------------------------------------------------------------------
;;; Aşama 3–5: eşitlik ve farklar

(deftest compare-equal-and-suffix
  (check-cases
    ("valid equal pair" (run-output) (measurement-output)
     (list "equal" +na+ 0 0 4 4 +na+ 0))
    ("suffix-only difference"
     (run-output :body (body-with 3 (format nil "~A (41ms)" (check-line "two"))))
     (measurement-output)
     (list "equal" +na+ 1 0 4 4 +na+ 0))
    ("canonical %C3%A7 escape both sides"
     (run-output :overrides '("platform" "Linux%C3%A7/7"))
     (measurement-output :overrides '("platform" "Linux%C3%A7/7"))
     (list "equal" +na+ 0 0 4 4 +na+ 0))))

(deftest compare-output-differences
  (check-cases
    ("mid-line (40ms) x"
     (run-output :body (body-with 3 (format nil "~A (40ms) x" (check-line "two"))))
     (measurement-output :body (body-with 3 (format nil "~A x" (check-line "two"))))
     (list "different" "output-difference" 0 0 4 4 3 1))
    ("non-duration (abc) suffix"
     (run-output :body (body-with 3 (format nil "~A (abc)" (check-line "two"))))
     (measurement-output)
     (list "different" "output-difference" 0 0 4 4 3 1))
    ("check line difference"
     (run-output) (measurement-output :body (body-with 2 (check-line "uno")))
     (list "different" "output-difference" 0 0 4 4 2 1))
    ("B body is a strict prefix of A"
     (run-output) (measurement-output :body (butlast (default-body)))
     (list "different" "output-difference" 0 0 4 3 3 1))))

(deftest compare-result-difference
  (check-cases
    ("exit/failure differ"
     (run-output)
     (measurement-output :overrides '("exit-code" "1" "failure-code" "tests-failed"))
     (list "different" "result-difference" 0 0 4 4 +na+ 1))))

;;; ---------------------------------------------------------------------------
;;; Aşama 0

(deftest compare-stage0-arguments-and-reading
  (ok (equal (outcome (reverse-compare:compare-paths '("a" "b" "c")))
             (rejected-outcome "bad-arguments"))
      "three arguments")
  (ok (equal (outcome (reverse-compare:compare-paths '("a")))
             (rejected-outcome "bad-arguments"))
      "one argument")
  (ok (equal (outcome (reverse-compare:compare-paths
                       '("/nonexistent-reverse-s5/a.out" "/nonexistent-reverse-s5/b.out")))
             (rejected-outcome "unreadable-input"))
      "missing files"))

;;; ---------------------------------------------------------------------------
;;; Aşama 1/1: makbuz yapısı ve kanonik kaçış

(deftest compare-receipt-structure
  (let ((invalid (rejected-outcome "receipt-invalid")))
    (check-cases
      ("two receipts" (run-output :receipts 2) (measurement-output) invalid)
      ("no receipt" (run-output :receipts 0) (measurement-output) invalid)
      ("receipt not last" (run-output :tail '("trailing")) (measurement-output) invalid)
      ("key order swapped" (run-output :swap-seed-metrics t) (measurement-output) invalid)
      ("empty value" (run-output :overrides '("platform" "")) (measurement-output) invalid)
      ("unescaped space" (run-output :overrides '("platform" "Linux 7"))
       (measurement-output) invalid)
      ("lowercase %hh" (run-output :overrides '("platform" "Linux%c3%a7"))
       (measurement-output) invalid)
      ("receipt-invalid in B" (run-output) (measurement-output :receipts 2) invalid))))

(deftest compare-receipt-escaping
  (let ((invalid (rejected-outcome "receipt-invalid")))
    (check-cases
      ("redundant %41" (run-output :overrides '("platform" "%41inux"))
       (measurement-output) invalid)
      ("redundant %2F" (run-output :overrides '("platform" "Linux%2F7"))
       (measurement-output) invalid)
      ("invalid utf-8 %FF" (run-output :overrides '("platform" "Linux%FF"))
       (measurement-output) invalid)
      ("truncated %C3" (run-output :overrides '("platform" "Linux%C3"))
       (measurement-output) invalid)
      ("trailing %" (run-output :overrides '("platform" "Linux%"))
       (measurement-output) invalid)
      ("single hex digit" (run-output :overrides '("platform" "Linux%4"))
       (measurement-output) invalid))))

;;; ---------------------------------------------------------------------------
;;; Aşama 1/2–1/3: damgalar

(deftest compare-stamp-missing
  (let ((missing (rejected-outcome "stamp-missing")))
    (dolist (key '("exact-commit" "sbcl-version" "platform" "profile"
                   "fasl-cache-directory"))
      (ok (equal (outcome (reverse-compare:compare-texts
                           (run-output :overrides (list key +na+))
                           (measurement-output)))
                 missing)
          (format nil "~A not-applicable" key)))))

(deftest compare-stamp-malformed
  (let ((malformed (rejected-outcome "stamp-malformed")))
    (check-cases
      ("uppercase commit"
       (run-output :overrides '("exact-commit" "0123456789ABCDEF0123456789abcdef01234567"))
       (measurement-output) malformed)
      ("39-digit commit"
       (run-output :overrides '("exact-commit" "0123456789abcdef0123456789abcdef0123456"))
       (measurement-output) malformed)
      ("profile debug"
       (run-output :overrides '("profile" "debug" "fasl-cache-directory" "build/fasl/debug/"))
       (measurement-output) malformed)
      ("fasl directory mismatch"
       (run-output :overrides '("fasl-cache-directory" "build/fasl/measurement/"))
       (measurement-output) malformed))))

;;; ---------------------------------------------------------------------------
;;; Aşama 1/4: run alanları

(deftest compare-run-fields
  (let ((invalid (rejected-outcome "run-field-invalid")))
    (check-cases
      ("bad run-id" (run-output :overrides '("run-id" "run-2026-123"))
       (measurement-output) invalid)
      ("seed x" (run-output :overrides '("seed" "x")) (measurement-output) invalid)
      ("input-version garbage" (run-output :overrides '("input-version" "garbage"))
       (measurement-output) invalid)
      ("configuration-id without phase"
       (run-output :overrides '("configuration-id" "inventory"))
       (measurement-output) invalid)
      ("metrics unsorted" (run-output :overrides '("metrics" "b:1,a:2"))
       (measurement-output) invalid)
      ("metrics non-integer" (run-output :overrides '("metrics" "a:x"))
       (measurement-output) invalid)
      ("exit-code -1" (run-output :overrides '("exit-code" "-1"))
       (measurement-output) invalid)
      ("unknown failure-code"
       (run-output :overrides '("exit-code" "1" "failure-code" "exploded"))
       (measurement-output) invalid)
      ("exit 0 with tests-failed"
       (run-output :overrides '("failure-code" "tests-failed"))
       (measurement-output) invalid)
      ("exit 1 with not-applicable" (run-output :overrides '("exit-code" "1"))
       (measurement-output) invalid)
      ("exit 1 with bad-arguments"
       (run-output :overrides '("exit-code" "1" "failure-code" "bad-arguments"))
       (measurement-output) invalid))
    (check-cases
      ("valid seed and metrics"
       (run-output :overrides '("seed" "-7" "metrics" "a:1,b:-2"))
       (measurement-output :overrides '("seed" "-7"))
       (list "equal" +na+ 0 0 4 4 +na+ 0)))))

;;; ---------------------------------------------------------------------------
;;; Aşama 1/5, öncelik ve Aşama 2

(deftest compare-body-missing
  (check-cases
    ("receipt-only outputs" (run-output :body '()) (measurement-output :body '())
     (rejected-outcome "body-missing"))
    ("B receipt-only" (run-output) (measurement-output :body '())
     (rejected-outcome "body-missing"))))

(deftest compare-precedence
  (check-cases
    ("A run-field before B stamp"
     (run-output :overrides '("seed" "x"))
     (measurement-output :overrides '("platform" "not-applicable"))
     (rejected-outcome "run-field-invalid"))
    ("same file: stamp before run-field"
     (run-output :overrides '("sbcl-version" "not-applicable" "seed" "x"))
     (measurement-output)
     (rejected-outcome "stamp-missing"))
    ("same file: receipt before stamp"
     (run-output :overrides '("sbcl-version" "not-applicable" "platform" ""))
     (measurement-output)
     (rejected-outcome "receipt-invalid"))))

(deftest compare-pair-checks
  (check-cases
    ("same profile" (run-output) (run-output) (rejected-outcome "profile-pair-invalid"))
    ("different exact-commit"
     (run-output)
     (measurement-output :overrides '("exact-commit" "fedcba9876543210fedcba9876543210fedcba98"))
     (rejected-outcome "pair-mismatch"))
    ("different configuration-id"
     (run-output)
     (measurement-output :overrides '("configuration-id" "s4:S4-INVENTORY"))
     (rejected-outcome "pair-mismatch"))))
