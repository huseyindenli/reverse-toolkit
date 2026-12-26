(in-package "REVERSE-BINUTILS")

;;; contracts/BINUTILS-ADAPTER.md section 4.1: the adapter condition, its four
;;; readers and the private signalling helper.

(define-condition binutils-adapter-error (error)
  ((code :initarg :code :reader binutils-adapter-error-code)
   (field :initarg :field :reader binutils-adapter-error-field)
   (line-index :initarg :line-index :initform nil
               :reader binutils-adapter-error-line-index)
   (octet-offset :initarg :octet-offset :initform nil
                 :reader binutils-adapter-error-octet-offset))
  (:report
   (lambda (condition stream)
     (format stream "Binutils adapter error ~S in ~S~@[ at line ~D~]~@[ octet ~D~]."
             (binutils-adapter-error-code condition)
             (binutils-adapter-error-field condition)
             (binutils-adapter-error-line-index condition)
             (binutils-adapter-error-octet-offset condition)))))

(defun %adapter-error (code field &optional line-index octet-offset)
  (error 'binutils-adapter-error :code code :field field
                                 :line-index line-index
                                 :octet-offset octet-offset))
