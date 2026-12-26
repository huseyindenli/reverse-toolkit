;;; reverse-ui-slime-tests.el --- reverse canlı SLIME uyum testi -*- lexical-binding: t; -*-

;; S-0042.  Gerçek SLIME + SBCL gerektirir; tools/run-emacs-slime-tests.sh ile,
;; etkileşimli (batch olmayan) bir Emacs'te koşar.  Komutlar tuş olayı olarak
;; komut döngüsünden geçer: `called-interactively-p' batch'te ve klavye
;; makrosunda nil döndüğü için başka yol gerçek kullanımı ölçmez.

;;; Code:

(require 'ert)
(require 'cl-lib)
(require 'subr-x)

(defvar slime-repl-input-start-mark)
(defvar slime-repl-prompt-start-mark)
(defvar slime-last-compilation-result)
(defvar inferior-lisp-program)

(defconst rus-test-count 10 "Bu dosyadaki test sayısı; eksik koşum başarı sayılmaz.")

(defun rus-env (name) (or (getenv name) (error "%s eksik" name)))
(defconst rus-tree (file-name-as-directory (rus-env "RUS_TREE")))
(defconst rus-out (file-name-as-directory (rus-env "RUS_OUT")))
(defconst rus-slime (file-name-as-directory (rus-env "RUS_SLIME")))
(defconst rus-order (rus-env "RUS_ORDER"))

;;; Tuşlar ve bekleme

(defun rus-wait (what predicate &optional seconds)
  "PREDICATE doğru olana dek en çok SECONDS bekle; WHAT hata metnidir."
  (let ((deadline (+ (float-time) (or seconds 60))) value)
    (while (and (not (setq value (funcall predicate)))
                (< (float-time) deadline))
      (accept-process-output nil 0.05)
      (sit-for 0.01))
    (or value (error "Zaman aşımı: %s" what))))

(define-key global-map [rus-done] #'exit-recursive-edit)

(defun rus-keys (&rest pieces)
  "PIECES'i gerçek komut döngüsünde yaz: vector tuştur, string düz metindir."
  (setq unread-command-events
        (append (cl-mapcan (lambda (piece)
                             (if (vectorp piece)
                                 (listify-key-sequence (kbd (aref piece 0)))
                               (string-to-list piece)))
                           pieces)
                (list 'rus-done)))
  (with-timeout (60 (error "Tuşlar tüketilmedi: %S" pieces))
    (recursive-edit)))

;;; Emacs durum fotoğrafı

(defconst rus-maps
  '(global-map esc-map ctl-x-map text-mode-map special-mode-map
    slime-parent-map slime-mode-map slime-repl-mode-map sldb-mode-map
    slime-popup-buffer-mode-map slime-editing-map slime-mode-indirect-map))

(defun rus-map-bindings (map &optional seen)
  "MAP'in bütün bağları.  Sembolle bağlı önek haritalarının (ör. `C-c') içine
de girilir; yalnız yazdırmak onları sembol adı olarak gösterir."
  (let ((keymap (and (keymapp map) (indirect-function map))) bindings)
    (cond
     ((not (eq (car-safe keymap) 'keymap)) map) ; autoload edilen harita
     ((memq keymap seen) 'cycle)
     (t (map-keymap (lambda (key binding)
                      (push (cons key (if (keymapp binding)
                                          (rus-map-bindings binding
                                                            (cons keymap seen))
                                        binding))
                            bindings))
                    keymap)
        bindings))))

(defun rus-emacs-state ()
  "SLIME'ın ve Emacs'in paylaşılan durumu: keymap, hook ve display kuralları."
  (let (state)
    (dolist (map rus-maps)
      (when (boundp map)
        (push (cons map (secure-hash 'sha256 (prin1-to-string
                                              (rus-map-bindings
                                               (symbol-value map)))))
              state)))
    (mapatoms
     (lambda (symbol)
       (let ((name (symbol-name symbol)))
         (when (and (default-boundp symbol)
                    (not (string-prefix-p "reverse-ui-" name))
                    (or (memq symbol '(display-buffer-alist
                                       display-buffer-base-action
                                       auto-mode-alist magic-mode-alist
                                       minor-mode-map-alist
                                       emulation-mode-map-alists
                                       slime-contribs slime-lisp-modes
                                       slime-protocol-version))
                        (string-match-p "-\\(hooks?\\|functions?\\)\\'" name)))
           (push (cons symbol (secure-hash 'sha256 (prin1-to-string
                                                    (default-value symbol))))
                 state)))))
    (sort state (lambda (a b) (string< (car a) (car b))))))

