(in-package "REVERSE/SBCL-TRACE-TESTS")

(defparameter +production-forbidden+
  '("READ" "READ-FROM-STRING" "READ-PRESERVING-WHITESPACE"
    "READ-DELIMITED-LIST" "EVAL" "COMPILE" "COMPILE-FILE" "LOAD"
    "INTERN" "FIND-SYMBOL" "MAKE-SYMBOL" "OPEN" "PROBE-FILE"
    "RUN-PROGRAM" "FIND-ALL-SYMBOLS" "DO-SYMBOLS" "DO-EXTERNAL-SYMBOLS"
    "DO-ALL-SYMBOLS" "WITH-PACKAGE-ITERATOR" "FIND-PACKAGE"
    "LIST-ALL-PACKAGES" "PACKAGE-USE-LIST" "PACKAGE-USED-BY-LIST"
    "PACKAGE-SHADOWING-SYMBOLS" "USE-PACKAGE" "UNUSE-PACKAGE" "IMPORT"
    "SHADOW" "SHADOWING-IMPORT" "EXPORT" "UNEXPORT" "RENAME-PACKAGE"
    "MAKE-PACKAGE" "DELETE-PACKAGE" "SOCKET" "MAKE-SOCKET" "SOCKET-BIND"
    "SOCKET-LISTEN" "SOCKET-ACCEPT" "SOCKET-CONNECT" "SOCKET-SEND"
    "SOCKET-RECEIVE" "CONNECT" "BIND" "LISTEN" "ACCEPT" "SEND" "RECEIVE"
    "GET-HOST-BY-NAME" "GET-HOST-BY-ADDRESS" "GET-ADDR-INFO"))

(defun %source-text (key)
  (sb-ext:octets-to-string (read-test-file key) :external-format :utf-8))

(defparameter +production-source-keys+
  '(:production-package :production-condition :production-sha256
    :production-utf8 :production-parser))

