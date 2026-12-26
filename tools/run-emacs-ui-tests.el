;;; run-emacs-ui-tests.el --- Isolated reverse UI runner -*- lexical-binding: t; -*-

;;; Code:

(define-error 'reverse-ui-runner-error "Reverse UI runner error")
(define-error 'reverse-ui-trace-parse-error "Reverse UI trace parse error")

(defconst reverse-ui-runner--tests
  '(reverse-ui/scratch-isolation
    reverse-ui/public-commands
    reverse-ui/report-content
    reverse-ui/evidence-content
    reverse-ui/raw-sha256
    reverse-ui/strict-utf8-positive-controls
    reverse-ui/read-only
    reverse-ui/normal-mode-hooks
    reverse-ui/no-file-hooks
    reverse-ui/local-eval-inert
    reverse-ui/rejects-symlink
    reverse-ui/precedence-symlink-directory
    reverse-ui/precedence-symlink-oversize
    reverse-ui/rejects-broken-symlink
    reverse-ui/rejects-nonregular
    reverse-ui/rejects-missing
    reverse-ui/rejects-remote
    reverse-ui/rejects-unsupported-kind
    reverse-ui/rejects-noncanonical-parent
    reverse-ui/size-boundary
    reverse-ui/rejects-too-large
    reverse-ui/rejects-invalid-utf8
    reverse-ui/read-failed-seam
    reverse-ui/changed-during-read-seam
    reverse-ui/precedence-unsupported-remote
    reverse-ui/precedence-remote-missing
    reverse-ui/display-preserves-selection
    reverse-ui/fresh-buffer-collision
    reverse-ui/quit-is-local
    reverse-ui/header-percent-escape
    reverse-ui/error-code-coverage-gate))

(defconst reverse-ui-runner--trace-cases
  '(E29-G1 E29-G2 E31-G1 M1 M2 M3 M4 M5 M6 M7 M8))

(defvar reverse-ui-runner--run-id
  (format "run-%s-%d" (format-time-string "%Y%m%dT%H%M%SZ" nil t)
          (emacs-pid)))
(defvar reverse-ui-runner--repo nil)
(defvar reverse-ui-runner--work nil)
(defvar reverse-ui-runner--trace-root nil)
(defvar reverse-ui-runner--commit "not-applicable")
(defvar reverse-ui-runner--emacs-requested "not-applicable")
(defvar reverse-ui-runner--emacs-resolved "not-applicable")
(defvar reverse-ui-runner--emacs-sha256 "not-applicable")
(defvar reverse-ui-runner--emacs-version "not-applicable")
(defvar reverse-ui-runner--system-configuration "not-applicable")
(defvar reverse-ui-runner--ert-path "not-applicable")
(defvar reverse-ui-runner--ert-sha256 "not-applicable")
(defvar reverse-ui-runner--ert-native-path "not-applicable")
(defvar reverse-ui-runner--ert-native-sha256 "not-applicable")
(defvar reverse-ui-runner--report-bytes "not-applicable")
(defvar reverse-ui-runner--report-sha256 "not-applicable")
(defvar reverse-ui-runner--evidence-bytes "not-applicable")
(defvar reverse-ui-runner--evidence-sha256 "not-applicable")
(defvar reverse-ui-runner--tests-run 0)
(defvar reverse-ui-runner--tests-ok 0)
(defvar reverse-ui-runner--tests-failed 0)
(defvar reverse-ui-runner--unexpected-tests 0)
(defvar reverse-ui-runner--git-counter 0)

(defun reverse-ui-runner--fail (code exit)
  (signal 'reverse-ui-runner-error (list code exit)))

(defun reverse-ui-runner--utf8-bytes (string)
  (encode-coding-string (format "%s" string) 'utf-8-unix))

(defun reverse-ui-runner--unreserved-p (byte)
  (or (and (<= ?A byte) (<= byte ?Z))
      (and (<= ?a byte) (<= byte ?z))
      (and (<= ?0 byte) (<= byte ?9))
      (memq byte '(?- ?. ?_ ?~))))

(defun reverse-ui-runner--encode (value)
  (let* ((bytes (reverse-ui-runner--utf8-bytes value))
         (index 0)
         pieces)
    (if (= (length bytes) 0)
        (error "empty receipt value")
      (while (< index (length bytes))
        (let ((byte (aref bytes index)))
          (push (if (reverse-ui-runner--unreserved-p byte)
                    (char-to-string byte)
                  (format "%%%02X" byte))
                pieces))
        (setq index (1+ index)))
      (apply #'concat (nreverse pieces)))))

(defun reverse-ui-runner--line (prefix fields)
  (princ prefix)
  (dolist (field fields)
    (princ "\t")
    (princ (car field))
    (princ "=")
    (princ (reverse-ui-runner--encode (cdr field))))
  (princ "\n"))

(defun reverse-ui-runner--receipt (exit failure)
  (reverse-ui-runner--line
   "REV-EMACS-UI-RUN/1"
   `(("run-id" . ,reverse-ui-runner--run-id)
     ("exact-commit" . ,reverse-ui-runner--commit)
     ("emacs-requested" . ,reverse-ui-runner--emacs-requested)
     ("emacs-resolved" . ,reverse-ui-runner--emacs-resolved)
     ("emacs-sha256" . ,reverse-ui-runner--emacs-sha256)
     ("emacs-version" . ,reverse-ui-runner--emacs-version)
     ("system-configuration" . ,reverse-ui-runner--system-configuration)
     ("ert-path" . ,reverse-ui-runner--ert-path)
     ("ert-sha256" . ,reverse-ui-runner--ert-sha256)
     ("ert-native-path" . ,reverse-ui-runner--ert-native-path)
     ("ert-native-sha256" . ,reverse-ui-runner--ert-native-sha256)
     ("home" . "home/")
     ("user-emacs-directory" . "init/")
     ("work" . ,(or reverse-ui-runner--work "not-applicable"))
     ("report-bytes" . ,(format "%s" reverse-ui-runner--report-bytes))
     ("report-sha256" . ,reverse-ui-runner--report-sha256)
     ("evidence-bytes" . ,(format "%s" reverse-ui-runner--evidence-bytes))
     ("evidence-sha256" . ,reverse-ui-runner--evidence-sha256)
     ("tests-run" . ,(number-to-string reverse-ui-runner--tests-run))
     ("tests-ok" . ,(number-to-string reverse-ui-runner--tests-ok))
     ("tests-failed" . ,(number-to-string reverse-ui-runner--tests-failed))
     ("unexpected-tests" . ,(number-to-string
                               reverse-ui-runner--unexpected-tests))
     ("exit-code" . ,(number-to-string exit))
     ("failure-code" . ,failure))))

(defun reverse-ui-runner--finish (exit failure)
  (reverse-ui-runner--receipt exit failure)
  (kill-emacs exit))

(defun reverse-ui-runner--parse-arguments ()
  (let ((arguments command-line-args-left)
        repo work trace-root)
    (when (equal (car arguments) "--")
      (setq arguments (cdr arguments)))
    (while arguments
      (let ((option (pop arguments)))
        (unless arguments
          (reverse-ui-runner--fail "bad-arguments" 2))
        (let ((value (pop arguments)))
          (cond
           ((and (string= option "--repo") (null repo))
            (setq repo value))
           ((and (string= option "--work") (null work))
            (setq work value))
           ((and (string= option "--trace-validate") (null trace-root))
            (setq trace-root value))
           (t (reverse-ui-runner--fail "bad-arguments" 2))))))
    (setq command-line-args-left nil)
    (unless (and repo work (file-name-absolute-p repo)
                 (file-name-absolute-p work)
                 (file-directory-p repo) (file-directory-p work))
      (reverse-ui-runner--fail "bad-arguments" 2))
    (setq repo (file-name-as-directory (file-truename repo))
          work (file-name-as-directory (file-truename work)))
    (when (or (string-prefix-p repo work) (string-prefix-p work repo))
      (reverse-ui-runner--fail "bad-arguments" 2))
    (setq reverse-ui-runner--repo repo
          reverse-ui-runner--work work
          reverse-ui-runner--trace-root trace-root)))

(defun reverse-ui-runner--work-start-valid-p ()
  (let ((top (sort (directory-files reverse-ui-runner--work nil
                                    directory-files-no-dot-files-regexp)
                   #'string<)))
    (and (equal top '("autosave" "backup" "home" "init" "tmp"))
         (let ((init (expand-file-name "init/" reverse-ui-runner--work)))
           (let ((entries (directory-files init nil
                                           directory-files-no-dot-files-regexp)))
             (or (null entries) (equal entries '("eln-cache")))))
         (null (directory-files (expand-file-name "home/"
                                                  reverse-ui-runner--work)
                                nil directory-files-no-dot-files-regexp))
         (null (directory-files (expand-file-name "tmp/"
                                                  reverse-ui-runner--work)
                                nil directory-files-no-dot-files-regexp))
         (null (directory-files (expand-file-name "backup/"
                                                  reverse-ui-runner--work)
                                nil directory-files-no-dot-files-regexp))
         (null (directory-files (expand-file-name "autosave/"
                                                  reverse-ui-runner--work)
                                nil directory-files-no-dot-files-regexp)))))

(defun reverse-ui-runner--configure-isolation ()
  (let* ((work reverse-ui-runner--work)
         (init (expand-file-name "init/" work))
         (eln (expand-file-name "eln-cache/" init))
         system-eln)
    (setq user-emacs-directory (expand-file-name "init/" work))
    (setq package-user-dir (expand-file-name "elpa/" init))
    (when (boundp 'native-comp-eln-load-path)
      (dolist (entry native-comp-eln-load-path)
        (when (and (stringp entry)
                   (or (string-prefix-p "/usr/" entry)
                       (string-prefix-p "/snap/" entry)))
          (push entry system-eln)))
      (setq native-comp-eln-load-path
            (cons eln (delete-dups (nreverse system-eln)))))
    (setq temporary-file-directory (expand-file-name "tmp/" work)
          custom-file (expand-file-name "custom.el" work)
          backup-directory-alist
          `(("." . ,(expand-file-name "backup/" work)))
          auto-save-file-name-transforms
          `((".*" ,(expand-file-name "autosave/" work) t))
          auto-save-list-file-prefix
          (expand-file-name "autosave/.saves-" work)
          recentf-save-file (expand-file-name "recentf" work)
          tramp-persistency-file-name (expand-file-name "tramp" work)
          url-configuration-directory (expand-file-name "url/" work)
          url-cookie-file (expand-file-name "url/cookies" work)
          abbrev-file-name (expand-file-name "abbrev_defs" work)
          save-place-file (expand-file-name "places" work)
          bookmark-default-file (expand-file-name "bookmarks" work)
          project-list-file (expand-file-name "projects" work)
          inhibit-default-init t
          inhibit-startup-screen t
          create-lockfiles nil)
    (let ((prefix (file-name-as-directory work))
          (candidates
           (append
            (list user-emacs-directory package-user-dir
                  temporary-file-directory custom-file
                  (cdar backup-directory-alist)
                  (cadar auto-save-file-name-transforms)
                  auto-save-list-file-prefix recentf-save-file
                  tramp-persistency-file-name url-configuration-directory
                  url-cookie-file abbrev-file-name save-place-file
                  bookmark-default-file project-list-file)
            (when (boundp 'native-comp-eln-load-path)
              (list (car native-comp-eln-load-path))))))
      (unless (catch 'invalid
                (dolist (candidate candidates t)
                  (unless (and (stringp candidate)
                               (string-prefix-p prefix candidate))
                    (throw 'invalid nil))))
        (reverse-ui-runner--fail "isolation-failed" 1)))))

(defun reverse-ui-runner--raw-file (path)
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally path)
    (buffer-string)))

(defun reverse-ui-runner--file-sha256 (path)
  (secure-hash 'sha256 (reverse-ui-runner--raw-file path)))

(defun reverse-ui-runner--git-call (&rest arguments)
  (let ((buffer (generate-new-buffer " *reverse-ui-git*"))
        (stderr-path
         (expand-file-name
          (format "tmp/git-%d.stderr"
                  (setq reverse-ui-runner--git-counter
                        (1+ reverse-ui-runner--git-counter)))
          reverse-ui-runner--work))
        status output)
    (unwind-protect
        (progn
          (setq status
                (apply #'call-process "/usr/bin/git" nil
                       (list buffer stderr-path) nil
                       "--no-optional-locks" "-C" reverse-ui-runner--repo
                       arguments))
          (setq output (with-current-buffer buffer (buffer-string)))
          (list status output
                (if (file-exists-p stderr-path)
                    (reverse-ui-runner--raw-file stderr-path)
                  "")))
      (when (buffer-live-p buffer) (kill-buffer buffer)))))

(defun reverse-ui-runner--git-gate ()
  (let ((head (reverse-ui-runner--git-call "rev-parse" "HEAD"))
        status)
    (unless (and (integerp (car head)) (= (car head) 0)
                 (string= (nth 2 head) ""))
      (reverse-ui-runner--fail "git-unavailable" 3))
    (setq reverse-ui-runner--commit
          (replace-regexp-in-string "[\r\n]+\\'" "" (nth 1 head)))
    (unless (string-match-p "\\`[0-9a-f]\\{40\\}\\'"
                            reverse-ui-runner--commit)
      (reverse-ui-runner--fail "git-unavailable" 3))
    (setq status (reverse-ui-runner--git-call
                  "status" "--porcelain=v1" "--untracked-files=all"))
    (unless (and (integerp (car status)) (= (car status) 0)
                 (string= (nth 2 status) ""))
      (reverse-ui-runner--fail "git-unavailable" 3))
    (unless (string= (nth 1 status) "")
      (reverse-ui-runner--fail "dirty-worktree" 3))))

(defun reverse-ui-runner--requested-emacs ()
  (expand-file-name invocation-name invocation-directory))

(defun reverse-ui-runner--toolchain-gate ()
  (let* ((requested (reverse-ui-runner--requested-emacs))
         (resolved (file-truename requested))
         (sha (reverse-ui-runner--file-sha256 resolved))
         (version emacs-version)
         (ert-library (locate-library "ert"))
         expected-ert expected-ert-sha toolchain)
    (setq toolchain
          (cond
           ((string= requested "/usr/bin/emacs") 'E29)
           ((string= requested "/snap/emacs/4389/usr/bin/emacs-31.1") 'E31)
           (t nil)))
    (unless (and toolchain (string= system-configuration
                                    "x86_64-pc-linux-gnu"))
      (reverse-ui-runner--fail "toolchain-not-run" 3))
    (if (eq toolchain 'E29)
        (unless (and (string= resolved "/usr/bin/emacs-gtk")
                     (string= sha
                              "1dec6071171d507fc1f6ee187da9dd1016a325f05cd51b12022a3577fb9b7836")
                     (string= version "29.3"))
          (reverse-ui-runner--fail "toolchain-not-run" 3))
      (unless (and (string= resolved
                            "/snap/emacs/4389/usr/bin/emacs-31.1")
                   (string= sha
                            "00680e9b6acccb756b444edf4f8c775ea2f630ccab3081bb740cfc36f8cb121c")
                   (string= version "31.1"))
        (reverse-ui-runner--fail "toolchain-not-run" 3)))
    (setq expected-ert
          (if (eq toolchain 'E29)
              "/usr/share/emacs/29.3/lisp/emacs-lisp/ert.elc"
            "/snap/emacs/4389/usr/share/emacs/31.1/lisp/emacs-lisp/ert.elc")
          expected-ert-sha
          (if (eq toolchain 'E29)
              "01ba69199431632139a2af504d5c79ca31fd29df247d9cbfbc52cbf9a53bfa85"
            "cf7888b81b390c966b695049e3465c7f0df051896aed799d99630e55350b37b3"))
    (unless ert-library
      (reverse-ui-runner--fail "toolchain-not-run" 3))
    (setq ert-library (file-truename ert-library))
    (unless (and (string= ert-library expected-ert)
                 (string= (reverse-ui-runner--file-sha256 ert-library)
                          expected-ert-sha))
      (reverse-ui-runner--fail "toolchain-not-run" 3))
    (condition-case nil
        (require 'ert)
      (error (reverse-ui-runner--fail "toolchain-not-run" 3)))
    (let ((function (symbol-function 'ert-run-tests-batch)))
      (if (eq toolchain 'E29)
          (when (subr-native-elisp-p function)
            (reverse-ui-runner--fail "toolchain-not-run" 3))
        (unless (subr-native-elisp-p function)
          (reverse-ui-runner--fail "toolchain-not-run" 3))
        (let* ((unit (subr-native-comp-unit function))
               (native (and unit (native-comp-unit-file unit)))
               (native (and native (file-truename native))))
          (unless (and native
                       (string= native
                                "/snap/emacs/4389/usr/lib/emacs/31.1/native-lisp/31.1-04dac2da/ert-786c6677-8f6a8c27.eln")
                       (string= (reverse-ui-runner--file-sha256 native)
                                "1e51c627409d147a12ced3cf05fa7a82584040cac4e2e60e2677af46da048857"))
            (reverse-ui-runner--fail "toolchain-not-run" 3))
          (setq reverse-ui-runner--ert-native-path native
                reverse-ui-runner--ert-native-sha256
                (reverse-ui-runner--file-sha256 native)))))
    (setq reverse-ui-runner--emacs-requested requested
          reverse-ui-runner--emacs-resolved resolved
          reverse-ui-runner--emacs-sha256 sha
          reverse-ui-runner--emacs-version version
          reverse-ui-runner--system-configuration system-configuration
          reverse-ui-runner--ert-path ert-library
          reverse-ui-runner--ert-sha256 expected-ert-sha)))

(defun reverse-ui-runner--fixture-gate ()
  (let* ((report (expand-file-name "tests/fixtures/emacs-ui/report.md"
                                   reverse-ui-runner--repo))
         (evidence (expand-file-name "tests/fixtures/emacs-ui/evidence.json"
                                     reverse-ui-runner--repo))
         (report-raw (reverse-ui-runner--raw-file report))
         (evidence-raw (reverse-ui-runner--raw-file evidence)))
    (setq reverse-ui-runner--report-bytes (length report-raw)
          reverse-ui-runner--report-sha256 (secure-hash 'sha256 report-raw)
          reverse-ui-runner--evidence-bytes (length evidence-raw)
          reverse-ui-runner--evidence-sha256 (secure-hash 'sha256 evidence-raw))
    (unless (and (= reverse-ui-runner--report-bytes 97)
                 (string= reverse-ui-runner--report-sha256
                          "b8247c29791aa07841837c6c968720760f423d072a99de43f343827856429f61")
                 (= reverse-ui-runner--evidence-bytes 979)
                 (string= reverse-ui-runner--evidence-sha256
                          "363bc026c72f0e737a9c4bd45a087a99aca4b9b2f68d44dd836e709ee1c47fd4"))
      (reverse-ui-runner--fail "fixture-mismatch" 1))
    (let (object)
      (condition-case nil
          (progn
            (require 'json)
            (setq object
                  (json-parse-string
                   (decode-coding-string evidence-raw 'utf-8-unix)
                   :object-type 'alist)))
        (error (reverse-ui-runner--fail "fixture-mismatch" 1)))
      (unless (string= (alist-get 'format object)
                       "reverse-review-package/1")
        (reverse-ui-runner--fail "fixture-mismatch" 1)))))

(defun reverse-ui-runner--load-tests ()
  (setq reverse-ui-test-repo reverse-ui-runner--repo
        reverse-ui-test-work reverse-ui-runner--work)
  (condition-case nil
      (progn
        (load (expand-file-name "integrations/emacs/reverse-ui.el"
                                reverse-ui-runner--repo)
              nil nil t)
        (load (expand-file-name "tests/emacs/reverse-ui-tests.el"
                                reverse-ui-runner--repo)
              nil nil t))
    (error (reverse-ui-runner--fail "load-failed" 1))))

(defun reverse-ui-runner--run-tests ()
  (let* ((selector (cons 'member reverse-ui-runner--tests))
         (stats (ert-run-tests-batch selector))
         (tests (append (ert--stats-tests stats) nil))
         (results (ert--stats-test-results stats))
         (index 0)
         names)
    (setq reverse-ui-runner--tests-run (length tests)
          reverse-ui-runner--tests-ok 0
          reverse-ui-runner--tests-failed 0)
    (dolist (test tests)
      (push (ert-test-name test) names))
    (setq names (nreverse names)
          reverse-ui-runner--unexpected-tests
          (length (delete-dups
                   (let (outside)
                     (dolist (name names)
                       (unless (memq name reverse-ui-runner--tests)
                         (push name outside)))
                     outside))))
    (while (< index (length tests))
      (let* ((test (nth index tests))
             (name (ert-test-name test))
             (result (aref results index))
             (passed (and result (ert-test-passed-p result))))
        (if passed
            (setq reverse-ui-runner--tests-ok
                  (1+ reverse-ui-runner--tests-ok))
          (setq reverse-ui-runner--tests-failed
                (1+ reverse-ui-runner--tests-failed)))
        (reverse-ui-runner--line
         "REV-EMACS-UI-TEST/1"
         `(("run-id" . ,reverse-ui-runner--run-id)
           ("test" . ,(symbol-name name))
           ("status" . ,(if passed "ok" "failed")))))
      (setq index (1+ index)))
    (unless (and (= reverse-ui-runner--tests-run 31)
                 (equal names reverse-ui-runner--tests)
                 (= reverse-ui-runner--unexpected-tests 0))
      (reverse-ui-runner--fail "tests-failed" 1))
    (if (= reverse-ui-runner--tests-failed 0)
        (reverse-ui-runner--finish 0 "not-applicable")
      (reverse-ui-runner--finish 1 "tests-failed"))))

(defun reverse-ui-runner--trace-error ()
  (signal 'reverse-ui-trace-parse-error nil))

(defun reverse-ui-runner--hex-value (byte)
  (cond ((and (<= ?0 byte) (<= byte ?9)) (- byte ?0))
        ((and (<= ?a byte) (<= byte ?f)) (+ 10 (- byte ?a)))
        ((and (<= ?A byte) (<= byte ?F)) (+ 10 (- byte ?A)))
        (t nil)))

(defun reverse-ui-runner--decode-c-string (body start)
  (let ((index (1+ start))
        (limit (length body))
        bytes done)
    (while (and (< index limit) (not done))
      (let ((byte (aref body index)))
        (cond
         ((= byte ?\")
          (setq done t index (1+ index)))
         ((= byte ?\\)
          (setq index (1+ index))
          (when (>= index limit) (reverse-ui-runner--trace-error))
          (let ((escaped (aref body index)))
            (cond
             ((memq escaped '(?\\ ?\")) (push escaped bytes)
              (setq index (1+ index)))
             ((memq escaped '(?a ?b ?t ?n ?v ?f ?r))
              (push (cdr (assq escaped '((?a . 7) (?b . 8) (?t . 9)
                                         (?n . 10) (?v . 11) (?f . 12)
                                         (?r . 13)))) bytes)
              (setq index (1+ index)))
             ((and (<= ?0 escaped) (<= escaped ?7))
              (let ((count 0) (value 0))
                (while (and (< index limit) (< count 3)
                            (<= ?0 (aref body index))
                            (<= (aref body index) ?7))
                  (setq value (+ (* value 8) (- (aref body index) ?0))
                        index (1+ index)
                        count (1+ count)))
                (push value bytes)))
             ((= escaped ?x)
              (when (>= (+ index 2) limit)
                (reverse-ui-runner--trace-error))
              (let ((high (reverse-ui-runner--hex-value
                           (aref body (1+ index))))
                    (low (reverse-ui-runner--hex-value
                          (aref body (+ index 2)))))
                (unless (and high low) (reverse-ui-runner--trace-error))
                (push (+ (* high 16) low) bytes)
                (setq index (+ index 3))))
             (t (reverse-ui-runner--trace-error)))))
         (t (push byte bytes) (setq index (1+ index))))))
    (unless done (reverse-ui-runner--trace-error))
    (list (apply #'unibyte-string (nreverse bytes)) index)))

(defun reverse-ui-runner--trace-scan-body (body)
  (let ((index 0) (limit (length body)) strings mask)
    (while (< index limit)
      (if (= (aref body index) ?\")
          (let* ((decoded (reverse-ui-runner--decode-c-string body index))
                 (end (cadr decoded)))
            (push (car decoded) strings)
            (while (< index end) (push ?_ mask) (setq index (1+ index))))
        (push (aref body index) mask)
        (setq index (1+ index))))
    (list (apply #'string (nreverse mask)) (nreverse strings))))

(defun reverse-ui-runner--forbidden-p (bytes)
  (let ((emacs (string-as-unibyte "/home/reverseusr/.emacs"))
        (emacs-dir (string-as-unibyte "/home/reverseusr/.emacs.d"))
        (config (string-as-unibyte "/home/reverseusr/.config/emacs")))
    (or (string= bytes emacs)
        (string= bytes emacs-dir)
        (string-prefix-p (concat emacs-dir "/") bytes)
        (string= bytes config)
        (string-prefix-p (concat config "/") bytes))))

(defun reverse-ui-runner--ordinary-hits (body)
  (let* ((scanned (reverse-ui-runner--trace-scan-body body))
         (mask (car scanned))
         (strings (cadr scanned)))
    (unless (string-match
             "\\`[a-z][a-z0-9_]*(.*) += .+\\'" mask)
      (reverse-ui-runner--trace-error))
    (let ((hits 0))
      (dolist (string strings)
        (when (reverse-ui-runner--forbidden-p string)
          (setq hits (1+ hits))))
      hits)))

(defun reverse-ui-runner--parse-trace (path)
  (let ((raw (reverse-ui-runner--raw-file path))
        (hits 0) (errors 0) pending)
    (if (or (= (length raw) 0)
            (/= (aref raw (1- (length raw))) ?\n)
            (string-match-p "[\r\0]" raw))
        (setq errors (1+ errors))
      (dolist (line (split-string raw "\n" t))
        (condition-case nil
            (if (not (string-match "\\`\\([0-9]+\\) +\\(.*\\)\\'" line))
                (reverse-ui-runner--trace-error)
              (let ((pid (match-string 1 line))
                    (body (match-string 2 line)))
                (cond
                 ((or (string-match-p "\\`--- .* ---\\'" body)
                      (string-match-p "\\`\\+\\+\\+ .* \\+\\+\\+\\'" body))
                  (when (string-match-p "[\"\\\\]" body)
                    (reverse-ui-runner--trace-error)))
                 ((string-match
                   "\\`\\([a-z][a-z0-9_]*\\)(.* <unfinished \\.\\.\\.>\\'"
                   body)
                  (let* ((name (match-string 1 body))
                         (key (concat pid ":" name)))
                    (when (assoc key pending)
                      (reverse-ui-runner--trace-error))
                    (push (cons key
                                (substring body 0
                                           (- (length body)
                                              (length " <unfinished ...>"))))
                          pending)))
                 ((string-match
                   "\\`<\\.\\.\\. \\([a-z][a-z0-9_]*\\) resumed>\\(.*\\)\\'"
                   body)
                  (let* ((name (match-string 1 body))
                         (rest (match-string 2 body))
                         (key (concat pid ":" name))
                         (saved (assoc key pending)))
                    (unless saved (reverse-ui-runner--trace-error))
                    (setq pending (delq saved pending)
                          hits (+ hits
                                  (reverse-ui-runner--ordinary-hits
                                   (concat (cdr saved) rest))))))
                 ((or (string-match-p "<unfinished \\.\\.\\.>" body)
                      (string-match-p "<\\.\\.\\. .* resumed>" body))
                  (reverse-ui-runner--trace-error))
                 (t
                  (setq hits (+ hits
                                (reverse-ui-runner--ordinary-hits body)))))))
          (reverse-ui-trace-parse-error (setq errors (1+ errors)))))
      (setq errors (+ errors (length pending))))
    (list (cond ((> errors 0) "parse-error")
                ((> hits 0) "forbidden")
                (t "clean"))
          hits errors)))

(defun reverse-ui-runner--write-raw (path bytes)
  (let ((coding-system-for-write 'no-conversion))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (insert (string-as-unibyte bytes))
      (write-region (point-min) (point-max) path nil 'silent nil 'excl))))

(defun reverse-ui-runner--synthetic-traces ()
  (let ((directory (expand-file-name "synthetic/" reverse-ui-runner--work)))
    (make-directory directory)
    (let ((cases
           `((SV-GREEN-001
              ,(concat
                "101 openat(AT_FDCWD, \"/home/reverseusr/.emacs-other\", O_RDONLY) = -1 ENOENT\n"
                "101 openat(AT_FDCWD, \"/home/reverseusr/.emacs.d-old/init.el\", O_RDONLY) = -1 ENOENT\n"
                "101 openat(AT_FDCWD, \"/home/reverseusr/.config/emacs-old/init.el\", O_RDONLY) = -1 ENOENT\n")
              "clean" 0 0)
             (SV-PADDING-GREEN-005
              "106 access(\".git/config\", R_OK)      = 0\n"
              "clean" 0 0)
             (SV-OWNER-EMACSD-RED-001
              "102 openat(AT_FDCWD, \"/home/reverseusr/.emacs.d/\\151nit.el\", O_RDONLY) = 3\n"
              "forbidden" 1 0)
             (SV-OWNER-EMACS-RED-002
              "103 access(\"/home/reverseusr/.emacs\", F_OK) = -1 ENOENT\n"
              "forbidden" 1 0)
             (SV-SPLIT-RED-003
              ,(concat
                "104 openat(AT_FDCWD,  <unfinished ...>\n"
                "104 <... openat resumed>\"/home/reverseusr/.emacs.d/init.el\", O_RDONLY) = 3\n")
              "forbidden" 1 0)
             (SV-PARSE-RED-004
              "105 openat(AT_FDCWD, \"/tmp/\\q\", O_RDONLY) = 3\n"
              "parse-error" 0 1))))
      (mapcar
       (lambda (case)
         (let ((path (expand-file-name (concat (symbol-name (car case))
                                               ".trace")
                                       directory)))
           (reverse-ui-runner--write-raw path (cadr case))
           (list (car case) path (nth 2 case) (nth 3 case) (nth 4 case))))
       cases))))

(defun reverse-ui-runner--trace-layout-paths ()
  (unless (and reverse-ui-runner--trace-root
               (file-name-absolute-p reverse-ui-runner--trace-root)
               (file-directory-p reverse-ui-runner--trace-root)
               (not (file-symlink-p reverse-ui-runner--trace-root)))
    (reverse-ui-runner--fail "trace-validation-failed" 1))
  (let ((actual (sort (directory-files reverse-ui-runner--trace-root nil
                                       directory-files-no-dot-files-regexp)
                      #'string<))
        (expected (sort (mapcar #'symbol-name
                                reverse-ui-runner--trace-cases)
                        #'string<))
        result)
    (unless (equal actual expected)
      (reverse-ui-runner--fail "trace-validation-failed" 1))
    (dolist (case reverse-ui-runner--trace-cases)
      (let* ((directory (expand-file-name (concat (symbol-name case) "/")
                                          reverse-ui-runner--trace-root))
             (entries (and (file-directory-p directory)
                           (not (file-symlink-p directory))
                           (directory-files directory nil
                                            directory-files-no-dot-files-regexp)))
             (path (expand-file-name "strace.log" directory))
             (attributes (and (equal entries '("strace.log"))
                              (file-attributes path 'integer))))
        (unless (and attributes (null (file-attribute-type attributes)))
          (reverse-ui-runner--fail "trace-validation-failed" 1))
        (push (list case path "clean" 0 0) result)))
    (nreverse result)))

(defun reverse-ui-runner--trace-case-line (name result)
  (reverse-ui-runner--line
   "REV-EMACS-UI-TRACE/1"
   `(("case" . ,(symbol-name name))
     ("status" . ,(nth 0 result))
     ("forbidden-count" . ,(number-to-string (nth 1 result)))
     ("parse-errors" . ,(number-to-string (nth 2 result))))))

(defun reverse-ui-runner--trace-final (run ok exit failure)
  (reverse-ui-runner--line
   "REV-EMACS-UI-TRACE-RUN/1"
   `(("exact-commit" . ,reverse-ui-runner--commit)
     ("cases-run" . ,(number-to-string run))
     ("cases-ok" . ,(number-to-string ok))
     ("exit-code" . ,(number-to-string exit))
     ("failure-code" . ,failure)))
  (kill-emacs exit))

(defun reverse-ui-runner--run-trace-validator ()
  (let ((cases (append (reverse-ui-runner--synthetic-traces)
                       (reverse-ui-runner--trace-layout-paths)))
        (run 0) (ok 0))
    (dolist (case cases)
      (let ((result (reverse-ui-runner--parse-trace (nth 1 case))))
        (setq run (1+ run))
        (reverse-ui-runner--trace-case-line (car case) result)
        (when (equal result (nthcdr 2 case))
          (setq ok (1+ ok)))))
    (if (and (= run 17) (= ok 17))
        (reverse-ui-runner--trace-final run ok 0 "not-applicable")
      (reverse-ui-runner--trace-final run ok 1 "trace-validation-failed"))))

(defun reverse-ui-runner--main ()
  (condition-case data
      (progn
        (reverse-ui-runner--parse-arguments)
        (unless (reverse-ui-runner--work-start-valid-p)
          (reverse-ui-runner--fail "bad-arguments" 2))
        (reverse-ui-runner--git-gate)
        (reverse-ui-runner--configure-isolation)
        (reverse-ui-runner--toolchain-gate)
        (if reverse-ui-runner--trace-root
            (reverse-ui-runner--run-trace-validator)
          (reverse-ui-runner--fixture-gate)
          (reverse-ui-runner--load-tests)
          (reverse-ui-runner--run-tests)))
    (reverse-ui-runner-error
     (if reverse-ui-runner--trace-root
         (reverse-ui-runner--trace-final 0 0 (nth 2 data) (nth 1 data))
       (reverse-ui-runner--finish (nth 2 data) (nth 1 data))))))

(reverse-ui-runner--main)

;;; run-emacs-ui-tests.el ends here
