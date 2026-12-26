;;; reverse-ui.el --- Read-only local artifact viewer -*- lexical-binding: t; -*-

;; This file is part of reverse.  It deliberately has no dependency on the
;; Common Lisp core, package.el, or any external program.

;;; Code:

(define-error 'reverse-ui-error "Reverse UI error")

(defvar-local reverse-ui-artifact-kind nil
  "User-declared artifact kind for the current viewer buffer.")

(defvar-local reverse-ui-source-path nil
  "Canonical absolute source path for the current viewer buffer.")

(defvar-local reverse-ui-source-bytes nil
  "Raw source byte count for the current viewer buffer.")

(defvar-local reverse-ui-source-sha256 nil
  "Lowercase SHA-256 of the raw source bytes.")

(defvar reverse-ui-artifact-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "q") #'reverse-ui-quit)
    map)
  "Keymap for `reverse-ui-artifact-mode'.")

(define-derived-mode reverse-ui-artifact-mode text-mode "Reverse-Artifact"
  "Major mode for a reverse read-only artifact buffer.")

(defun reverse-ui--signal (code)
  "Signal `reverse-ui-error' with stable CODE."
  (signal 'reverse-ui-error (list code)))

(defun reverse-ui--utf8-bytes-p (bytes)
  "Return non-nil exactly when unibyte string BYTES is strict UTF-8."
  (let ((index 0)
        (length (length bytes))
        valid)
    (setq valid t)
    (while (and valid (< index length))
      (let ((first (aref bytes index)))
        (cond
         ((<= first #x7f)
          (setq index (1+ index)))
         ((and (<= #xc2 first) (<= first #xdf)
               (< (1+ index) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf))
          (setq index (+ index 2)))
         ((and (= first #xe0)
               (< (+ index 2) length)
               (<= #xa0 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf))
          (setq index (+ index 3)))
         ((and (<= #xe1 first) (<= first #xec)
               (< (+ index 2) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf))
          (setq index (+ index 3)))
         ((and (= first #xed)
               (< (+ index 2) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #x9f)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf))
          (setq index (+ index 3)))
         ((and (<= #xee first) (<= first #xef)
               (< (+ index 2) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf))
          (setq index (+ index 3)))
         ((and (= first #xf0)
               (< (+ index 3) length)
               (<= #x90 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf)
               (<= #x80 (aref bytes (+ index 3)))
               (<= (aref bytes (+ index 3)) #xbf))
          (setq index (+ index 4)))
         ((and (<= #xf1 first) (<= first #xf3)
               (< (+ index 3) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #xbf)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf)
               (<= #x80 (aref bytes (+ index 3)))
               (<= (aref bytes (+ index 3)) #xbf))
          (setq index (+ index 4)))
         ((and (= first #xf4)
               (< (+ index 3) length)
               (<= #x80 (aref bytes (1+ index)))
               (<= (aref bytes (1+ index)) #x8f)
               (<= #x80 (aref bytes (+ index 2)))
               (<= (aref bytes (+ index 2)) #xbf)
               (<= #x80 (aref bytes (+ index 3)))
               (<= (aref bytes (+ index 3)) #xbf))
          (setq index (+ index 4)))
         (t
          (setq valid nil)))))
    valid))

(defun reverse-ui--attribute-snapshot (attributes)
  "Return the frozen comparison fields from file ATTRIBUTES."
  (and attributes
       (list (file-attribute-size attributes)
             (file-attribute-modification-time attributes)
             (file-attribute-inode-number attributes)
             (file-attribute-device-number attributes))))

(defun reverse-ui--read-literal (path)
  "Read PATH literally and return its raw unibyte string."
  (let ((scratch (generate-new-buffer " *reverse-ui-read*")))
    (unwind-protect
        (with-current-buffer scratch
          (set-buffer-multibyte nil)
          (condition-case nil
              (insert-file-contents-literally path)
            (error (reverse-ui--signal 'read-failed)))
          (buffer-substring-no-properties (point-min) (point-max)))
      (when (buffer-live-p scratch)
        (kill-buffer scratch)))))

(defun reverse-ui--label (kind)
  "Return the unvalidated declaration label for KIND."
  (if (eq kind 'report)
      "USER-DECLARED REPORT (UNVALIDATED)"
    "USER-DECLARED EVIDENCE (UNVALIDATED)"))

(defun reverse-ui--open (file kind)
  "Open local FILE as user-declared KIND without visiting it."
  (unless (memq kind '(report evidence))
    (reverse-ui--signal 'unsupported-kind))
  (when (file-remote-p file)
    (reverse-ui--signal 'remote-path))
  (let (expanded before raw after text hash viewer)
    (let ((file-name-handler-alist nil))
      (setq expanded (expand-file-name file)
            before (file-attributes expanded 'integer))
      (unless before
        (reverse-ui--signal 'missing-file))
      (when (stringp (file-attribute-type before))
        (reverse-ui--signal 'symlink-rejected))
      (unless (string= expanded (file-truename expanded))
        (reverse-ui--signal 'noncanonical-path))
      (unless (and (null (file-attribute-type before))
                   (file-regular-p expanded))
        (reverse-ui--signal 'not-regular-file))
      (when (> (file-attribute-size before) 4194304)
        (reverse-ui--signal 'file-too-large))
      (setq raw (reverse-ui--read-literal expanded)
            after (file-attributes expanded 'integer))
      (unless (and (= (length raw) (file-attribute-size before))
                   (equal (reverse-ui--attribute-snapshot before)
                          (reverse-ui--attribute-snapshot after)))
        (reverse-ui--signal 'file-changed-during-read))
      (unless (reverse-ui--utf8-bytes-p raw)
        (reverse-ui--signal 'invalid-utf8))
      (setq text (decode-coding-string raw 'utf-8-unix))
      (unless (string= raw (encode-coding-string text 'utf-8-unix))
        (reverse-ui--signal 'invalid-utf8))
      (setq hash (secure-hash 'sha256 raw)))
    (setq viewer (generate-new-buffer
                  (format "*reverse %s:%s*" kind
                          (file-name-nondirectory expanded))))
    (condition-case error-data
        (with-current-buffer viewer
          (insert text)
          (goto-char (point-min))
          (reverse-ui-artifact-mode)
          (setq-local reverse-ui-artifact-kind kind)
          (setq-local reverse-ui-source-path expanded)
          (setq-local reverse-ui-source-bytes (length raw))
          (setq-local reverse-ui-source-sha256 hash)
          (setq-local header-line-format
                      ;; The path is last: when the window is too narrow,
                      ;; it is cut off instead of the hash.
                      (format "%s | %d bytes | SHA-256 %s | %s"
                              (reverse-ui--label kind)
                              (length raw) hash
                              (replace-regexp-in-string
                               "%" "%%" expanded t t)))
          (setq buffer-read-only t)
          viewer)
      (error
       (when (buffer-live-p viewer)
         (kill-buffer viewer))
       (signal (car error-data) (cdr error-data))))))

(defun reverse-ui-view-report (file)
  "Open local FILE as a user-declared, unvalidated report."
  (interactive "fReport file: ")
  (let ((viewer (reverse-ui--open file 'report)))
    (when (called-interactively-p 'interactive)
      (display-buffer viewer))
    viewer))

(defun reverse-ui-view-evidence (file)
  "Open local FILE as user-declared, unvalidated evidence."
  (interactive "fEvidence file: ")
  (let ((viewer (reverse-ui--open file 'evidence)))
    (when (called-interactively-p 'interactive)
      (display-buffer viewer))
    viewer))

(defun reverse-ui-quit ()
  "Quit the selected viewer window and kill only its viewer buffer."
  (interactive)
  (quit-window t (selected-window)))

(provide 'reverse-ui)

;;; reverse-ui.el ends here
