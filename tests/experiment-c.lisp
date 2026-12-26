;;;; tests/experiment-c.lisp — Deney C contract, fixture and tooth suite.

(defpackage #:reverse/tests/experiment-c (:use #:cl #:rove))

(in-package #:reverse/tests/experiment-c)

(defparameter +fixture-specs+
  '(("corrupt-bad-magic.rvx" 16 "5de81833f4a6bb1e4dcc4fc8ea98973e938eb539ada5d2c60e1797b109c31b4f")
    ("corrupt-bad-version.rvx" 16 "4bc2cc183df45dc4ebd19bcca3893a5aa9f096a81307532fe20a259a66dcdce1")
    ("corrupt-count-limit.rvx" 16 "d23fe527146be04dc50b3176777bff5404cf65929fd25c03d263b8e3b9bcee32")
    ("corrupt-duplicate.rvx" 32 "b215081375e2c0c9f9a6d93027efdb2b8daeff0f91d4d8397e23e5a4d304d8ce")
    ("corrupt-header-flags.rvx" 16 "42cfe590ce1223d3a9f2106a4faa1a537c96aa44ebcf9b831ff887f853b27906")
    ("corrupt-material-high.rvx" 24 "747c90454e5ac5e29aa059d3f01f59160534d535e022458046b741a30d088f4c")
    ("corrupt-material-zero.rvx" 24 "14dbbf6e526afd877e3504173b74ef1fb6b45ce13fca83cbe27940d88db13b7f")
    ("corrupt-record-flags.rvx" 24 "0eb848494658c2d5791d9dd118de37a4aa4d309234ae9ebe0db67e831d0bb776")
    ("corrupt-record-size.rvx" 16 "d376c1f46d748abd00e68d2e182c51d26b4be65410e0c9becc0a6eacbeeed0de")
    ("corrupt-trailing-bytes.rvx" 17 "36cb7aefecade93adb9b985d4e75619fcaa03eebc8cebbd5a9af2dfef711e289")
    ("corrupt-truncated-header.rvx" 15 "789cfc2cbc1840b99636d7fb965ba06c1ee52bbe8c807950fc9329d4b73e0b2b")
    ("corrupt-truncated-payload.rvx" 23 "313952637c1e46da9b84eb233a7fc9ad482327ce42bc2d2153269b779372c08d")
    ("corrupt-x-high.rvx" 24 "c58030eb52732767fca174aebf729c8c78d425010b8b7c4931e7529a5d564691")
    ("corrupt-x-low.rvx" 24 "632e6c946862c371d2368be38f3fb9790dd93cbcd86d0bcac2f4721d358d083c")
    ("corrupt-y-high.rvx" 24 "19114d9a75fbe1e883caa8aa9bdb1824cc4baf55f5989c425ca4fe3705c0fdf4")
    ("corrupt-z-high.rvx" 24 "c81344c049c448828851b3ec1ee81e2391a91c9442af7db899cc870e35e8a969")
    ("corrupt-z-low.rvx" 24 "a4f890bb018959932963fac4510562fe6bd751febf8b4a3c377a3f18f58d96c1")
    ("valid-boundaries.rvx" 48 "a2a46462dfae88957b596eee0c640f20b55d961271c97dfea3e234b52e29114e")
    ("valid-empty.rvx" 16 "5c74d1499f3f5999e53401dd2ed90c1b1388c965a87871d4459335d40a813088")
    ("valid-single.rvx" 24 "5e523f6105f28feb54fc0a66ae6e78161272e56c60a925db8dcbdcc4a0be988e")))

(defparameter +reader-cl-vocabulary+
  '("*" "+" "-" "1+" "<" "<=" "=" ">" ">=" "AND" "AREF" "ASH"
    "COND" "DEFINE-CONDITION" "DEFPACKAGE" "DEFSTRUCT" "DEFUN" "DOTIMES"
    "ERROR" "GETHASH" "IF" "IN-PACKAGE" "LENGTH" "LET" "LET*"
    "MAKE-ARRAY" "MAKE-HASH-TABLE" "NIL" "NOT" "OR" "QUOTE" "RETURN"
    "SETF" "SIMPLE-ARRAY" "T" "TYPEP" "UNLESS" "UNSIGNED-BYTE" "VECTOR"
    "WHEN"))

