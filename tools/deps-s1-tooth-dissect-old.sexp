;;;; tools/deps-s1-tooth-dissect-old.sexp — DEPENDENCY-PATH-RED-001 dişi.
;;;; Yalnız `--select DEPENDENCY-PATH-RED-001` ile kullanılır. Source registry'yi
;;;; yasak `dissect-20241012-git` dizinine yönlendirir; izin denetimi yine
;;;; tools/deps-s1.sexp kaydına göre yapılır ve koşu
;;;; `dependency-path-violation` ile başarısız olmalıdır.

(:format "reverse-deps-tooth/1"
 :registry-releases ("alexandria-20241012-git"
                     "bordeaux-threads-v0.9.4"
                     "cl-ppcre-20250622-git"
                     "dissect-20241012-git"
                     "global-vars-20141106-git"
                     "rove-20260101-git"
                     "trivial-features-20250622-git"
                     "trivial-garbage-20231021-git"
                     "trivial-gray-streams-20241012-git"))
