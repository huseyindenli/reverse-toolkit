;;; reverse-ui-tests.el --- ERT tests for reverse-ui -*- lexical-binding: t; -*-

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'json)

(defvar reverse-ui-test-repo nil)
(defvar reverse-ui-test-work nil)
(defvar reverse-ui-test--counter 0)
(defvar reverse-ui-test--execution-log nil)
(defvar reverse-ui-test-eval-sentinel nil)

(defconst reverse-ui-test--condition-codes
  '(unsupported-kind remote-path missing-file symlink-rejected
    noncanonical-path not-regular-file file-too-large read-failed
    file-changed-during-read invalid-utf8))

(defconst reverse-ui-test--coverage-map
  '((T11 reverse-ui/rejects-symlink symlink-rejected)
    (T12 reverse-ui/precedence-symlink-directory symlink-rejected)
    (T13 reverse-ui/precedence-symlink-oversize symlink-rejected)
    (T14 reverse-ui/rejects-broken-symlink symlink-rejected)
    (T15 reverse-ui/rejects-nonregular not-regular-file)
    (T16 reverse-ui/rejects-missing missing-file)
    (T17 reverse-ui/rejects-remote remote-path)
    (T18 reverse-ui/rejects-unsupported-kind unsupported-kind)
    (T19 reverse-ui/rejects-noncanonical-parent noncanonical-path)
    (T20 reverse-ui/size-boundary)
    (T21 reverse-ui/rejects-too-large file-too-large)
    (T22 reverse-ui/rejects-invalid-utf8 invalid-utf8)
    (T23 reverse-ui/read-failed-seam read-failed)
    (T24 reverse-ui/changed-during-read-seam file-changed-during-read)
    (T25 reverse-ui/precedence-unsupported-remote unsupported-kind)
    (T26 reverse-ui/precedence-remote-missing remote-path)))

(defun reverse-ui-test--fixture (name)
  (expand-file-name (concat "tests/fixtures/emacs-ui/" name)
                    reverse-ui-test-repo))

(defun reverse-ui-test--path (stem)
  (setq reverse-ui-test--counter (1+ reverse-ui-test--counter))
  (expand-file-name (format "%03d-%s" reverse-ui-test--counter stem)
                    (expand-file-name "tmp/" reverse-ui-test-work)))

(defun reverse-ui-test--raw-read (path)
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally path)
    (buffer-string)))