(defparameter +reader-vocabulary+
  '("ACTUAL" "CODE" "EXPECTED" "EXPECTED-LENGTH" "EXPERIMENT-C-FORMAT-ERROR"
    "EXPERIMENT-C-FORMAT-ERROR-ACTUAL" "EXPERIMENT-C-FORMAT-ERROR-CODE"
    "EXPERIMENT-C-FORMAT-ERROR-FIELD" "EXPERIMENT-C-FORMAT-ERROR-OFFSET"
    "EXPERIMENT-C-FORMAT-ERROR-RECORD-INDEX" "EXPERIMENT-C-RECORD"
    "EXPERIMENT-C-RECORD-MATERIAL" "EXPERIMENT-C-RECORD-X"
    "EXPERIMENT-C-RECORD-Y" "EXPERIMENT-C-RECORD-Z" "FIELD"
    "FIRST-MAGIC-MISMATCH" "FLAGS" "FORMAT-ERROR" "INDEX" "KEY"
    "MAGIC-INDEX" "MAGIC-MATCHES-P" "MAGIC-OCTET"
    "MAKE-EXPERIMENT-C-RECORD" "MATERIAL" "OCTET-COUNT" "OCTETS" "OFFSET"
    "READ-EXPERIMENT-C-OCTETS" "READ-S16-BE" "READ-U16-BE" "READ-U32-BE"
    "RECORD" "RECORD-COUNT" "RECORD-INDEX" "RECORDS" "SEEN" "START"
    "VALUE" "X" "Y" "Z"))

(defun repo-file (relative)
  (asdf:system-relative-pathname "reverse" relative))

(defun fixture-file (name)
  (repo-file (format nil "tests/fixtures/experiment-c/~A" name)))

