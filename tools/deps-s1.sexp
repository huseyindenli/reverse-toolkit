;;;; tools/deps-s1.sexp — S1 test bağımlılık kaydı.
;;;; Kaynak: governance/DECISIONS.md S-0005 + S-0005-A1 + S-0005-A2 (P-0004,
;;;; P-0005). Güvenilir, sürümlü repo dosyasıdır; koşucu `*read-eval*` kapalı
;;;; okur. Bağımlılık kök dizini koşucuya `--deps-root` ile verilir.
;;;; S-0014: `reverse/json` için shasht, closer-mop ve trivial-do release'leri
;;;; (seçim S-0012 + A1 + A2 / P-0015, kanıt R-0012, contract §12.1).

(:format "reverse-deps/1"
 :dist "quicklisp"
 :dist-version "2026-01-01"
 :project ("reverse" "reverse/tests" "reverse/json" "reverse/json-tests"
           "reverse/sbcl-trace" "reverse/sbcl-trace-tests"
           "reverse/binutils" "reverse/binutils-tests"
           "reverse/tool-evidence" "reverse/tool-evidence-tests"
           "reverse-policy-probe")
 :toolchain ("asdf" "asdf-package-system" "uiop")
 :releases ("alexandria-20241012-git"
            "bordeaux-threads-v0.9.4"
            "cl-ppcre-20250622-git"
            "closer-mop-20260101-git"
            "dissect-20260101-git"
            "global-vars-20141106-git"
            "rove-20260101-git"
            "shasht-20260101-git"
            "trivial-do-20220331-git"
            "trivial-features-20250622-git"
            "trivial-garbage-20231021-git"
            "trivial-gray-streams-20241012-git")
 :forbidden ("dissect-20241012-git"))