(defun reverse-ui-test--raw-write (path bytes)
  (make-directory (file-name-directory path) t)
  (let ((coding-system-for-write 'no-conversion))
    (with-temp-buffer
      (set-buffer-multibyte nil)
      (insert (string-as-unibyte bytes))
      (write-region (point-min) (point-max) path nil 'silent nil 'excl)))
  path)

(defun reverse-ui-test--error-code (thunk)
  (condition-case data
      (progn (funcall thunk) nil)
    (reverse-ui-error (cadr data))))

(defun reverse-ui-test--kill (buffer)
  (when (buffer-live-p buffer)
    (kill-buffer buffer)))

(defun reverse-ui-test--log (id)
  (setq reverse-ui-test--execution-log
        (append reverse-ui-test--execution-log (list id))))

(defun reverse-ui-test--header-decode (header)
  (let ((index 0)
        (limit (length header))
        pieces)
    (while (< index limit)
      (let ((char (aref header index)))
        (if (= char ?%)
            (progn
              (unless (and (< (1+ index) limit)
                           (= (aref header (1+ index)) ?%))
                (error "isolated percent construct"))
              (push "%" pieces)
              (setq index (+ index 2)))
          (push (char-to-string char) pieces)
          (setq index (1+ index)))))
    (apply #'concat (nreverse pieces))))

(defun reverse-ui-test--count-char (string char)
  (let ((index 0) (count 0))
    (while (< index (length string))
      (when (= (aref string index) char)
        (setq count (1+ count)))
      (setq index (1+ index)))
    count))

(defun reverse-ui-test--coverage-result (map)
  (let (actual)
    (dolist (entry map)
      (dolist (code (cddr entry))
        (push code actual)))
    (setq actual (delete-dups actual))
    (let ((missing (cl-set-difference reverse-ui-test--condition-codes actual))
          (extra (cl-set-difference actual reverse-ui-test--condition-codes)))
      (list :missing (sort missing (lambda (a b)
                                     (string< (symbol-name a) (symbol-name b))))
            :extra (sort extra (lambda (a b)
                                 (string< (symbol-name a) (symbol-name b))))))))

(ert-deftest reverse-ui/scratch-isolation ()
  (let ((expected '("autosave" "backup" "home" "init" "tmp"))
        (work-prefix (file-name-as-directory reverse-ui-test-work)))
    (should (equal (sort (directory-files reverse-ui-test-work nil
                                          directory-files-no-dot-files-regexp)
                         #'string<)
                   expected))
    (should (string= (getenv "HOME")
                     (directory-file-name
                      (expand-file-name "home/" reverse-ui-test-work))))
    (dolist (path (list user-emacs-directory package-user-dir
                        temporary-file-directory custom-file
                        recentf-save-file tramp-persistency-file-name
                        url-configuration-directory auto-save-list-file-prefix))
      (should (string-prefix-p work-prefix (expand-file-name path))))
    (should-not (file-exists-p (expand-file-name "strace.log"
                                                 reverse-ui-test-work)))
    (should-not (cl-some (lambda (value)
                           (and (stringp value)
                                (string-match-p
                                 "/home/reverseusr/\\.\\(?:emacs\\|config/emacs\\)"
                                 value)))
                         (list user-emacs-directory package-user-dir
                               custom-file recentf-save-file
                               tramp-persistency-file-name
                               url-configuration-directory)))))

(ert-deftest reverse-ui/public-commands ()
  (dolist (symbol '(reverse-ui-view-report reverse-ui-view-evidence
                    reverse-ui-quit))
    (should (fboundp symbol))
    (should (commandp symbol)))
  (should (fboundp 'reverse-ui-artifact-mode))
  (should (get 'reverse-ui-error 'error-conditions)))

(ert-deftest reverse-ui/report-content ()
  (let ((buffer (reverse-ui-view-report
                 (reverse-ui-test--fixture "report.md"))))
    (unwind-protect
        (with-current-buffer buffer
          (should (= reverse-ui-source-bytes 97))
          (should (eq reverse-ui-artifact-kind 'report))
          (should (string= reverse-ui-source-path
                           (reverse-ui-test--fixture "report.md")))
          (should (string= (buffer-string)
                           (decode-coding-string
                            (reverse-ui-test--raw-read
                             (reverse-ui-test--fixture "report.md"))
                            'utf-8-unix)))
          (should-not buffer-file-name)
          (should-not buffer-file-truename))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/evidence-content ()
  (let ((buffer (reverse-ui-view-evidence
                 (reverse-ui-test--fixture "evidence.json")))
        actual)
    (unwind-protect
        (progn
          (setq actual
                (with-current-buffer buffer
                  (list reverse-ui-source-bytes reverse-ui-artifact-kind
                        (buffer-string) header-line-format)))
          (should (= (nth 0 actual) 979))
          (should (eq (nth 1 actual) 'evidence))
          (should (string= (nth 2 actual)
                           (decode-coding-string
                            (reverse-ui-test--raw-read
                             (reverse-ui-test--fixture "evidence.json"))
                            'utf-8-unix)))
          (should (string-prefix-p
                   "USER-DECLARED EVIDENCE (UNVALIDATED) | "
                   (nth 3 actual))))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/raw-sha256 ()
  (dolist (case '(("report.md" .
                   "b8247c29791aa07841837c6c968720760f423d072a99de43f343827856429f61")
                  ("evidence.json" .
                   "363bc026c72f0e737a9c4bd45a087a99aca4b9b2f68d44dd836e709ee1c47fd4")))
    (let* ((path (reverse-ui-test--fixture (car case)))
           (kind (if (string= (car case) "report.md") 'report 'evidence))
           (buffer (reverse-ui--open path kind))
           actual)
      (unwind-protect
          (progn
            (setq actual
                  (with-current-buffer buffer
                    (list reverse-ui-source-sha256 header-line-format)))
            (should (string= (secure-hash 'sha256
                                          (reverse-ui-test--raw-read path))
                             (cdr case)))
            (should (string= (nth 0 actual) (cdr case)))
            (should (= (length (nth 0 actual)) 64))
            (should (string-match-p "\\`[0-9a-f]\\{64\\}\\'"
                                    (nth 0 actual)))
            ;; Tam hash yoldan önce gelir: uzun yol onu ekrandan itemez.
            (should (string= (nth 1 actual)
                             (format "%s | %d bytes | SHA-256 %s | %s"
                                     (reverse-ui--label kind)
                                     (length (reverse-ui-test--raw-read path))
                                     (cdr case)
                                     (replace-regexp-in-string
                                      "%" "%%" path t t))))
            (should (<= (length (format "%s | %d bytes | SHA-256 %s"
                                        (reverse-ui--label kind) 4194304
                                        (cdr case)))
                        130)))
        (reverse-ui-test--kill buffer)))))

(ert-deftest reverse-ui/strict-utf8-positive-controls ()
  (let ((report (reverse-ui-test--fixture "report.md")))
    (should (string= (reverse-ui-test--raw-read report)
                     (encode-coding-string
                      (decode-coding-string (reverse-ui-test--raw-read report)
                                            'utf-8-unix)
                      'utf-8-unix))))
  (dolist (bytes (list (unibyte-string #x61 #x0d #x0a #x62)
                       (unibyte-string #xef #xbb #xbf #x61)))
    (let* ((path (reverse-ui-test--raw-write
                  (reverse-ui-test--path "positive.txt") bytes))
           (buffer (reverse-ui-view-report path)))
      (unwind-protect
          (with-current-buffer buffer
            (should (string= bytes
                             (encode-coding-string (buffer-string)
                                                   'utf-8-unix)))
            (when (= (aref bytes 0) #xef)
              (should (= (aref (buffer-string) 0) #xfeff))))
        (reverse-ui-test--kill buffer)))))

(ert-deftest reverse-ui/read-only ()
  (let ((view-read-only t)
        buffer actual)
    (setq buffer (reverse-ui-view-report
                  (reverse-ui-test--fixture "report.md")))
    (unwind-protect
        (progn
          (setq actual
                (with-current-buffer buffer
                  (list buffer-read-only view-mode buffer-file-name
                        buffer-file-truename)))
          (should (nth 0 actual))
          (should-not (nth 1 actual))
          (should-not (nth 2 actual))
          (should-not (nth 3 actual)))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/normal-mode-hooks ()
  (let (order buffer)
    (let ((text-mode-hook (list (lambda () (setq order
                                                  (append order '(text))))))
          (reverse-ui-artifact-mode-hook
           (list (lambda () (setq order (append order '(own))))))
          (after-change-major-mode-hook
           (list (lambda () (setq order (append order '(after)))))))
      (setq buffer (reverse-ui-view-report
                    (reverse-ui-test--fixture "report.md"))))
    (unwind-protect
        (should (equal order '(text own after)))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/no-file-hooks ()
  (let (seen buffer)
    (let ((find-file-hook (list (lambda () (push 'find seen))))
          (hack-local-variables-hook (list (lambda () (push 'local seen))))
          (after-insert-file-functions
           (list (lambda (&rest _) (push 'insert seen))))
          (write-file-functions (list (lambda (&rest _) (push 'write seen))))
          (before-save-hook (list (lambda () (push 'before seen))))
          (after-save-hook (list (lambda () (push 'after seen)))))
      (setq buffer (reverse-ui-view-report
                    (reverse-ui-test--fixture "report.md"))))
    (unwind-protect
        (should-not seen)
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/local-eval-inert ()
  (let* ((reverse-ui-test-eval-sentinel nil)
         (content (concat "ordinary\nLocal Variables:\n"
                          "eval: (setq reverse-ui-test-eval-sentinel t)\n"
                          "End:\n"))
         (path (reverse-ui-test--raw-write
                (reverse-ui-test--path "local-eval.txt")
                (encode-coding-string content 'utf-8-unix)))
         (buffer (reverse-ui-view-report path)))
    (unwind-protect
        (with-current-buffer buffer
          (should (string= (buffer-string) content))
          (should-not reverse-ui-test-eval-sentinel))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/rejects-symlink ()
  (reverse-ui-test--log 'T11)
  (let* ((target (reverse-ui-test--raw-write
                  (reverse-ui-test--path "target.txt") "ok"))
         (link (reverse-ui-test--path "link.txt")))
    (make-symbolic-link target link)
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report link)))
                'symlink-rejected))
    (should (string= (reverse-ui-test--raw-read target) "ok"))))

(ert-deftest reverse-ui/precedence-symlink-directory ()
  (reverse-ui-test--log 'T12)
  (let ((directory (reverse-ui-test--path "directory"))
        (link (reverse-ui-test--path "directory-link")))
    (make-directory directory)
    (make-symbolic-link directory link)
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report link)))
                'symlink-rejected))))

(ert-deftest reverse-ui/precedence-symlink-oversize ()
  (reverse-ui-test--log 'T13)
  (let* ((target (reverse-ui-test--raw-write
                  (reverse-ui-test--path "oversize-target")
                  (make-string 4194305 ?a)))
         (link (reverse-ui-test--path "oversize-link")))
    (make-symbolic-link target link)
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report link)))
                'symlink-rejected))))

(ert-deftest reverse-ui/rejects-broken-symlink ()
  (reverse-ui-test--log 'T14)
  (let ((link (reverse-ui-test--path "broken-link")))
    (make-symbolic-link (reverse-ui-test--path "missing-target") link)
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report link)))
                'symlink-rejected))))

(ert-deftest reverse-ui/rejects-nonregular ()
  (reverse-ui-test--log 'T15)
  (let ((directory (reverse-ui-test--path "real-directory")))
    (make-directory directory)
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report directory)))
                'not-regular-file))))

(ert-deftest reverse-ui/rejects-missing ()
  (reverse-ui-test--log 'T16)
  (should (eq (reverse-ui-test--error-code
               (lambda ()
                 (reverse-ui-view-report
                  (reverse-ui-test--path "does-not-exist"))))
              'missing-file)))

(ert-deftest reverse-ui/rejects-remote ()
  (reverse-ui-test--log 'T17)
  (let ((before (process-list)))
    (should (eq (reverse-ui-test--error-code
                 (lambda ()
                   (reverse-ui-view-report "/ssh:reverse.invalid:/missing")))
                'remote-path))
    (should (equal before (process-list)))))

(ert-deftest reverse-ui/rejects-unsupported-kind ()
  (reverse-ui-test--log 'T18)
  (should (eq (reverse-ui-test--error-code
               (lambda ()
                 (reverse-ui--open (reverse-ui-test--fixture "report.md")
                                   'other)))
              'unsupported-kind)))

(ert-deftest reverse-ui/rejects-noncanonical-parent ()
  (reverse-ui-test--log 'T19)
  (let* ((real (reverse-ui-test--path "real-parent"))
         (link (reverse-ui-test--path "linked-parent"))
         file)
    (make-directory real)
    (setq file (reverse-ui-test--raw-write
                (expand-file-name "source.txt" real) "ok"))
    (make-symbolic-link real link)
    (should (eq (reverse-ui-test--error-code
                 (lambda ()
                   (reverse-ui-view-report
                    (expand-file-name (file-name-nondirectory file) link))))
                'noncanonical-path))))

(ert-deftest reverse-ui/size-boundary ()
  (reverse-ui-test--log 'T20)
  (let* ((path (reverse-ui-test--raw-write
                (reverse-ui-test--path "boundary")
                (make-string 4194304 ?a)))
         (buffer (reverse-ui-view-report path)))
    (unwind-protect
        (with-current-buffer buffer
          (should (= (buffer-size) 4194304))
          (should (= reverse-ui-source-bytes 4194304)))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/rejects-too-large ()
  (reverse-ui-test--log 'T21)
  (let ((path (reverse-ui-test--raw-write
               (reverse-ui-test--path "too-large")
               (make-string 4194305 ?a))))
    (should (eq (reverse-ui-test--error-code
                 (lambda () (reverse-ui-view-report path)))
                'file-too-large))))

(ert-deftest reverse-ui/rejects-invalid-utf8 ()
  (reverse-ui-test--log 'T22)
  (dolist (bytes (list (unibyte-string #xff)
                       (unibyte-string #xc0 #x80)
                       (unibyte-string #xed #xa0 #x80)
                       (unibyte-string #xf4 #x90 #x80 #x80)
                       (unibyte-string #xe2 #x82)))
    (let ((path (reverse-ui-test--raw-write
                 (reverse-ui-test--path "invalid") bytes)))
      (should (eq (reverse-ui-test--error-code
                   (lambda () (reverse-ui-view-report path)))
                  'invalid-utf8)))))

(ert-deftest reverse-ui/read-failed-seam ()
  (reverse-ui-test--log 'T23)
  (let ((before (cl-remove-if-not
                 (lambda (buffer)
                   (string-prefix-p " *reverse-ui-read*" (buffer-name buffer)))
                 (buffer-list))))
    (cl-letf (((symbol-function 'insert-file-contents-literally)
               (lambda (&rest _) (signal 'file-error '("injected")))))
      (should (eq (reverse-ui-test--error-code
                   (lambda ()
                     (reverse-ui-view-report
                      (reverse-ui-test--fixture "report.md"))))
                  'read-failed)))
    (should (equal before
                   (cl-remove-if-not
                    (lambda (buffer)
                      (string-prefix-p " *reverse-ui-read*"
                                       (buffer-name buffer)))
                    (buffer-list))))))

(ert-deftest reverse-ui/changed-during-read-seam ()
  (reverse-ui-test--log 'T24)
  (let* ((path (reverse-ui-test--raw-write
                (reverse-ui-test--path "changing") "before"))
         (original (symbol-function 'insert-file-contents-literally)))
    (cl-letf (((symbol-function 'insert-file-contents-literally)
               (lambda (&rest arguments)
                 (prog1 (apply original arguments)
                   (let ((coding-system-for-write 'no-conversion))
                     (with-temp-buffer
                       (set-buffer-multibyte nil)
                       (insert "x")
                       (write-region (point-min) (point-max) (car arguments)
                                     t 'silent)))))))
      (should (eq (reverse-ui-test--error-code
                   (lambda () (reverse-ui-view-report path)))
                  'file-changed-during-read)))))

(ert-deftest reverse-ui/precedence-unsupported-remote ()
  (reverse-ui-test--log 'T25)
  (let ((before (process-list)))
    (should (eq (reverse-ui-test--error-code
                 (lambda ()
                   (reverse-ui--open "/ssh:reverse.invalid:/missing" 'other)))
                'unsupported-kind))
    (should (equal before (process-list)))))

(ert-deftest reverse-ui/precedence-remote-missing ()
  (reverse-ui-test--log 'T26)
  (should (eq (reverse-ui-test--error-code
               (lambda ()
                 (reverse-ui-view-report "/ssh:reverse.invalid:/missing")))
              'remote-path)))

(ert-deftest reverse-ui/display-preserves-selection ()
  (let ((caller (generate-new-buffer "*slime-repl sbcl*"))
        (other (generate-new-buffer " *reverse-ui-other*"))
        viewer selected selected-buffer content point)
    (unwind-protect
        (save-window-excursion
          (delete-other-windows)
          (set-window-buffer (selected-window) caller)
          (with-current-buffer caller
            (insert "caller-content")
            (goto-char 4))
          (let ((other-window (split-window-right)))
            (set-window-buffer other-window other))
          (setq selected (selected-window)
                selected-buffer (window-buffer)
                content (with-current-buffer caller (buffer-string))
                point (with-current-buffer caller (point))
                viewer (let ((noninteractive nil))
                         (funcall-interactively
                          #'reverse-ui-view-report
                          (reverse-ui-test--fixture "report.md"))))
          (should (get-buffer-window viewer))
          (should-not (eq (get-buffer-window viewer) selected))
          (should (eq (selected-window) selected))
          (should (eq (window-buffer selected) selected-buffer))
          (should (string= (with-current-buffer caller (buffer-string))
                           content))
          (should (= (with-current-buffer caller (point)) point)))
      (reverse-ui-test--kill viewer)
      (reverse-ui-test--kill caller)
      (reverse-ui-test--kill other))))

(ert-deftest reverse-ui/fresh-buffer-collision ()
  (let ((first (reverse-ui-view-report
                (reverse-ui-test--fixture "report.md")))
        (second (reverse-ui-view-report
                 (reverse-ui-test--fixture "report.md"))))
    (unwind-protect
        (progn
          (should (buffer-live-p first))
          (should (buffer-live-p second))
          (should-not (eq first second))
          (should-not (string= (buffer-name first) (buffer-name second)))
          (with-current-buffer first
            (setq-local reverse-ui-artifact-kind 'evidence))
          (with-current-buffer second
            (should (eq reverse-ui-artifact-kind 'report))))
      (reverse-ui-test--kill first)
      (reverse-ui-test--kill second))))

(ert-deftest reverse-ui/quit-is-local ()
  (let ((caller (generate-new-buffer " *reverse-ui-caller*"))
        (first (reverse-ui-view-report
                (reverse-ui-test--fixture "report.md")))
        (second (reverse-ui-view-report
                 (reverse-ui-test--fixture "report.md"))))
    (unwind-protect
        (save-window-excursion
          (delete-other-windows)
          (set-window-buffer (selected-window) caller)
          (let ((viewer-window (split-window-right)))
            (set-window-buffer viewer-window first)
            (select-window viewer-window)
            (call-interactively #'reverse-ui-quit))
          (should-not (buffer-live-p first))
          (should (buffer-live-p caller))
          (should (buffer-live-p second)))
      (reverse-ui-test--kill first)
      (reverse-ui-test--kill second)
      (reverse-ui-test--kill caller))))

(ert-deftest reverse-ui/header-percent-escape ()
  (let* ((path (reverse-ui-test--raw-write
                (reverse-ui-test--path "literal%name.txt") "percent"))
         (buffer (reverse-ui-view-report path)))
    (unwind-protect
        (with-current-buffer buffer
          (let* ((label "USER-DECLARED REPORT (UNVALIDATED)")
                 (escaped (replace-regexp-in-string "%" "%%" path t t))
                 (expected-format
                  (format "%s | %s bytes | SHA-256 %s | %s"
                          label reverse-ui-source-bytes
                          reverse-ui-source-sha256 escaped))
                 (expected-decoded
                  (format "%s | %s bytes | SHA-256 %s | %s"
                          label reverse-ui-source-bytes
                          reverse-ui-source-sha256 path)))
            (should (= (reverse-ui-test--count-char
                        reverse-ui-source-path ?%) 1))
            (should (= (reverse-ui-test--count-char
                        header-line-format ?%) 2))
            (should (string= header-line-format expected-format))
            (should (string= (reverse-ui-test--header-decode
                              header-line-format)
                             expected-decoded))))
      (reverse-ui-test--kill buffer))))

(ert-deftest reverse-ui/error-code-coverage-gate ()
  (let ((expected-ids '(T11 T12 T13 T14 T15 T16 T17 T18
                        T19 T20 T21 T22 T23 T24 T25 T26))
        (expected-names
         '(reverse-ui/rejects-symlink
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
           reverse-ui/precedence-remote-missing)))
    (should (equal (mapcar #'car reverse-ui-test--coverage-map)
                   expected-ids))
    (should (equal (mapcar #'cadr reverse-ui-test--coverage-map)
                   expected-names))
    (should (equal reverse-ui-test--execution-log expected-ids))
    (should (equal (reverse-ui-test--coverage-result
                    reverse-ui-test--coverage-map)
                   '(:missing nil :extra nil)))
    (let ((damaged
           (mapcar (lambda (entry)
                     (if (eq (car entry) 'T22)
                         (list (car entry) (cadr entry))
                       (copy-tree entry)))
                   reverse-ui-test--coverage-map)))
      (should (equal (reverse-ui-test--coverage-result damaged)
                     '(:missing (invalid-utf8) :extra nil))))))

(provide 'reverse-ui-tests)

;;; reverse-ui-tests.el ends here
