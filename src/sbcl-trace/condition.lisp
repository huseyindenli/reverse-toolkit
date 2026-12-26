(in-package "REVERSE-SBCL-TRACE")

(define-condition sbcl-trace-error (error)
  ((code :initarg :code :reader sbcl-trace-error-code)
   (field :initarg :field :initform nil :reader sbcl-trace-error-field)
   (octet-offset :initarg :octet-offset :initform nil
                 :reader sbcl-trace-error-octet-offset))
  (:report
   (lambda (condition stream)
     (format stream "SBCL trace error ~S~@[ in ~S~]~@[ at octet ~D~]."
             (sbcl-trace-error-code condition)
             (sbcl-trace-error-field condition)
             (sbcl-trace-error-octet-offset condition)))))

(defun %trace-error (code &optional field octet-offset)
  (error 'sbcl-trace-error :code code :field field
                           :octet-offset octet-offset))