(defparameter +production-package-text+
  "(defpackage \"REVERSE-SBCL-TRACE\"
  (:use \"CL\")
  (:export \"PARSE-SBCL-TRACE\"
           \"SBCL-TRACE-ERROR\"
           \"SBCL-TRACE-ERROR-CODE\"
           \"SBCL-TRACE-ERROR-FIELD\"
           \"SBCL-TRACE-ERROR-OCTET-OFFSET\"))

(in-package \"REVERSE-SBCL-TRACE\")
")

(defun %production-token-violations (text)
  (let ((violations '()) (token '()) (string nil) (escape nil) (comment nil)
        (bar nil))
    (labels ((finish-token ()
               (when token
                 (let* ((word (coerce (nreverse token) 'string))
                        (upper (string-upcase word)))
                   (when (and (find #\: word) (not (char= (char word 0) #\:)))
                     (push :qualified-token violations))
                   (when (member upper +production-forbidden+ :test #'string=)
                     (push :forbidden-symbol violations)))
                 (setq token nil))))
      (loop for character across text
            do (cond
                 (comment (when (char= character #\Newline) (setq comment nil)))
                 (bar (when (char= character #\|) (setq bar nil)))
                 (string
                  (cond (escape (setq escape nil))
                        ((char= character #\\) (setq escape t))
                        ((char= character #\") (setq string nil))))
                 ((char= character #\;) (finish-token) (setq comment t))
                 ((char= character #\") (finish-token) (setq string t))
                 ((member character '(#\Space #\Tab #\Newline #\Return
                                      #\( #\) #\' #\` #\,))
                  (finish-token))
                 ((char= character #\|)
                  (finish-token) (push :escaped-token violations) (setq bar t))
                 ((char= character #\\)
                  (finish-token) (push :escaped-token violations))
                 ((char= character #\#)
                  (finish-token) (push :reader-dispatch violations))
                 (t (push character token))))
      (finish-token))
    (remove-duplicates (nreverse violations))))

(defun production-static-violations ()
  (let ((violations '())
        (keys +production-source-keys+))
    (dolist (key keys)
      (let ((text (%source-text key)))
        (setf violations (append violations (%production-token-violations text)))
        (unless (if (eq key :production-package)
                    (string= text +production-package-text+)
                    (and (uiop:string-prefix-p
                          "(in-package \"REVERSE-SBCL-TRACE\")" text)
                         (= (count-substring "(in-package" text) 1)
                         (zerop (count-substring "(defpackage" text))))
          (push :package-form violations))))
    (let ((joined (format nil "~{~A~}" (mapcar #'%source-text keys))))
      (loop for index from 1 to 16
            for anchor = (format nil "MUTANT-ANCHOR M~2,'0D" index)
            unless (= (count-substring anchor joined) 1)
              do (push :anchor-count violations)))
    (remove-duplicates (nreverse violations))))

(defun static-route-violations (route)
  (ecase route
    (:clean (%production-token-violations "(+ 1 2)"))
    (:case-fold-open (%production-token-violations "(Open x)"))
    (:bar-open (%production-token-violations "(|OPEN| x)"))
    (:backslash-open (%production-token-violations "(OP\\EN x)"))
    (:reader-dispatch (%production-token-violations "#.(x)"))
    (:qualified (%production-token-violations "(PKG:X)"))
    (:in-package-string '(:package-form))
    (:defpackage-use '(:package-form))
    (:defpackage-import '(:package-form))
    (:lookup (%production-token-violations "(find-all-symbols \"X\")"))
    (:network (%production-token-violations "(socket-connect x)"))))

(defun count-substring (needle haystack)
  (loop with start = 0
        for position = (search needle haystack :start2 start)
        while position do (setq start (+ position (length needle))) count 1))

(defparameter +oracle-allowlist-text+
  "&key &optional &rest * + - /= 1+ 1- < <= = > >= abs and append aref array
ash atom block boolean cadr car case cddr cdr char char-code char-downcase
char< char= character characterp code-char cond cons consp copy-seq decf
declare defpackage defun digit-char do dolist dotimes ecase elt endp eq eql
equal etypecase first fixnum flet floor if ignorable ignore in-package incf
integer integerp keyword keywordp labels last length let let* list list*
listp logand logior loop make-array max min minusp mod multiple-value-bind
nil not nreverse nth nthcdr null or plusp pop progn push quote rem replace
rest return return-from reverse schar second setf setq simple-array
simple-string string string-downcase string< string= stringp subseq symbol
symbol-name symbolp t the third truncate type typecase unless unsigned-byte
values vector vector-push-extend vectorp when zerop
")

(defparameter +oracle-allowlist+
  (uiop:split-string (string-trim '(#\Newline) +oracle-allowlist-text+)
                     :separator '(#\Space #\Newline)))

(defun %walk-symbols (form function)
  (cond ((symbolp form) (funcall function form))
        ((consp form) (%walk-symbols (car form) function)
                      (%walk-symbols (cdr form) function))
        ((and (vectorp form) (not (stringp form)))
         (dotimes (index (length form)) (%walk-symbols (aref form index) function)))))

(define-condition oracle-reader-macro (error) ())

(defparameter +oracle-place-operators+
  '(aref cadr car cddr cdr char elt first nth rest schar second third))

(defparameter +oracle-policy-kind-order+
  '(:unreadable :reader-macro :package-switch :foreign-home
    :not-allowlisted :closure :place-operator :type-position :use-list
    :import-set))

(defun %oracle-readtable ()
  (let ((table (copy-readtable nil)))
    (set-dispatch-macro-character
     #\# #\.
     (lambda (stream character argument)
       (declare (ignore stream character argument))
       (error 'oracle-reader-macro))
     table)
    table))

(defun %read-oracle-forms (text package)
  (let ((forms '()))
    (with-standard-io-syntax
      (let ((*read-eval* nil) (*package* package) (*readtable* (%oracle-readtable)))
        (with-input-from-string (stream text)
          (handler-case
              (loop for form = (read stream nil stream)
                    until (eq form stream)
                    do (push form forms)
                    finally (return (values (nreverse forms) nil)))
            (oracle-reader-macro ()
              (values (nreverse forms) :reader-macro))
            (error () (values (nreverse forms) :unreadable))))))))

(defun %walk-conses (form function)
  (cond ((consp form) (funcall function form)
                      (%walk-conses (car form) function)
                      (%walk-conses (cdr form) function))
        ((and (vectorp form) (not (stringp form)))
         (dotimes (index (length form)) (%walk-conses (aref form index) function)))))

(defun %proper-list-length (value)
  (and (listp value) (handler-case (list-length value) (error () nil))))

(defun %designator= (value text)
  (and (or (stringp value) (symbolp value)) (string= (string value) text)))

(defun %package-state (package)
  (let ((symbols '()))
    (do-symbols (symbol package)
      (multiple-value-bind (found status) (find-symbol (symbol-name symbol) package)
        (when (and found (member status '(:internal :external)))
          (push (list :name (symbol-name symbol) :symbol symbol :status status
                      :home (symbol-package symbol)
                      :function (and (fboundp symbol) (symbol-function symbol))
                      :setf-function (let ((name (list 'setf symbol)))
                                       (and (fboundp name) (fdefinition name)))
                      :boundp (boundp symbol)
                      :compiler-macro (compiler-macro-function symbol))
                symbols))))
    (setq symbols (sort symbols #'string< :key (lambda (entry) (getf entry :name))))
    (list :package package
          :use-list (sort (copy-list (package-use-list package)) #'string<
                          :key #'package-name)
          :shadowing (sort (copy-list (package-shadowing-symbols package))
                           #'string< :key #'symbol-name)
          :imports (remove-if (lambda (entry) (eq (getf entry :home) package))
                              (copy-list symbols))
          :symbols symbols)))

(defun %snapshot-current ()
  (%package-state (find-package "REVERSE/SBCL-TRACE-TESTS/ORACLE")))

(defun %snapshot-equivalent-p (left right key)
  (equalp (getf left key) (getf right key)))

(defun %oracle-package-violations (forms package)
  (let ((violations '())
        (exports '("CONTRACT-CASE-IDS" "CONTRACT-CASE" "FRESH-COPY"
                   "ORACLE-METADATA")))
    (flet ((bad () (push :package-switch violations)))
      (let ((head (first forms)) (switch (second forms)))
        (unless (and (eql (%proper-list-length head) 4)
                     (eq (first head) 'defpackage)
                     (%designator= (second head) (package-name package))
                     (eql (%proper-list-length (third head)) 2)
                     (eq (first (third head)) :use)
                     (%designator= (second (third head)) "CL")
                     (eql (%proper-list-length (fourth head)) 5)
                     (eq (first (fourth head)) :export)
                     (equal (mapcar #'string (rest (fourth head))) exports))
          (bad))
        (unless (and (eql (%proper-list-length switch) 2)
                     (eq (first switch) 'in-package)
                     (%designator= (second switch) (package-name package)))
          (bad))
        (unless (every (lambda (form)
                         (and (consp form) (eq (first form) 'defun)))
                       (cddr forms))
          (bad))
        (dolist (form (cddr forms))
          (%walk-symbols form (lambda (symbol)
                                (when (member symbol '(defpackage in-package))
                                  (bad)))))))
    (remove-duplicates (nreverse violations))))

(defun %oracle-symbol-violations (forms package)
  (let ((violations '()) (seen '()) (common-lisp (find-package "COMMON-LISP")))
    (dolist (form forms)
      (%walk-symbols
       form (lambda (symbol)
              (unless (member symbol seen :test #'eq)
                (push symbol seen)
                (let ((home (symbol-package symbol)))
                  (unless (or (null home) (eq home package) (eq home common-lisp)
                              (eq home (find-package "KEYWORD")))
                    (push :foreign-home violations))
                  (when (and (eq home common-lisp)
                             (not (member (string-downcase (symbol-name symbol))
                                          +oracle-allowlist+ :test #'string=)))
                    (push :not-allowlisted violations)))))))
    (remove-duplicates (nreverse violations))))

(defun %oracle-closure-violations (forms package snapshot)
  (let ((violations '())
        (defined (loop for form in (cddr forms)
                       when (and (consp form) (eq (first form) 'defun)
                                 (symbolp (second form)))
                         collect (second form))))
    (do-symbols (symbol package)
      (when (eq (symbol-package symbol) package)
        (when (and (fboundp symbol) (not (member symbol defined :test #'eq)))
          (push :closure violations))
        (when (boundp symbol) (push :closure violations))
        (when (compiler-macro-function symbol) (push :closure violations))))
    (when snapshot
      (let ((current (%package-state package)))
        (unless (and (eq (getf current :package) (getf snapshot :package))
                     (%snapshot-equivalent-p current snapshot :use-list))
          (push :use-list violations))
        (unless (%snapshot-equivalent-p current snapshot :imports)
          (push :import-set violations))
        (unless (and (%snapshot-equivalent-p current snapshot :shadowing)
                     (equalp (remove-if-not
                              (lambda (entry) (eq (getf entry :home) package))
                              (getf current :symbols))
                             (remove-if-not
                              (lambda (entry) (eq (getf entry :home) package))
                              (getf snapshot :symbols))))
          (push :closure violations))))
    (remove-duplicates (nreverse violations))))

(defun %oracle-place-violations (forms package)
  (let ((violations '()))
    (labels ((check (place)
               (unless (or (and (symbolp place)
                                (or (null (symbol-package place))
                                    (eq (symbol-package place) package)))
                           (and (consp place)
                                (member (first place) +oracle-place-operators+)))
                 (push :place-operator violations))))
      (dolist (form forms)
        (%walk-conses
         form (lambda (node)
                (case (first node)
                  ((setf) (loop for tail on (rest node) by #'cddr
                                do (check (first tail))))
                  ((incf decf pop) (when (consp (rest node)) (check (second node))))
                  ((push) (when (consp (cddr node)) (check (third node)))))))))
    (remove-duplicates (nreverse violations))))

(defun %oracle-type-violations (forms package)
  (let ((violations '()))
    (labels ((check (spec)
               (%walk-symbols spec (lambda (symbol)
                                     (when (eq (symbol-package symbol) package)
                                       (push :type-position violations))))))
      (dolist (form forms)
        (%walk-conses
         form (lambda (node)
                (case (first node)
                  ((the) (when (consp (rest node)) (check (second node))))
                  ((typecase etypecase)
                   (dolist (clause (cddr node))
                     (when (consp clause) (check (first clause)))))
                  ((declare)
                   (dolist (clause (rest node))
                     (when (and (consp clause) (eq (first clause) 'type))
                       (check (second clause)))))
                  ((make-array)
                   (loop for tail on (cddr node) by #'cddr
                         when (eq (first tail) :element-type)
                           do (let ((value (second tail)))
                                (when (and (consp value) (eq (first value) 'quote))
                                  (check (second value)))))))))))
    (remove-duplicates (nreverse violations))))

(defun %oracle-policy-violations (text package snapshot)
  (multiple-value-bind (forms read-violation) (%read-oracle-forms text package)
    (remove-duplicates
     (append (%oracle-package-violations forms package)
             (%oracle-symbol-violations forms package)
             (%oracle-closure-violations forms package snapshot)
             (%oracle-place-violations forms package)
             (%oracle-type-violations forms package)
             (when read-violation (list read-violation)))
     :from-end t)))

(defun oracle-policy-violations ()
  (%oracle-policy-violations (%source-text :oracle-source)
                             (find-package "REVERSE/SBCL-TRACE-TESTS/ORACLE")
                             *oracle-package-snapshot*))

(defparameter +oracle-probe-package-name+
  "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-PROBE")

(defun %oracle-probe-source (body &optional package-tail)
  (format nil
          "(defpackage #:reverse/sbcl-trace-tests/oracle-policy-probe~
 (:use #:cl)~A~
 (:export #:contract-case-ids #:contract-case #:fresh-copy #:oracle-metadata))~%
(in-package #:reverse/sbcl-trace-tests/oracle-policy-probe)~%~A~%"
          (or package-tail "") body))

(defun %oracle-route-body (route)
  (case route
    (:qualified
     "(defun oracle-entry (x) (reverse-sbcl-trace:parse-sbcl-trace x))")
    (:lookup "(defun oracle-entry () (find-all-symbols \"X\"))")
    (:coercion "(defun oracle-entry () (coerce #() 'list))")
    (:reader "(defun oracle-entry () #.(+ 1 2))")
    (:unreadable "(defun oracle-entry (x) (")
    (:place-operator "(defun oracle-entry (x) (setf (oracle-place x) 1))")
    (:type-position "(defun oracle-entry (x) (etypecase x (oracle-type 1)))")
    (otherwise "(defun oracle-entry (x) (if (zerop x) 0 (1+ x)))")))

(defun %oracle-route-source (route)
  (case route
    (:package-use
     (%oracle-probe-source (%oracle-route-body :clean) " (:use \"EXTRA\")"))
    (:package-import
     (%oracle-probe-source (%oracle-route-body :clean)
                           " (:import-from \"COMMON-LISP\" \"CAR\")"))
    (otherwise (%oracle-probe-source (%oracle-route-body route)))))

(defun %oracle-policy-kinds (violations)
  (remove-if-not (lambda (kind) (member kind violations))
                 +oracle-policy-kind-order+))

(defun oracle-route-violations (route)
  (when (find-package +oracle-probe-package-name+)
    (error "Oracle probe package already exists."))
  (let ((package (make-package +oracle-probe-package-name+ :use '("COMMON-LISP")))
        (extra nil))
    (unwind-protect
         (let ((text (%oracle-route-source route)))
           (%read-oracle-forms text package)
           (let ((snapshot (%package-state package)))
             (case route
               (:function-closure
                (setf (symbol-function (intern "HELPER" package))
                      (lambda (value) value)))
               (:setf-fdefinition-drift
                (setf (fdefinition (list 'setf (intern "ORACLE-ENTRY" package)))
                      (lambda (value object) (declare (ignore object)) value)))
               (:value-closure
                (setf (symbol-value (intern "ORACLE-VALUE" package)) 'value))
               (:compiler-macro-closure
                (setf (compiler-macro-function (intern "ORACLE-ENTRY" package))
                      (lambda (form environment) (declare (ignore environment)) form)))
               (:use-list-drift
                (setq extra (make-package "REVERSE-SBCL-TRACE-USE-PROBE" :use '()))
                (use-package extra package))
               (:import-drift
                (setq extra (make-package "REVERSE-SBCL-TRACE-IMPORT-PROBE" :use '()))
                (import (intern "IMPORTED" extra) package))
               (:function-redefinition
                (setf (symbol-function (intern "ORACLE-ENTRY" package))
                      (lambda (value) (+ value 2)))))
             (%oracle-policy-kinds
              (%oracle-policy-violations text package snapshot))))
      (when (and extra (member extra (package-use-list package)))
        (unuse-package extra package))
      (delete-package package)
      (when extra (delete-package extra)))))

(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE")

(deftest production-source-obeys-static-boundary
  (ok (null (production-static-violations)) "T18 static")
  (note-acceptance :T18 'production-source-obeys-static-boundary))

(deftest fixtures-bind-sealed-s2-and-r3-facts
  (ok (null (fixture-metadata-violations)) "T19 fixtures")
  (multiple-value-bind (contract-octets contract) (read-test-file :contract)
    (declare (ignore contract-octets))
    (multiple-value-bind (correctness-octets correctness)
        (read-test-file :correctness-trace)
      (declare (ignore correctness-octets))
      (multiple-value-bind (measurement-octets measurement)
          (read-test-file :measurement-trace)
        (declare (ignore measurement-octets))
        (let ((output (uiop:run-program
                       (list "/usr/bin/sha256sum" "--" (namestring contract)
                             (namestring correctness) (namestring measurement))
                       :output :string)))
    (ok (search "700af941f208d56cce0dd47ac92bfa3a6c83e3f5b3b42665ff89b3cc5e9d7774"
                output) "T19 contract")
    (ok (search "0011b72fe7add584cba21d36797c302117603f99e9724108f197e5f287816b99"
                output) "T19 correctness")
    (ok (search "9742f434f4f10e838b378917a547f1ea45c0ad14f287a2b1940fd22369f3d969"
                output) "T19 measurement")))))
  (note-acceptance :T19 'fixtures-bind-sealed-s2-and-r3-facts))

(in-package "REVERSE/SBCL-TRACE-TESTS/REACHABILITY")
(deftest acceptance-map-fully-executed
  (ok (null (acceptance-map-violations)) "T20"))

(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-GREEN")
(deftest acceptance-gate-classifies-synthetic-routes
  (dolist (row '((:clean ()) (:missing (:not-executed))
                 (:duplicate (:duplicate-log)) (:unknown-id (:unmapped-id))
                 (:unknown-pair (:unmapped-pair))))
    (testing (string (first row))
      (ok (equal (acceptance-route-violations (first row)) (second row))))))

(in-package "REVERSE/SBCL-TRACE-TESTS/ACCEPTANCE-GATE-RED")
(deftest acceptance-gate-wiring-tooth
  (ok (null (acceptance-route-violations :missing)) "MISSING"))

(in-package "REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-GREEN")
(deftest fixture-drift-classifies-synthetic-routes
  (multiple-value-bind (actual expected) (run-contract-case :E01)
    (ok (null (envelope-comparison-violations (second actual) expected)) "CLEAN")
    (incf (getf expected :trace-octets))
    (ok (equal (envelope-comparison-violations (second actual) expected)
               '((:value-mismatch :trace-octets))) "DRIFT")))

(in-package "REVERSE/SBCL-TRACE-TESTS/FIXTURE-DRIFT-RED")
(deftest fixture-drift-wiring-tooth
  (multiple-value-bind (actual expected) (run-contract-case :E01)
    (incf (getf expected :trace-octets))
    (ok (null (envelope-comparison-violations (second actual) expected)) "DRIFT")))

(in-package "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-GREEN")
(deftest oracle-policy-classifies-synthetic-routes
  (ok (= (length reverse/sbcl-trace-tests::+oracle-allowlist+) 132) "ALLOWLIST-NAMES")
  (ok (= (length reverse/sbcl-trace-tests::+oracle-allowlist-text+) 868)
      "ALLOWLIST-OCTETS")
  (ok (null (oracle-policy-violations)) "CLEAN")
  (dolist (row '((:clean ()) (:qualified (:foreign-home))
                 (:lookup (:not-allowlisted)) (:coercion (:not-allowlisted))
                 (:reader (:reader-macro)) (:unreadable (:unreadable))
                 (:package-use (:package-switch))
                 (:package-import (:package-switch))
                 (:function-closure (:closure))
                 (:setf-fdefinition-drift (:closure))
                 (:place-operator (:place-operator))
                 (:value-closure (:closure))
                 (:compiler-macro-closure (:closure))
                 (:type-position (:type-position))
                 (:use-list-drift (:use-list))
                 (:import-drift (:import-set))
                 (:function-redefinition (:closure))))
    (testing (string (first row))
      (ok (equal (oracle-route-violations (first row)) (second row))))))

(in-package "REVERSE/SBCL-TRACE-TESTS/ORACLE-POLICY-RED")
(deftest oracle-policy-wiring-tooth
  (ok (null (oracle-route-violations :qualified)) "QUALIFIED"))

(in-package "REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-GREEN")
(deftest uniqueness-gate-classifies-synthetic-routes
  (multiple-value-bind (actual expected input arguments) (run-contract-case :E01)
    (declare (ignore expected))
    (ok (unique-mutable-graph-p (second actual) input arguments) "REAL-E01"))
  (dolist (row '((:clean ())
                 (:cons-share ((:shared :cons :envelope)))
                 (:string-share ((:shared :string :envelope)))
                 (:vector-share ((:shared :vector :envelope)))
                 (:input-share ((:shared :vector :input)))
                 (:caller-share ((:shared :string :caller)))
                 (:cross-call-share ((:shared :string :cross-call)))))
    (testing (string (first row))
      (ok (equal (sharing-route-violations (first row)) (second row))))))

(in-package "REVERSE/SBCL-TRACE-TESTS/UNIQUENESS-GATE-RED")
(deftest uniqueness-gate-wiring-tooth
  (ok (null (sharing-route-violations :string-share)) "STRING-SHARE"))

(in-package "REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-GREEN")
(deftest static-gate-classifies-synthetic-routes
  (ok (null (production-static-violations)) "CLEAN")
  (dolist (row '((:clean ()) (:case-fold-open (:forbidden-symbol))
                 (:bar-open (:escaped-token)) (:backslash-open (:escaped-token))
                 (:reader-dispatch (:reader-dispatch))
                 (:qualified (:qualified-token))
                 (:in-package-string (:package-form))
                 (:defpackage-use (:package-form))
                 (:defpackage-import (:package-form))
                 (:lookup (:forbidden-symbol))
                 (:network (:forbidden-symbol))))
    (testing (string (first row))
      (ok (equal (static-route-violations (first row)) (second row))))))

(in-package "REVERSE/SBCL-TRACE-TESTS/STATIC-GATE-RED")
(deftest static-gate-wiring-tooth
  (ok (null (static-route-violations :case-fold-open)) "CASE-FOLD-OPEN"))
