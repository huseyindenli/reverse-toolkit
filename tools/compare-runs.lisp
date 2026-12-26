;;;; tools/compare-runs.lisp — REV-MANUAL-CORE-01-S5 profil karşılaştırıcısı CLI.
;;;;
;;;; Kullanım (herhangi bir dizinden):
;;;;
;;;;   sbcl --noinform --non-interactive --no-sysinit --no-userinit \
;;;;        --load tools/compare-runs.lisp --end-toplevel-options A B
;;;;
;;;; `--noinform` ilk argümandır: SBCL runtime banner'ını aksi halde stdout'a
;;;; basar ve tek-satır çıktı şartı bozulur (S-0010-A3).
;;;;
;;;; A ve B, iki koşucu sürecinin (tools/run-tests.lisp) tam stdout'unu taşıyan
;;;; dosyalardır. Sözleşme: governance/DECISIONS.md S-0010 K5, S-0010-A1 K5 ve
;;;; S-0010-A2 V1. Mantık tests/run-compare.lisp'tedir; bu dosya yalnız onu
;;;; kendi konumuna göre yükler, tek `REV-CMP/1` satırını stdout'a basar ve
;;;; sonucun exit kodunu döndürür (equal 0, different 1, rejected 2).
;;;; Dosya yazmaz, ağ veya alt süreç kullanmaz.

(load (merge-pathnames "../tests/run-compare.lisp" *load-truename*))

(let ((result (reverse-compare:compare-paths (rest sb-ext:*posix-argv*))))
  (write-line (reverse-compare:result-line result) *standard-output*)
  (finish-output *standard-output*)
  (sb-ext:exit :code (reverse-compare:result-exit result) :abort t))
