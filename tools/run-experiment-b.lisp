;;;; tools/run-experiment-b.lisp - REV-EXPERIMENT-B-01 (S-0030) Deney B koşucusu.
;;;;
;;;; Kullanım (yollar bu dosyanın konumuna göre çözülür):
;;;;
;;;;   sbcl --non-interactive --no-sysinit --no-userinit \
;;;;        --load tools/run-experiment-b.lisp --end-toplevel-options \
;;;;        --profile correctness|measurement --work DIZIN
;;;;
;;;; Sözleşme: contracts/EXPERIMENT-B.md ve governance/DECISIONS.md S-0030.
;;;; - GCC'yi çağıran tek yer bu koşucudur; `reverse/experiment-b` sistemi
;;;;   süreç, dosya veya derleyici çağırmaz. Quicklisp, Rove ve ağ yoktur.
;;;; - Araç zinciri kimliği donmuş değerlerden saparsa hiçbir derleme veya
;;;;   C yürütmesi yapılmaz; sonuç `toolchain-not-run` (exit 3) olur.
;;;; - WORK repo dışında, var olan ve boş bir dizindir; derleyici çıktıları ve
;;;;   girdi/çıktı metinleri yalnız oraya `O_EXCL` ile yazılır.
;;;; - stdout'ta yalnız `REV-EXPB-CHECK/1` satırları ve en sonda tek
;;;;   `REV-EXPB-RUN/1` makbuzu bulunur; derleyici günlüğü stderr'e gider.
;;;; - Koşucu izlenen dosyaları değiştirmez.

(require :asdf)

(defpackage #:reverse-experiment-b-runner
  (:use #:cl))

(in-package #:reverse-experiment-b-runner)

;;; ------------------------------------------------------------------
;;; Donmuş değerler (S-0030)

(defparameter *failure-precedence*
  '("bad-arguments" "dirty-worktree" "git-unavailable" "toolchain-not-run"
    "load-failed" "profile-policy-mismatch" "checks-failed")
  "Kapalı failure-code kümesi; birden çok kusurda ilk gelen seçilir.")

(defparameter *profiles*
  '(("correctness" :correctness (("debug" 3) ("safety" 3) ("speed" 1)))
    ("measurement" :measurement (("debug" 1) ("safety" 2) ("speed" 3)))))

(defparameter *toolchain*
  '(("gcc" "/usr/bin/gcc" "/usr/bin/x86_64-linux-gnu-gcc-13"
     "d32b775cee11c3940d0ae8ca0cac87a0ff7d0506792b036100172134e8c0337c")
    ("cc1" :prog-name "/usr/libexec/gcc/x86_64-linux-gnu/13/cc1"
     "c87315fd12a233defa1fbab18ccec8eb47b621e392e16ecb4dd87d323459df50")
    ("collect2" :prog-name "/usr/libexec/gcc/x86_64-linux-gnu/13/collect2"
     "77af1c438d3cbcc5fd2d3b8341c911146cfa3398fa08e317a1162f53898dba70")
    ("as" :path "/usr/bin/x86_64-linux-gnu-as"
     "63b1b31a8ea86adbbbe209d1de827379be1b2706f32b4b0c23b738b4a531f983")
    ("ld" :path "/usr/bin/x86_64-linux-gnu-ld.bfd"
     "41e1b3cc98a1248d89ed85d25eb2b89cc198e6b84827d4ca0d11c08c57a90426"))
  "(ad kaynak beklenen-truename beklenen-sha256). Kaynak: exact yol,
`:prog-name` (gcc -print-prog-name) veya `:path` (koşucu PATH'inde ilk
çalıştırılabilir).")

(defparameter *gcc* "/usr/bin/gcc")
(defparameter *gcc-version* "13.3.0")
(defparameter *gcc-target* "x86_64-linux-gnu")
(defparameter *sha256sum* "/usr/bin/sha256sum")
(defparameter *sha256sum-version* "sha256sum (GNU coreutils) 9.4")

(defparameter *c-source* "tests/fixtures/experiment-b/floor-div-mod.c")
(defparameter *c-configurations*
  '(("O0" "-O0") ("O2" "-O2"))
  "(ad optimizasyon-bayrağı); argv `gcc-argv` ile kurulur.")

