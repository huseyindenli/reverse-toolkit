;;;; src/json/package.lisp — REVERSE-JSON paketi.
;;;;
;;;; Sözleşme: contracts/DATA-ADAPTER.md §3.1 (exact on export). Kayıt:
;;;; governance/DECISIONS.md S-0014 + A1–A3 (P-0017). Core'un private
;;;; sembollerine yalnız `reverse::` önekiyle erişilir; bu paket başka paket
;;;; tanımlamaz.

(defpackage #:reverse-json
  (:use #:cl)
  (:export #:decode-review-package
           #:read-review-package-file
           #:encode-review-package
           #:write-review-package-file
           #:encode-report-model
           #:write-report-model-file
           #:json-adapter-error
           #:json-adapter-error-code
           #:json-adapter-error-path
           #:json-adapter-error-cause))

(in-package #:reverse-json)