(defun rus-state-diff (before after)
  "BEFORE'da olup AFTER'da değişen adlar; yeni yüklenen kütüphane adı değildir."
  (cl-loop for (name . hash) in before
           unless (equal hash (cdr (assq name after))) collect name))

;;; Viewer ve SLIME kurulumu

(defvar rus-load-diff 'not-run)

(defun rus-load-viewer ()
  (let ((before (rus-emacs-state)))
    (load (expand-file-name "integrations/emacs/reverse-ui.el" rus-tree) nil t t)
    (setq rus-load-diff (rus-state-diff before (rus-emacs-state)))))

(defun rus-setup-slime ()
  "ELPA'nın yaptığı gibi autoload'ları yükle; Sahibin SLIME tuşlarını bağla."
  (add-to-list 'load-path (directory-file-name rus-slime))
  (dolist (directory (split-string (rus-env "RUS_DEPENDENCIES") ":"))
    (add-to-list 'load-path directory))
  (load (expand-file-name "slime-autoloads" rus-slime) nil t)
  (setq inferior-lisp-program "sbcl --dynamic-space-size 8192")
  (global-set-key (kbd "C-r") 'slime-compile-region)
  (global-set-key (kbd "C-c C-z") 'slime-repl)
  (global-set-key (kbd "C-<tab>") 'slime-repl-clear-buffer)
  (global-set-key (kbd "C-x <up>") 'slime-previous-note)
  (global-set-key (kbd "C-x <down>") 'slime-next-note)
  (global-set-key (kbd "M-c") 'slime-edit-definition)
  (global-set-key (kbd "M-2") 'slime-who-references)
  (global-set-key (kbd "M-3") 'slime-who-calls))

(defun rus-repl () (slime-output-buffer t))

(defun rus-prompt-ready-p ()
  (with-current-buffer (rus-repl)
    (and (not (slime-rex-continuations))
         (marker-position slime-repl-input-start-mark)
         (= (point-max) slime-repl-input-start-mark)
         (save-excursion
           (goto-char slime-repl-prompt-start-mark)
           (looking-at-p "[^\n]*> ")))))

(defun rus-show-repl ()
  (delete-other-windows)
  (switch-to-buffer (rus-repl))
  (goto-char (point-max)))

(defun rus-repl-eval (form &optional seconds)
  "FORM'u REPL'e yaz, RET'e bas, yeni prompt'u bekle; çıktıyı döndür."
  (rus-show-repl)
  (let ((start (marker-position slime-repl-input-start-mark)))
    (insert form)                       ; paste; RET gerçek tuştur
    (rus-keys ["RET"])
    (rus-wait (concat "REPL sonucu: " form)
              (lambda ()
                (when (sldb-buffers)
                  (error "REPL hatası: %s: %s" form
                         (with-current-buffer (car (sldb-buffers))
                           (buffer-substring-no-properties
                            (point-min) (min (point-max) 400)))))
                (with-current-buffer (rus-repl)
                  (and (> slime-repl-input-start-mark start)
                       (rus-prompt-ready-p))))
              (or seconds 60))
    (with-current-buffer (rus-repl)
      (string-trim (buffer-substring-no-properties
                    (+ start (length form)) slime-repl-prompt-start-mark)))))

(defconst rus-lisp-tables-form
  "(labels ((walk (x)
             (typecase x
               ((or readtable sb-pretty:pprint-dispatch-table
                    sb-pretty::pprint-dispatch-entry)
                (slots x))
               (hash-table (loop for k being the hash-keys of x using (hash-value v)
                                 collect (cons k (walk v))))
               ((and vector (not string)) (map 'list (function walk) x))
               (t x)))
           (slots (x)
             (loop for s in (sb-kernel:dd-slots
                             (sb-kernel:find-defstruct-description (type-of x)))
                   collect (cons (sb-kernel:dsd-name s)
                                 (walk (funcall (sb-kernel:dsd-accessor-name s) x)))))
           (dispatch (char)
             (loop for code below char-code-limit
                   for sub = (code-char code)
                   for f = (and (not (digit-char-p sub))
                                (get-dispatch-macro-character char sub))
                   when f collect (cons code f)))
           (variables ()
             (or (get 'rus-tables :variables)
                 (let (found)
                   (do-all-symbols (s)
                     (let ((name (symbol-name s)))
                       (when (and (or (search \"PRINT\" name) (eql 0 (search \"*READ\" name)))
                                  (boundp s) (not (constantp s)))
                         (pushnew s found))))
                   (setf (get 'rus-tables :variables) found))))
           (global (s)
             (ignore-errors (list (sb-ext:symbol-global-value s))))
           (package-state (p)
             (list (package-name p) (package-nicknames p) (package-use-list p)
                   (package-shadowing-symbols p) (sb-ext:package-locked-p p)
                   (sb-ext:package-local-nicknames p)
                   (loop for s being the external-symbols of p collect s)))
           (snapshot ()
             (append (loop for s in (variables)
                           collect (cons s (copy-tree (cons (symbol-value s) (global s)))))
                     (list (cons :package (package-state *package*))
                           (cons :readtable *readtable*)
                           (cons :pprint-table *print-pprint-dispatch*))
                     (slots *readtable*)
                     (slots *print-pprint-dispatch*)
                     (loop for code below char-code-limit
                           for char = (code-char code)
                           when (and (get-macro-character char)
                                     (ignore-errors
                                      (get-dispatch-macro-character char (code-char 40))
                                      t))
                             collect (cons code (dispatch char))))))
    (let* ((now (snapshot))
           (base (or (get 'rus-tables :base) (setf (get 'rus-tables :base) now))))
      (format t \"~&TABLES ~D ~S~%\" (length now)
              (loop for key in (union (mapcar (function car) now)
                                      (mapcar (function car) base))
                    unless (tree-equal (cdr (assoc key now)) (cdr (assoc key base)))
                      collect key)))
    (values))"
  "Readtable'ı, pprint tablosunu, bütün yazıcı/okuyucu değişkenlerini ve
geçerli paketi ilk çağrıdakiyle karşılaştırır.  Değişkenler elle listelenmez:
adında PRINT geçen veya *READ ile başlayan her bağlı özel değişken, hangi
pakette olursa olsun, thread değeri ve global değeriyle izlenir.
Yerinde değişen her karakter, sözdizimi sınıfı, dispatch alt karakteri veya
pprint kaydı, değişen bölümün adıyla yazılır.  Fonksiyonlar nesne kimliğiyle
karşılaştırılır; adresle yazdırmak çöp toplamadan etkilenirdi.")

(defun rus-lisp-state (features)
  "REPL thread'inin reader/printer durumu; FEATURES doğruysa `*features*' da."
  (concat
   (rus-repl-eval rus-lisp-tables-form)
   "\n"
   (rus-repl-eval
    (format "(let ((v (list (package-name *package*) (sxhash (prin1-to-string *readtable*)) (readtable-case *readtable*) (get-macro-character #\\#) (loop for c across \"'(),;`\\\"|\" collect (get-macro-character c)) (get-dispatch-macro-character #\\# #\\.) *print-base* *print-radix* *print-case* *print-circle* *print-escape* *print-length* *print-level* *print-lines* *print-pretty* *print-readably* *print-right-margin* *print-array* *print-gensym* *print-miser-width* *read-base* *read-default-float-format* *read-eval* (package-name (symbol-package 'cl:car)) %s))) (with-standard-io-syntax (let ((*print-readably* nil)) (format t \"~&~S~%%\" v))) (values))"
            (if features "(copy-list *features*)" "")))))

(defvar rus-lisp-states nil "((core ÖNCE SONRA) (json ÖNCE SONRA)).")

(defvar rus-setup-error nil)
(defun rus-ensure ()
  "Kurulumu bir kez yap; başarısızsa her test aynı nedenle hemen düşer."
  (when rus-setup-error (error "Kurulum: %S" rus-setup-error))
  (condition-case error-data
      (rus-start)
    (error (setq rus-setup-error error-data)
           (signal (car error-data) (cdr error-data)))))

(defun rus-start ()
  "SLIME'ı gerçek `M-x slime' ile başlat ve reverse'i REPL'den yükle."
  (unless (and (fboundp 'slime-connected-p) (slime-connected-p))
    (rus-keys ["M-x"] "slime" ["RET"])
    (rus-wait "SLIME bağlantısı" #'slime-connected-p 300)
    (rus-wait "REPL prompt'u" #'rus-prompt-ready-p 120))
  (when (string= rus-order "slime-first")
    (unless (featurep 'reverse-ui) (rus-load-viewer)))
  (unless rus-lisp-states
    (let (states)
      (dolist (step '((core "\"reverse\"" t) (json "\"reverse/json\"" nil)))
        (let* ((before (rus-lisp-state (nth 2 step)))
               (output (rus-repl-eval
                        (format "(ql:quickload %s)" (nth 1 step)) 600)))
          (unless (string-match-p (regexp-quote (format "(%s)" (nth 1 step))) output)
            (error "Yüklenmedi: %s" output))
          (push (list (car step) before (rus-lisp-state (nth 2 step))) states)))
      (setq rus-lisp-states (nreverse states)))))

(defun rus-file-bytes (file)
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (insert-file-contents-literally file)
    (buffer-string)))

(defun rus-package-file ()
  "Türkçe/Unicode iddia içeren review package; fixture'ın kopyasıdır."
  (let ((file (expand-file-name "package.json" rus-out))
        (coding-system-for-write 'utf-8-unix)
        (coding-system-for-read 'utf-8-unix))
    (with-temp-file file
      (insert-file-contents (expand-file-name
                             "tests/fixtures/emacs-ui/evidence.json" rus-tree))
      (goto-char (point-min))
      (search-forward "\"statement\":\"Claim\"")
      (replace-match "\"statement\":\"İddia: ölçüm ışığı ✓\"" t t))
    file))

(defun rus-render-form (output)
  (format "(multiple-value-bind (h c e r) (reverse-json:read-review-package-file %S) (with-open-file (s %S :direction :output :if-exists :error :external-format :utf-8) (write-string (reverse:render-report (reverse:build-report-model h c e r) :markdown) s)) :rendered)"
          (rus-package-file) output))

(defvar rus-report nil)
(defun rus-report ()
  "SLIME REPL'inde üretilen rapor dosyası."
  (or rus-report
      (let ((file (expand-file-name "report-slime.md" rus-out)))
        (unless (string-match-p ":RENDERED" (rus-repl-eval (rus-render-form file)))
          (error "Rapor üretilmedi"))
        (setq rus-report file))))

(defun rus-viewer (kind)
  (cl-find-if (lambda (buffer)
                (string-prefix-p (format "*reverse %s:" kind) (buffer-name buffer)))
              (buffer-list)))

;;; Testler

(ert-deftest rus/k1-real-arrangement ()
  (rus-ensure)
  (should-not noninteractive)
  (should-not (display-graphic-p))
  (should (string-prefix-p rus-slime (locate-library "slime")))
  (should (memq 'slime-fancy slime-contribs))
  (should (featurep 'slime-repl))
  (should (string-prefix-p rus-tree
                           (slime-eval '(cl:namestring
                                         (asdf:system-source-directory "reverse")))))
  (should (equal slime-protocol-version
                 (slime-eval 'swank::*swank-wire-protocol-version*)))
  (should (string-match-p "\\`5\\b" (rus-repl-eval "(+ 2 3)"))))

(ert-deftest rus/k2-viewer-from-repl ()
  (rus-ensure)
  (rus-repl-eval "(values)")
  (dolist (case `((report "reverse-ui-view-report" ,(rus-report))
                  (evidence "reverse-ui-view-evidence" ,(rus-package-file))))
    (cl-destructuring-bind (kind command file) case
      (rus-show-repl)
      (rus-keys "(+ 40 ")
      (let ((window (selected-window)) (point (point)) (text (buffer-string)))
        (rus-keys ["M-x"] command ["RET"] file ["RET"])
        (let* ((viewer (rus-viewer kind))
               (viewer-window (and viewer (get-buffer-window viewer))))
          (should viewer-window)
          (should (eq (selected-window) window))
          (should (eq (window-buffer window) (rus-repl)))
          (should (= (window-point window) point))
          (should (equal (with-current-buffer (rus-repl) (buffer-string)) text))
          (with-current-buffer viewer
            (should buffer-read-only)
            (should (equal reverse-ui-source-sha256
                           (secure-hash 'sha256 (rus-file-bytes file))))
            (should (equal (encode-coding-string (buffer-string) 'utf-8-unix)
                           (rus-file-bytes file)))
            (should (string-match-p (regexp-quote reverse-ui-source-sha256)
                                    (format-mode-line header-line-format)))
            (dolist (mode '(slime-mode slime-repl-map-mode slime-popup-buffer-mode
                            slime-autodoc-mode slime-editing-mode))
              (should-not (and (boundp mode) (symbol-value mode)))))
          (select-window viewer-window)
          (rus-keys ["q"])
          (should-not (buffer-live-p viewer))
          (should (window-live-p window))
          (should (eq (window-buffer window) (rus-repl)))
          (should (= 1 (length (window-list))))))
      (select-window (get-buffer-window (rus-repl)))
      (let ((start (marker-position slime-repl-input-start-mark)))
        (rus-keys "2)" ["RET"])
        (rus-wait "yarım girdinin sonucu"
                  (lambda () (and (> slime-repl-input-start-mark start)
                                  (rus-prompt-ready-p))))
        (should (string-match-p "^42\\b" (buffer-substring-no-properties
                                         start (point-max))))))))

(ert-deftest rus/k3-load-leaves-slime-alone ()
  (rus-ensure)
  (should (eq rus-load-diff nil)))

(ert-deftest rus/k3-use-leaves-slime-alone ()
  (rus-ensure)
  (let ((report (rus-report)))
    (rus-show-repl)
    ;; Isınma: minibuffer'ın kendi tembel yüklemeleri viewer'a yazılmasın.
    (rus-keys ["M-x"] "ignore" ["RET"])
    (let ((before (rus-emacs-state)))
      (rus-keys ["M-x"] "reverse-ui-view-report" ["RET"] report ["RET"])
      ;; Fotoğraf `should' dışında çekilir: Emacs 29'da `should' kendi formu
      ;; sürerken `signal-hook-function'ı bağlar.
      (let ((diff (rus-state-diff before (rus-emacs-state))))
        (should-not diff))
      (select-window (get-buffer-window (rus-viewer 'report)))
      (should (eq (key-binding (kbd "C-c C-z")) 'slime-repl))
      (should (eq (key-binding (kbd "M-c")) 'slime-edit-definition))
      (rus-keys ["q"])
      (let ((diff (rus-state-diff before (rus-emacs-state))))
        (should-not diff)))))

(ert-deftest rus/k4-repl-state-preserved ()
  (rus-ensure)
  (dolist (entry rus-lisp-states)
    (should (string-match-p "\"COMMON-LISP-USER\"" (nth 1 entry)))
    (should (string-match-p "^TABLES [0-9]+ NIL$" (nth 1 entry)))
    (should (equal (cons (car entry) (nth 1 entry))
                   (cons (car entry) (nth 2 entry))))))

(ert-deftest rus/k4-completion ()
  (rus-ensure)
  (rus-show-repl)
  (rus-keys "(reverse:render-r" ["TAB"])
  (unwind-protect
      (should (string-match-p "\\`(reverse:render-report"
                              (buffer-substring-no-properties
                               slime-repl-input-start-mark (point-max))))
    (delete-region slime-repl-input-start-mark (point-max))))

(ert-deftest rus/k4-edit-definition ()
  (rus-ensure)
  (rus-show-repl)
  (rus-keys "(reverse:render-report" ["M-."])
  (unwind-protect
      (progn
        (should (equal buffer-file-name
                       (expand-file-name "src/report.lisp" rus-tree)))
        (should (looking-at-p "(defun render-report "))
        (should (bound-and-true-p slime-mode)))
    (rus-show-repl)
    (delete-region slime-repl-input-start-mark (point-max))))

(ert-deftest rus/k4-compile-and-load-file ()
  (rus-ensure)
  (rus-report)
  (rus-show-repl)
  (find-file (expand-file-name "src/report.lisp" rus-tree))
  (setq slime-last-compilation-result nil)
  (rus-keys ["C-c C-k"])
  (rus-wait "C-c C-k" (lambda () slime-last-compilation-result) 120)
  (should (slime-compilation-result.successp slime-last-compilation-result))
  (rus-wait "yükleme" (lambda () (not (slime-rex-continuations))))
  (let ((again (expand-file-name "report-recompiled.md" rus-out)))
    (should (string-match-p ":RENDERED" (rus-repl-eval (rus-render-form again))))
    (should (equal (rus-file-bytes again) (rus-file-bytes (rus-report))))))

(ert-deftest rus/k4-debugger-and-viewer ()
  (rus-ensure)
  (let ((report (rus-report)))
    (rus-show-repl)
    (insert "(reverse:render-report 42 :markdown)")
    (rus-keys ["RET"])
    (let ((sldb (rus-wait "SLDB" (lambda () (car (sldb-buffers))))))
      (rus-wait "SLDB içeriği"
                (lambda () (with-current-buffer sldb
                             (save-excursion
                               (goto-char (point-min))
                               (search-forward "INVALID-RECORD-TYPE" nil t)))))
      (select-window (get-buffer-window sldb))
      ;; Debugger açıkken viewer aç/kapat; debugger yerinde kalmalı.
      (rus-keys ["M-x"] "reverse-ui-view-report" ["RET"] report ["RET"])
      (should (eq (window-buffer) sldb))
      (let ((viewer (rus-viewer 'report)))
        (should (get-buffer-window viewer))
        (select-window (get-buffer-window viewer))
        (rus-keys ["q"])
        (should-not (buffer-live-p viewer)))
      (should (buffer-live-p sldb))
      (pop-to-buffer sldb)
      (rus-keys ["a"])
      (rus-wait "SLDB abort" (lambda () (null (sldb-buffers))))
      (rus-wait "abort sonrası prompt" #'rus-prompt-ready-p))
    (should (string-match-p "\\`9\\b" (rus-repl-eval "(* 3 3)")))))

(ert-deftest rus/k5-report-equals-clean-process ()
  (rus-ensure)
  (let* ((clean (expand-file-name "report-clean.md" rus-out))
         (log (expand-file-name "clean-process.log" rus-out))
         ;; Ayrı önbellek: SLIME oturumunun derlediği FASL'lar kullanılmasın.
         (process-environment
          (cons (concat "XDG_CACHE_HOME=" (expand-file-name "clean-cache" rus-out))
                process-environment))
         (status (call-process
                  "sbcl" nil `(:file ,log) nil
                  "--noinform" "--non-interactive" "--no-sysinit" "--no-userinit"
                  "--eval" "(require :asdf)"
                  "--eval" (format "(asdf:initialize-source-registry '(:source-registry (:directory %S) (:tree %S) :ignore-inherited-configuration))"
                                   rus-tree (rus-env "RUS_DEPS"))
                  "--eval" "(asdf:load-system \"reverse/json\")"
                  "--eval" (rus-render-form clean))))
    (should (eql status 0))
    (should (> (length (rus-file-bytes clean)) 100))
    (should (string-search (encode-coding-string "ölçüm ışığı ✓" 'utf-8)
                           (rus-file-bytes clean)))
    (should (equal (rus-file-bytes clean) (rus-file-bytes (rus-report))))))

;;; Giriş

(defun rus-main ()
  "Testleri koş, sonucu ve log'u RUS_OUT'a yaz, çıkış koduyla kapan."
  (setq message-log-max t
        create-lockfiles nil
        make-backup-files nil
        ring-bell-function #'ignore)
  (let ((exit 1) (line "setup-failed"))
    (condition-case error-data
        (progn
          (when (string= rus-order "viewer-first") (rus-load-viewer))
          (rus-setup-slime)
          (let* ((stats (ert-run-tests-batch "\\`rus/"))
                 (total (ert-stats-total stats))
                 (ok (ert-stats-completed-expected stats))
                 (skipped (ert-stats-skipped stats)))
            (setq line (format "tests=%d ok=%d unexpected=%d skipped=%d emacs=%s slime=%s sbcl=%s"
                               total ok (ert-stats-completed-unexpected stats)
                               skipped emacs-version
                               (bound-and-true-p slime-protocol-version)
                               (ignore-errors
                                 (slime-eval '(cl:lisp-implementation-version)))))
            (when (= total ok rus-test-count) (setq exit 0)))
          (ignore-errors
            (let ((coding-system-for-write 'utf-8-unix))
              (with-current-buffer (rus-repl)
                (write-region nil nil (expand-file-name "repl.log" rus-out)
                              nil 'quiet))))
          (ignore-errors
            (let ((process (slime-inferior-process)))
              (slime-quit-lisp t)
              (rus-wait "SBCL kapanışı" (lambda () (not (process-live-p process)))
                        20))))
      ;; `debug': Emacs 29 ERT'si hatayı debugger ile yakalar; onsuz bu
      ;; condition-case ilk başarısız testte bütün koşumu keserdi.
      ((debug error) (message "SETUP: %S" error-data)))
    (let ((coding-system-for-write 'utf-8-unix))
      (with-current-buffer (messages-buffer)
        (write-region nil nil (expand-file-name "messages.log" rus-out) nil 'quiet))
      (write-region (format "REV-SLIME-LIVE/1 order=%s %s exit=%d\n"
                            rus-order line exit)
                    nil (expand-file-name "result.txt" rus-out) nil 'quiet))
    (dolist (process (process-list)) (set-process-query-on-exit-flag process nil))
    (kill-emacs exit)))

;;; reverse-ui-slime-tests.el ends here