(defparameter *frozen*
  '(:prng (#x7c736bfbfb50f0b2 #x57a2581f0a8378c0 #x0406eae36c1abc65)
    :corpus-count 4396
    :boundary-count 300
    :input-bytes 72466
    :input-sha256 "1844220528920d1d2d75fda020666269513abf671b4e0f6f50635b306a2c5c03"
    :output-bytes 51851
    :output-sha256 "18662314f6b915cb17939d57155e83744b57b78aa72127de9a5d548be77e4ae8"
    :known-answers 15
    :known-wrong 6)
  "Python ile bağımsız türetilmiş korpus ve beklenen çıktı damgaları.")

(defparameter *check-names*
  '("prng-known-vector" "oracle-known-answers" "domain-guard-gates"
    "protocol-parser-gates" "corpus-replay" "lisp-subject-conforms"
    "c-o0-conforms" "c-o2-conforms" "configurations-agree"))

;;; ------------------------------------------------------------------
;;; Koşum durumu ve makbuz

(defvar *failures* '())
(defvar *stage* :args)
(defparameter *stage-failure*
  '((:args . "bad-arguments") (:git . "git-unavailable")
    (:toolchain . "toolchain-not-run") (:load . "load-failed")
    (:policy . "profile-policy-mismatch") (:checks . "checks-failed")))