(defun read-octets (path)
  (with-open-file (stream path :direction :input
                               :element-type '(unsigned-byte 8))
    (let ((octets (make-array (file-length stream)
                              :element-type '(unsigned-byte 8))))
      (read-sequence octets stream)
      octets)))

(defun read-fixture (name)
  (read-octets (fixture-file name)))

(defun set-u16 (octets offset value)
  (setf (aref octets offset) (ldb (byte 8 8) value)
        (aref octets (1+ offset)) (ldb (byte 8 0) value)))

(defun set-u32 (octets offset value)
  (setf (aref octets offset) (ldb (byte 8 24) value)
        (aref octets (1+ offset)) (ldb (byte 8 16) value)
        (aref octets (+ offset 2)) (ldb (byte 8 8) value)
        (aref octets (+ offset 3)) (ldb (byte 8 0) value)))

(defun test-encode-record (record)
  (destructuring-bind (x y z material &optional (flags 0)) record
    (let ((octets (make-array 8 :element-type '(unsigned-byte 8)
                             :initial-element 0)))
      (set-u16 octets 0 (logand x #xffff))
      (set-u16 octets 2 y)
      (set-u16 octets 4 (logand z #xffff))
      (setf (aref octets 6) material
            (aref octets 7) flags)
      octets)))

(defun test-encode-file (records)
  (let* ((record-count (length records))
         (octets (make-array (+ 16 (* 8 record-count))
                             :element-type '(unsigned-byte 8)
                             :initial-element 0)))
    (replace octets #(82 69 86 86 79 88 49 0))
    (setf (aref octets 8) 1)
    (set-u16 octets 10 8)
    (set-u32 octets 12 record-count)
    (loop for record in records
          for offset from 16 by 8
          do (replace octets (test-encode-record record) :start1 offset))
    octets))

(defun read-experiment-c (octets)
  (reverse/tests/experiment-c-reader::read-experiment-c-octets octets))

(defun normalized-record (record)
  (list (reverse/tests/experiment-c-reader::experiment-c-record-x record)
        (reverse/tests/experiment-c-reader::experiment-c-record-y record)
        (reverse/tests/experiment-c-reader::experiment-c-record-z record)
        (reverse/tests/experiment-c-reader::experiment-c-record-material record)))

(defun normalized-result (result)
  (map 'list #'normalized-record result))

(defun error-payload (condition)
  (list (reverse/tests/experiment-c-reader::experiment-c-format-error-code condition)
        (reverse/tests/experiment-c-reader::experiment-c-format-error-offset condition)
        (reverse/tests/experiment-c-reader::experiment-c-format-error-record-index condition)
        (reverse/tests/experiment-c-reader::experiment-c-format-error-field condition)
        (reverse/tests/experiment-c-reader::experiment-c-format-error-actual condition)))

(defun check-error (thunk expected label)
  (handler-case
      (progn (funcall thunk) (ok nil label))
    (reverse/tests/experiment-c-reader::experiment-c-format-error (condition)
      (ok (equalp (error-payload condition) expected) label))))

(defun check-fixture-error (name expected)
  (check-error (lambda () (read-experiment-c (read-fixture name))) expected name))

(defun manifest-text ()
  (with-output-to-string (stream)
    (dolist (spec +fixture-specs+)
      (format stream "~A  ~A~%" (third spec) (first spec)))))

(defun regular-file-p (path)
  (multiple-value-bind (ok device inode mode)
      (sb-unix:unix-lstat (namestring path))
    (declare (ignore device inode))
    (and ok (= (logand mode sb-unix:s-ifmt) sb-unix:s-ifreg))))

(defun reader-source-forms ()
  (let ((*package* (find-package '#:reverse/tests/experiment-c-reader))
        (*read-eval* nil)
        (end (gensym)))
    (with-open-file (stream (repo-file "tests/experiment-c-reader.lisp")
                            :direction :input :external-format :utf-8)
      (loop for form = (read stream nil end)
            until (eq form end)
            collect form))))

(defun reader-source-vocabulary-problems ()
  (let ((seen (make-hash-table :test 'eq))
        (problems '())
        (cl-package (find-package '#:common-lisp))
        (reader-package (find-package '#:reverse/tests/experiment-c-reader)))
    (labels ((visit (symbol)
               (unless (gethash symbol seen)
                 (setf (gethash symbol seen) t)
                 (let ((home (symbol-package symbol))
                       (name (symbol-name symbol)))
                   (cond ((null home))
                         ((eq home (find-package '#:keyword)))
                         ((eq home cl-package)
                          (unless (member name +reader-cl-vocabulary+
                                          :test #'string=)
                            (push (list :cl-symbol-not-allowed name) problems)))
                         ((eq home reader-package)
                          (unless (member name +reader-vocabulary+
                                          :test #'string=)
                            (push (list :reader-symbol-not-allowed name) problems)))
                         (t (push (list :foreign-symbol name) problems))))))
             (walk (form)
               (cond ((symbolp form) (visit form))
                     ((consp form) (walk (car form)) (walk (cdr form)))
                     ((and (arrayp form) (not (stringp form)))
                      (dotimes (index (array-total-size form))
                        (walk (row-major-aref form index)))))))
      (dolist (form (reader-source-forms)) (walk form)))
    (nreverse problems)))

(deftest format-contract-constants
  (let* ((empty (test-encode-file '()))
         (single (test-encode-file '((0 0 0 1))))
         (maximal (test-encode-file
                   (loop for y below 256 collect (list 0 y 0 1)))))
    (ok (equalp (subseq empty 0 8) #(82 69 86 86 79 88 49 0)))
    (ok (and (= (length empty) 16) (= (length single) 24)
             (= (length maximal) 2064)))
    (ok (equalp (subseq empty 8 16) #(1 0 0 8 0 0 0 0)))
    (ok (equalp (subseq single 12 16) #(0 0 0 1)))
    (ok (equalp (subseq maximal 12 16) #(0 0 1 0)))
    (ok (and (= -32 -32) (= 31 31) (= 0 0) (= 255 255)
             (= 1 1) (= 63 63)))))

(deftest accepts-valid-fixtures
  (dolist (case '(("valid-empty.rvx" ())
                  ("valid-single.rvx" ((0 0 0 1)))
                  ("valid-boundaries.rvx"
                   ((-32 0 -32 1) (31 255 31 63)
                    (-1 1 0 2) (0 254 -1 62)))))
    (let ((result (read-experiment-c (read-fixture (first case)))))
      (ok (simple-vector-p result) (first case))
      (ok (every #'reverse/tests/experiment-c-reader::experiment-c-record-p
                 result)
          (first case))
      (ok (equal (normalized-result result) (second case)) (first case)))))

(deftest byte-order-is-big-endian
  (let ((result (read-experiment-c (test-encode-file '((-2 1 1 3))))))
    (ok (equal (normalized-result result) '((-2 1 1 3))))))

(deftest rejects-argument-and-size-gates
  (check-error (lambda () (read-experiment-c #()))
               '(:invalid-octet-vector :not-applicable :not-applicable
                 :not-applicable :not-applicable)
               "general vector")
  (check-error
   (lambda ()
     (read-experiment-c
      (make-array 16 :element-type '(unsigned-byte 8)
                     :adjustable t :initial-element 0)))
   '(:invalid-octet-vector :not-applicable :not-applicable
     :not-applicable :not-applicable)
   "adjustable octet vector")
  (let* ((records (loop for y below 256 collect (list 0 y 0 1)))
         (result (read-experiment-c (test-encode-file records))))
    (ok (= (length result) 256))
    (ok (equal (normalized-record (aref result 0)) '(0 0 0 1)))
    (ok (equal (normalized-record (aref result 255)) '(0 255 0 1))))
  (check-error
   (lambda ()
     (read-experiment-c
      (make-array 2065 :element-type '(unsigned-byte 8) :initial-element 0)))
   '(:byte-limit-exceeded :not-applicable :not-applicable :file-length 2065)
   "2065-byte gate"))

(deftest rejects-header-fixtures
  (dolist (case '(("corrupt-bad-magic.rvx"
                   (:bad-magic 0 :not-applicable :magic 0))
                  ("corrupt-bad-version.rvx"
                   (:unsupported-version 8 :not-applicable :version 2))
                  ("corrupt-header-flags.rvx"
                   (:unsupported-header-flags 9 :not-applicable :header-flags 1))
                  ("corrupt-record-size.rvx"
                   (:bad-record-size 10 :not-applicable :record-size 7))
                  ("corrupt-count-limit.rvx"
                   (:record-count-limit 12 :not-applicable :record-count 257))))
    (check-fixture-error (first case) (second case))))

(deftest rejects-length-fixtures
  (dolist (case '(("corrupt-truncated-header.rvx"
                   (:truncated-header :not-applicable :not-applicable
                    :file-length 15))
                  ("corrupt-truncated-payload.rvx"
                   (:length-mismatch :not-applicable :not-applicable
                    :file-length 23))
                  ("corrupt-trailing-bytes.rvx"
                   (:length-mismatch :not-applicable :not-applicable
                    :file-length 17))))
    (check-fixture-error (first case) (second case))))

(deftest rejects-coordinate-fixtures
  (dolist (case '(("corrupt-x-low.rvx"
                   (:coordinate-out-of-range 16 0 :x -33))
                  ("corrupt-x-high.rvx"
                   (:coordinate-out-of-range 16 0 :x 32))
                  ("corrupt-y-high.rvx"
                   (:coordinate-out-of-range 18 0 :y 256))
                  ("corrupt-z-low.rvx"
                   (:coordinate-out-of-range 20 0 :z -33))
                  ("corrupt-z-high.rvx"
                   (:coordinate-out-of-range 20 0 :z 32))))
    (check-fixture-error (first case) (second case))))

(deftest rejects-material-fixtures
  (dolist (case '(("corrupt-material-zero.rvx"
                   (:material-out-of-range 22 0 :material 0))
                  ("corrupt-material-high.rvx"
                   (:material-out-of-range 22 0 :material 64))))
    (check-fixture-error (first case) (second case))))

(deftest rejects-record-flags
  (check-fixture-error "corrupt-record-flags.rvx"
                       '(:unsupported-record-flags 23 0 :record-flags 1)))

(deftest rejects-duplicate-coordinate
  (check-fixture-error "corrupt-duplicate.rvx"
                       '(:duplicate-coordinate 24 1 :coordinate #(0 0 0)))
  (check-error
   (lambda ()
     (read-experiment-c
      (test-encode-file '((0 0 0 1) (0 0 0 2) (32 0 0 1)))))
   '(:duplicate-coordinate 24 1 :coordinate #(0 0 0))
   "duplicate before later coordinate error"))

(deftest output-is-fresh-and-input-unchanged
  (let* ((octets (read-fixture "valid-boundaries.rvx"))
         (snapshot (copy-seq octets))
         (first (read-experiment-c octets))
         (second (read-experiment-c octets)))
    (ok (equalp octets snapshot))
    (ok (equal (normalized-result first) (normalized-result second)))
    (ok (and (not (eq first second)) (not (eq first octets))))
    (ok (loop for index below 4
              always (not (eq (aref first index) (aref second index)))))
    (ok (equal (normalized-result first)
               '((-32 0 -32 1) (31 255 31 63)
                 (-1 1 0 2) (0 254 -1 62))))))

(deftest fixture-set-is-exact
  (let* ((directory (uiop:ensure-directory-pathname
                     (repo-file "tests/fixtures/experiment-c/")))
         (files (uiop:directory-files directory))
         (names (sort (mapcar #'file-namestring files) #'string<))
         (expected (sort (cons "SHA256SUMS" (mapcar #'first +fixture-specs+))
                         #'string<)))
    (ok (null (uiop:subdirectories directory)))
    (ok (equal names expected))
    (ok (every #'regular-file-p files))
    (dolist (spec +fixture-specs+)
      (ok (= (with-open-file (stream (fixture-file (first spec))
                                     :direction :input
                                     :element-type '(unsigned-byte 8))
               (file-length stream))
             (second spec))
          (first spec)))
    (ok (string= (uiop:read-file-string (fixture-file "SHA256SUMS")
                                        :external-format :utf-8)
                 (manifest-text)))))

(deftest reader-source-safety-vocabulary
  (ok (null (reader-source-vocabulary-problems))))
