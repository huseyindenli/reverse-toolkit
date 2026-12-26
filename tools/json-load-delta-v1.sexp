;;;; tools/json-load-delta-v1.sexp — JSON-LOAD-DELTA beklenen yükleme deltası
;;;; (S-0014). Kaynak: contracts/DATA-ADAPTER.md §12.2 ve S1 R2 T20 gözlemi.
;;;; Temiz süreçte yalnız `reverse` ve `reverse/json` yüklendikten sonra:
;;;; yüklü sistemlerin tam listesi ve yükleme öncesine göre eklenen
;;;; package/feature adları exact bu kayıttır.

(:format "reverse-json-load-delta/1"
 :systems ("asdf" "asdf-package-system" "closer-mop" "reverse" "reverse/json"
           "shasht" "trivial-do" "uiop")
 :packages-added ("CLOSER-COMMON-LISP" "CLOSER-COMMON-LISP-USER" "CLOSER-MOP"
                  "REVERSE" "REVERSE-JSON" "SHASHT" "TRIVIAL-DO")
 :features-added ("CLOSER-MOP"))