(defvar *receipt* '())
(defvar *check-results* '())

(defun note-failure (code)
  (assert (member code *failure-precedence* :test #'string=))
  (pushnew code *failures* :test #'string=))

(defun final-failure ()
  (find-if (lambda (code) (member code *failures* :test #'string=))
           *failure-precedence*))

(defun exit-code-for (failure)
  (cond ((null failure) 0)
        ((string= failure "bad-arguments") 2)
        ((string= failure "toolchain-not-run") 3)
        (t 1)))

(defun stamp (key value)
  (setf (getf *receipt* key) value))

(defun escape-value (string)
  "UTF-8 baytlarından [A-Za-z0-9._/:+=,@-] dışındakileri %HH yapar."
  (with-output-to-string (out)
    (loop for byte across (sb-ext:string-to-octets string :external-format :utf-8)
          for char = (code-char byte)
          do (if (and (< byte 128)
                      (or (alphanumericp char) (find char "._/:+=,@-")))
                 (write-char char out)
                 (format out "%~2,'0X" byte)))))

(defun emit-line (tag pairs)
  (format *standard-output* "~&~A~{~C~A~}~%" tag
          (loop for (k v) on pairs by #'cddr
                append (list #\Tab (format nil "~A=~A" k
                                           (escape-value (or v "not-applicable")))))))

;;; ------------------------------------------------------------------
;;; Süreç ve dosya yardımcıları

(defun repo-root ()
  (uiop:pathname-parent-directory-pathname
   (uiop:pathname-directory-pathname *load-truename*)))

(defun run (argv &key directory input output)
  "ARGV'yi kabuk olmadan çalıştırır: (values stdout stderr exit). OUTPUT
verilirse stdout o yeni dosyaya yazılır ve stdout değeri NIL olur."
  (multiple-value-bind (out err code)
      (uiop:run-program argv :directory directory
                             :input input
                             :output (or output :string)
                             :if-output-exists :error
                             :error-output :string
                             :ignore-error-status t)
    (values (if output nil out) err code)))

(defun git (root &rest args)
  (handler-case
      (multiple-value-bind (out err code)
          (run (list* "git" "-C" (namestring root) args))
        (declare (ignore err))
        (values (string-right-trim '(#\Newline) out) code))
    (error () (values nil nil))))

(defun hex-p (string length)
  (and (stringp string) (= (length string) length)
       (every (lambda (c) (find c "0123456789abcdef")) string)))

(defun clean-status-p (status)
  "tools/run-tests.lisp ile aynı kural: yalnız `build/` altındaki ignored
girdilere izin verilir."
  (every (lambda (entry)
           (and (> (length entry) 9) (string= "!! build/" entry :end2 9)))
         (remove "" (uiop:split-string status :separator (string (code-char 0)))
                 :test #'string=)))

(defun file-sha256 (path)
  "PATH'in SHA-256'sı (donmuş sha256sum ile) ya da NIL."
  (multiple-value-bind (out err code)
      (run (list *sha256sum* "--" (namestring path)))
    (declare (ignore err))
    (and (eql code 0) (stringp out) (>= (length out) 64)
         (hex-p (subseq out 0 64) 64)
         (subseq out 0 64))))

(defun first-line (string)
  (and string (subseq string 0 (or (position #\Newline string) (length string)))))

(defun write-new-file (path text)
  (with-open-file (out path :direction :output :if-exists :error
                            :if-does-not-exist :create :external-format :utf-8)
    (write-string text out))
  path)

(defun read-file (path)
  (with-open-file (in path :external-format :utf-8)
    (let ((text (make-string (file-length in))))
      (subseq text 0 (read-sequence text in)))))

(defun copy-octets (from to)
  (with-open-file (in from :element-type '(unsigned-byte 8))
    (with-open-file (out to :direction :output :element-type '(unsigned-byte 8)
                            :if-exists :error :if-does-not-exist :create)
      (let ((buffer (make-array (file-length in) :element-type '(unsigned-byte 8))))
        (read-sequence buffer in)
        (write-sequence buffer out)))))

(defun resolve-on-path (name)
  "Koşucu sürecinin PATH'indeki ilk çalıştırılabilir NAME'in truename'i."
  (dolist (dir (uiop:split-string (or (uiop:getenv "PATH") "") :separator ":"))
    (let ((candidate (and (plusp (length dir))
                          (probe-file (uiop:subpathname
                                       (uiop:ensure-directory-pathname dir) name)))))
      (when candidate
        (return (truename candidate))))))

;;; ------------------------------------------------------------------
;;; Argümanlar

(defun parse-arguments ()
  (let ((args (rest sb-ext:*posix-argv*))
        (flags '(("--profile" . :profile) ("--work" . :work)))
        (result '()))
    (loop while args
          do (let* ((flag (pop args))
                    (value (pop args))
                    (key (cdr (assoc flag flags :test #'string=))))
               (when (or (null key) (null value) (getf result key))
                 (return-from parse-arguments nil))
               (setf (getf result key) value)))
    (and (getf result :profile) (getf result :work) result)))

(defun valid-work-directory (text root)
  "TEXT mutlak, var olan, boş ve repo dışı bir dizinse truename'i."
  (let ((path (and (plusp (length text)) (char= (char text 0) #\/)
                   (uiop:directory-exists-p (uiop:ensure-directory-pathname text)))))
    (when path
      (let ((work (namestring (truename path)))
            (repo (namestring (truename root))))
        (and (null (uiop:directory-files path))
             (null (uiop:subdirectories path))
             (not (and (>= (length work) (length repo))
                       (string= repo work :end2 (length repo))))
             (truename path))))))

;;; ------------------------------------------------------------------
;;; Araç zinciri kimliği

(defun toolchain-identity ()
  "Gözlenen kimliği damgalar; her şey donmuş değerlere eşitse T."
  (let ((ok t))
    (let ((version (first-line (run (list *sha256sum* "--version")))))
      (stamp :sha256sum-version version)
      (unless (and (probe-file *sha256sum*) (equal version *sha256sum-version*))
        (setf ok nil)))
    (unless ok
      (return-from toolchain-identity nil))
    (dolist (entry *toolchain*)
      (destructuring-bind (name source expected-path expected-sha) entry
        (let* ((found (cond ((stringp source) (probe-file source))
                            ((eq source :prog-name)
                             (let ((p (first-line
                                       (run (list *gcc* (format nil "-print-prog-name=~A"
                                                                name))))))
                               (and p (char= (char p 0) #\/) (probe-file p))))
                            ((eq source :path) (resolve-on-path name))))
               (path (and found (namestring (truename found))))
               (sha (and path (file-sha256 path))))
          (stamp (intern (format nil "~:@(~A-resolved~)" name) :keyword) path)
          (stamp (intern (format nil "~:@(~A-sha256~)" name) :keyword) sha)
          (unless (and (equal path expected-path) (equal sha expected-sha))
            (setf ok nil)))))
    (let ((version (first-line (run (list *gcc* "-dumpfullversion"))))
          (target (first-line (run (list *gcc* "-dumpmachine")))))
      (stamp :gcc-version version)
      (stamp :gcc-target target)
      (unless (and (equal version *gcc-version*) (equal target *gcc-target*))
        (setf ok nil)))
    (let ((libc (probe-file "/lib/x86_64-linux-gnu/libc.so.6")))
      ;; Gözlemsel; kapı değildir.
      (stamp :libc-resolved (and libc (namestring (truename libc))))
      (stamp :libc-sha256 (and libc (file-sha256 libc))))
    ok))

(defun gcc-argv (flag output)
  (list *gcc* "-std=c11" flag "-Wall" "-Wextra" "-Werror" "-pedantic-errors"
        "-o" output "floor-div-mod.c"))

;;; ------------------------------------------------------------------
;;; Denetimler

(defun sym (name)
  (or (find-symbol name "REVERSE-EXPERIMENT-B")
      (error "REVERSE-EXPERIMENT-B::~A bulunamadı." name)))

(defun val (name) (symbol-value (sym name)))
(defun call (name &rest args) (apply (symbol-function (sym name)) args))

(defun record-check (name ok detail)
  (push (list name ok) *check-results*)
  (emit-line "REV-EXPB-CHECK/1"
             (list "name" name "result" (if ok "ok" "fail") "detail" detail)))

(defmacro check (name &body body)
  "BODY (values ok detail) döndürür; hata `fail` sayılır."
  `(multiple-value-bind (ok detail)
       (handler-case (progn ,@body)
         (serious-condition (c)
           (values nil (format nil "error:~A" (type-of c)))))
     (record-check ,name ok detail)
     ok))

(defun kat-input-text ()
  (call "GUARDED-INPUT-TEXT"
        (mapcar (lambda (k) (list (first k) (second k))) (val "*KNOWN-ANSWERS*"))))

(defun kat-matches-p (results)
  (and (= (length results) (length (val "*KNOWN-ANSWERS*")))
       (every (lambda (k pair) (and (= (third k) (first pair)) (= (fourth k) (second pair))))
              (val "*KNOWN-ANSWERS*") results)))

(defun conforms-p (tuples results)
  (and (= (length tuples) (length results))
       (every (lambda (tuple pair)
                (call "CONTRACT-HOLDS-P" (first tuple) (second tuple)
                      (first pair) (second pair)))
              tuples results)))

(defun run-c-configuration (work name flag input-path kat-path)
  "Derler ve iki kez çalıştırır. (values ok detail output-path)."
  (let* ((exe (format nil "floor-div-mod-~A" name))
         (argv (gcc-argv flag exe)))
    (stamp (intern (format nil "C-ARGV-~A" name) :keyword) (format nil "~{~A~^ ~}" argv))
    (multiple-value-bind (out err code) (run argv :directory work)
      (unless (and (eql code 0) (equal out "") (equal err ""))
        (return-from run-c-configuration (values nil "compile-failed" nil))))
    (stamp (intern (format nil "BINARY-~A-SHA256" name) :keyword)
           (file-sha256 (merge-pathnames exe work)))
    (let ((kat-out (merge-pathnames (format nil "kat-c-~A.txt" name) work))
          (corpus-out (merge-pathnames (format nil "out-c-~A.txt" name) work))
          (tuples (call "BUILD-CORPUS")))
      (dolist (pair (list (cons kat-path kat-out) (cons input-path corpus-out)))
        (multiple-value-bind (out err code)
            (run (list (format nil "./~A" exe)) :directory work
                 :input (car pair) :output (cdr pair))
          (declare (ignore out))
          (unless (and (eql code 0) (equal err ""))
            (return-from run-c-configuration
              (values nil (format nil "run-exit-~A" code) nil)))))
      (let ((kat (call "PARSE-OUTPUT" (read-file kat-out) (length (val "*KNOWN-ANSWERS*"))))
            (results (call "PARSE-OUTPUT" (read-file corpus-out) (length tuples)))
            (sha (file-sha256 corpus-out)))
        (stamp (intern (format nil "OUT-C-~A-SHA256" name) :keyword) sha)
        (cond ((not (kat-matches-p kat)) (values nil "known-answer-mismatch" nil))
              ((not (conforms-p tuples results)) (values nil "contract-violated" nil))
              ((not (equal sha (getf *frozen* :output-sha256)))
               (values nil "output-sha256-mismatch" nil))
              (t (values t "ok" corpus-out)))))))

(defun run-checks (work root)
  (let ((input-path nil) (kat-path nil) (outputs '()))
    (check "prng-known-vector"
      (let ((state (val "*SEED*")) (outs '()))
        (dotimes (i 3)
          (declare (ignorable i))
          (multiple-value-bind (o s) (call "SPLITMIX64-NEXT" state)
            (push o outs) (setf state s)))
        (if (equal (nreverse outs) (getf *frozen* :prng))
            (values t "ok")
            (values nil "vector-mismatch"))))
    (check "oracle-known-answers"
      (let ((kat (val "*KNOWN-ANSWERS*")) (wrong (val "*KNOWN-WRONG*")))
        (cond ((/= (length kat) (getf *frozen* :known-answers)) (values nil "kat-count"))
              ((/= (length wrong) (getf *frozen* :known-wrong)) (values nil "wrong-count"))
              ((notevery (lambda (k) (apply (symbol-function (sym "CONTRACT-HOLDS-P")) k)) kat)
               (values nil "known-answer-rejected"))
              ((some (lambda (k) (apply (symbol-function (sym "CONTRACT-HOLDS-P")) k)) wrong)
               (values nil "known-wrong-accepted"))
              (t (values t "ok")))))
    (check "domain-guard-gates"
      (let ((bad (find-if-not
                  (lambda (probe)
                    (destructuring-bind (x d expected) probe
                      (and (equal (call "DOMAIN-VIOLATION" x d) expected)
                           (if expected
                               (handler-case (progn (call "GUARDED-INPUT-TEXT" (list (list x d)))
                                                    nil)
                                 (error (c)
                                   (and (typep c (sym "DOMAIN-REJECTED"))
                                        (equal (call "DOMAIN-REJECTED-CODE" c) expected))))
                               (stringp (call "GUARDED-INPUT-TEXT" (list (list x d))))))))
                  (val "*GUARD-PROBES*"))))
        (if bad (values nil (format nil "probe:~S" bad)) (values t "ok"))))
    (check "protocol-parser-gates"
      (let ((bad (find-if-not
                  (lambda (probe)
                    (destructuring-bind (text count expected) probe
                      (handler-case (equal (call "PARSE-OUTPUT" text count) expected)
                        (error (c)
                          (and (stringp expected) (typep c (sym "PROTOCOL-ERROR"))
                               (equal (call "PROTOCOL-ERROR-CODE" c) expected))))))
                  (val "*PARSER-PROBES*"))))
        (if bad (values nil (format nil "probe:~S" (first bad))) (values t "ok"))))
    (check "corpus-replay"
     (block corpus
      (let ((a (call "BUILD-CORPUS")) (b (call "BUILD-CORPUS")))
        (stamp :corpus-count (princ-to-string (length a)))
        (cond ((not (equal a b)) (values nil "nondeterministic"))
              ((/= (length a) (getf *frozen* :corpus-count)) (values nil "count"))
              (t
               (let ((text (handler-case (call "GUARDED-INPUT-TEXT" a)
                             (error (c)
                               (return-from corpus
                                 (values nil (format nil "domain-rejected:~A"
                                                     (ignore-errors
                                                      (call "DOMAIN-REJECTED-CODE" c)))))))))
                 (setf kat-path (write-new-file (merge-pathnames "kat-input.txt" work)
                                                (kat-input-text)))
                 (setf input-path (write-new-file (merge-pathnames "input.txt" work) text))
                 (let ((sha (file-sha256 input-path))
                       (bytes (length (sb-ext:string-to-octets text :external-format :utf-8))))
                   (stamp :input-sha256 sha)
                   (if (and (= bytes (getf *frozen* :input-bytes))
                            (equal sha (getf *frozen* :input-sha256)))
                       (values t "ok")
                       (values nil "input-mismatch")))))))))
    (check "lisp-subject-conforms"
      (if (null input-path)
          (values nil "input-not-built")
          (let* ((tuples (call "BUILD-CORPUS"))
                 (results (mapcar (lambda (tuple)
                                    (multiple-value-list
                                     (call "LISP-FLOOR-DIV-MOD" (first tuple) (second tuple))))
                                  tuples))
                 (kat (mapcar (lambda (k)
                                (multiple-value-list (call "LISP-FLOOR-DIV-MOD" (first k) (second k))))
                              (val "*KNOWN-ANSWERS*")))
                 (path (write-new-file (merge-pathnames "out-lisp.txt" work)
                                       (call "SERIALIZE-RESULTS" results)))
                 (sha (file-sha256 path)))
            (stamp :out-lisp-sha256 sha)
            (cond ((not (kat-matches-p kat)) (values nil "known-answer-mismatch"))
                  ((not (conforms-p tuples results)) (values nil "contract-violated"))
                  ((not (equal sha (getf *frozen* :output-sha256)))
                   (values nil "output-sha256-mismatch"))
                  (t (push path outputs) (values t "ok"))))))
    (copy-octets (uiop:subpathname root *c-source*) (merge-pathnames "floor-div-mod.c" work))
    (stamp :c-source-sha256 (file-sha256 (merge-pathnames "floor-div-mod.c" work)))
    (dolist (configuration *c-configurations*)
      (destructuring-bind (name flag) configuration
        (check (format nil "c-~(~A~)-conforms" name)
          (if (null input-path)
              (values nil "input-not-built")
              (multiple-value-bind (ok detail path)
                  (run-c-configuration work name flag input-path kat-path)
                (when path (push path outputs))
                (values ok detail))))))
    (check "configurations-agree"
      (if (/= (length outputs) 3)
          (values nil "missing-output")
          (let ((texts (mapcar #'read-file outputs)))
            (if (every (lambda (text) (string= text (first texts))) (rest texts))
                (values t "ok")
                (values nil "outputs-differ")))))))

;;; ------------------------------------------------------------------
;;; Akış

(defun run-experiment ()
  (setf *stage* :args)
  (let* ((root (repo-root))
         (args (parse-arguments))
         (profile-entry (and args (assoc (getf args :profile) *profiles* :test #'string=)))
         (work (and args (valid-work-directory (getf args :work) root))))
    (stamp :profile (and profile-entry (first profile-entry)))
    (unless (and args profile-entry work)
      (format *error-output* "~&Kullanım: sbcl --non-interactive --no-sysinit --no-userinit ~
--load tools/run-experiment-b.lisp --end-toplevel-options --profile ~
correctness|measurement --work BOŞ-REPO-DIŞI-DİZİN~%")
      (note-failure "bad-arguments")
      (return-from run-experiment))
    (stamp :work (namestring work))
    (setf *stage* :git)
    (multiple-value-bind (head code) (git root "rev-parse" "--verify" "HEAD")
      (if (and (eql code 0) (hex-p head 40))
          (stamp :exact-commit head)
          (progn (note-failure "git-unavailable") (return-from run-experiment))))
    (multiple-value-bind (status code)
        (git root "status" "--porcelain" "-z" "--untracked-files=all" "--ignored")
      (cond ((not (eql code 0))
             (note-failure "git-unavailable") (return-from run-experiment))
            ((not (clean-status-p status))
             (note-failure "dirty-worktree") (return-from run-experiment))))
    (setf *stage* :toolchain)
    (unless (toolchain-identity)
      (note-failure "toolchain-not-run")
      (return-from run-experiment))
    (setf *stage* :load)
    (let ((profile-name (first profile-entry))
          (profile-key (second profile-entry))
          (qualities (third profile-entry)))
      (asdf:initialize-source-registry
       `(:source-registry
         (:directory ,root)
         (:directory ,(uiop:subpathname root "tests/policy-probe/"))
         :ignore-inherited-configuration))
      (asdf:initialize-output-translations
       `(:output-translations
         (t (,(uiop:subpathname root (format nil "build/fasl/expb-~A/" profile-name))
             :**/ :*.*.*))
         :ignore-inherited-configuration))
      (stamp :fasl-cache-directory (format nil "build/fasl/expb-~A/" profile-name))
      (handler-case
          (progn
            (asdf:find-system "reverse/experiment-b")
            (setf (symbol-value (find-symbol "*REVERSE-COMPILE-PROFILE*" "ASDF-USER"))
                  profile-key)
            ;; Derleyici günlüğü stdout'u kirletmesin: stdout yalnız kanıt satırlarıdır.
            (let ((*standard-output* *error-output*))
              (asdf:load-system "reverse/experiment-b" :force '("reverse/experiment-b"))))
        (serious-condition (c)
          (format *error-output* "~&reverse-experiment-b: yükleme hatası: ~A~%" c)
          (note-failure "load-failed")
          (return-from run-experiment)))
      (stamp :seed (format nil "0x~16,'0X" (val "*SEED*")))
      (stamp :trials (princ-to-string (val "*SAMPLE-TRIALS*")))
      (setf *stage* :policy)
      (let ((policy (val "*SUBJECT-COMPILE-POLICY*")))
        (stamp :subject-policy
               (format nil "~{~A~^,~}"
                       (mapcar (lambda (q) (format nil "~A:~D" (first q) (second q)))
                               (remove-if-not (lambda (q) (assoc (first q) qualities
                                                                  :test #'string=))
                                              policy))))
        (unless (every (lambda (q)
                         (eql (second (assoc (first q) policy :test #'string=)) (second q)))
                       qualities)
          (note-failure "profile-policy-mismatch")
          (return-from run-experiment)))
      (setf *stage* :checks)
      (run-checks work root)
      (unless (every #'second *check-results*)
        (note-failure "checks-failed")))))

(defun emit-receipt ()
  (let* ((failure (final-failure))
         (code (exit-code-for failure))
         (r *receipt*)
         (failed (mapcar #'first (remove-if #'second (reverse *check-results*)))))
    (emit-line
     "REV-EXPB-RUN/1"
     (list "run-id" (format nil "expb-~D" (sb-unix:unix-getpid))
           "exact-commit" (getf r :exact-commit)
           "sbcl-version" (lisp-implementation-version)
           "platform" (format nil "~A/~A/~A" (software-type) (software-version)
                              (machine-type))
           "profile" (getf r :profile)
           "fasl-cache-directory" (getf r :fasl-cache-directory)
           "subject-policy" (getf r :subject-policy)
           "seed" (getf r :seed)
           "trials" (getf r :trials)
           "corpus-count" (getf r :corpus-count)
           "input-sha256" (getf r :input-sha256)
           "expected-output-sha256" (getf *frozen* :output-sha256)
           "sha256sum-version" (getf r :sha256sum-version)
           "gcc-requested" *gcc*
           "gcc-resolved" (getf r :gcc-resolved)
           "gcc-sha256" (getf r :gcc-sha256)
           "gcc-version" (getf r :gcc-version)
           "gcc-target" (getf r :gcc-target)
           "cc1-sha256" (getf r :cc1-sha256)
           "collect2-sha256" (getf r :collect2-sha256)
           "as-resolved" (getf r :as-resolved)
           "as-sha256" (getf r :as-sha256)
           "ld-resolved" (getf r :ld-resolved)
           "ld-sha256" (getf r :ld-sha256)
           "libc-resolved" (getf r :libc-resolved)
           "libc-sha256" (getf r :libc-sha256)
           "c-source-sha256" (getf r :c-source-sha256)
           "c-argv-o0" (getf r :c-argv-o0)
           "c-argv-o2" (getf r :c-argv-o2)
           "binary-o0-sha256" (getf r :binary-o0-sha256)
           "binary-o2-sha256" (getf r :binary-o2-sha256)
           "out-lisp-sha256" (getf r :out-lisp-sha256)
           "out-c-o0-sha256" (getf r :out-c-o0-sha256)
           "out-c-o2-sha256" (getf r :out-c-o2-sha256)
           "checks-run" (princ-to-string (length *check-results*))
           "failed-checks" (and failed (format nil "~{~A~^,~}" failed))
           "exit-code" (princ-to-string code)
           "failure-code" failure))
    code))

(defun main ()
  (handler-case (run-experiment)
    (serious-condition (c)
      (format *error-output* "~&reverse-experiment-b: beklenmeyen hata (~(~A~)): ~A~%"
              *stage* c)
      (note-failure (cdr (assoc *stage* *stage-failure*)))))
  (when (and (null *failures*) (/= (length *check-results*) (length *check-names*)))
    (note-failure "checks-failed"))
  (let ((code (emit-receipt)))
    (finish-output *standard-output*)
    (finish-output *error-output*)
    (sb-ext:exit :code code :abort t)))

(main)
