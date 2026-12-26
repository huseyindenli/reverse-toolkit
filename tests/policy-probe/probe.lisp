;;;; probe.lisp — derleme anı politikasını yakalar.

(defpackage #:reverse-policy-probe
  (:use #:cl)
  (:export #:policy-snapshot
           #:compile-time-policy
           #:*probe-policy*))

(in-package #:reverse-policy-probe)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun policy-snapshot ()
    "Geçerli derleyici politikasını, nitelik adına göre sıralı
((nitelik değer) ...) listesi olarak döndürür. SBCL-iç `sb-c::*policy*` ve
`sb-c::policy-to-decl-spec` kullanır (SBCL 2.6.3'te runtime doğrulandı); bunlar
yoksa hata sinyaller."
    (let ((var (find-symbol "*POLICY*" "SB-C"))
          (fn (find-symbol "POLICY-TO-DECL-SPEC" "SB-C")))
      (unless (and var fn (boundp var) (fboundp fn))
        (error "SBCL politika iç API'si bulunamadı."))
      (sort (mapcar (lambda (entry)
                      (list (string-downcase (symbol-name (first entry)))
                            (second entry)))
                    (funcall fn (symbol-value var)))
            #'string< :key #'first))))

(defmacro compile-time-policy ()
  "Bu makronun açıldığı derleme anındaki politikayı sabit olarak gömer."
  `',(policy-snapshot))

(defparameter *probe-policy* (compile-time-policy)
  "Bu dosyanın derlendiği andaki politika.")
