(in-package "REVERSE-TOOL-EVIDENCE")

;;; contracts/TOOL-EVIDENCE.md section 4.1: the bridge condition, its two
;;; readers and the private signalling helper.  The report prints only the
;;; code and the field.

(define-condition tool-evidence-error (error)
  ((code :initarg :code :reader tool-evidence-error-code)
   (field :initarg :field :reader tool-evidence-error-field))
  (:report
   (lambda (condition stream)
     (format stream "Tool evidence error ~S in ~S."
             (tool-evidence-error-code condition)
             (tool-evidence-error-field condition)))))

(defun %bridge-error (code field)
  (error 'tool-evidence-error :code code :field field))
