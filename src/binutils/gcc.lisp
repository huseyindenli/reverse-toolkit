(in-package "REVERSE-BINUTILS")

;;; gcc -S state machine (contracts/BINUTILS-ADAPTER.md section 5.5): EMPTY,
;;; DIRECTIVE, INSTRUCTION, NAMED-LABEL or NUMERIC-LABEL per line.  Operands
;;; are not parsed; only each FUNC's mnemonic sequence is kept.

(defun %gcc-label-first-octet-p (octet)
  "[A-Za-z_.$]"
  (or (%alpha-octet-p octet) (= octet 95) (= octet 46) (= octet 36)))

(defun %gcc-label-rest-octet-p (octet)
  "[A-Za-z0-9_.$]"
  (or (%gcc-label-first-octet-p octet) (%digit-octet-p octet)))

(defun %gcc-line-class (text start end)
  (let ((length (- end start)))
    (cond ((= length 0) :empty)
          ((and (>= length 2) (= (aref text start) 9) (= (aref text (1+ start)) 46))
           :directive)
          ((and (>= length 2) (= (aref text start) 9)
                (< (%run-end text (1+ start) end
                             (lambda (octet) (not (%token-octet-p octet))))
                   end))
           :instruction)
          ((and (>= length 2)
                (%gcc-label-first-octet-p (aref text start))
                (= (%run-end text (1+ start) end (function %gcc-label-rest-octet-p))
                   (1- end))
                (= (aref text (1- end)) 58))
           :named-label)
          ((and (>= length 2)
                (= (%run-end text start end (function %digit-octet-p)) (1- end))
                (= (aref text (1- end)) 58))
           :numeric-label)
          (t nil))))

(defun %parse-gcc (text mnemonic-function)
  "Hash table FUNC-name -> list of mnemonics in order.  MNEMONIC-FUNCTION maps
an instruction body string (after the TAB) to its mnemonic."
  (let* ((starts (%line-starts text))
         (lines (%line-count starts))
         (functions (make-hash-table :test 'equal))
         (current nil))
    (dotimes (line lines)
      (let* ((start (%line-start starts line))
             (end (%line-end starts line)))
        (case (%gcc-line-class text start end)
          ((:empty :directive))
          (:instruction
           (when current
             (push (funcall mnemonic-function (%octets-string text (1+ start) end))
                   (gethash current functions))))
          (:named-label
           (let ((name (%octets-string text start (1- end))))
             (unless (and (>= (length name) 2)
                          (char= (char name 0) (char "." 0))
                          (char= (char name 1) (char "L" 0)))
               (when (nth-value 1 (gethash name functions))
                 (%adapter-error :malformed-input :gcc-assembly line start))
               (setf current name)
               (setf (gethash name functions) '()))))
          ;; MUTANT-ANCHOR M13: a numeric local label never opens a FUNC.
          (:numeric-label)
          (t (%adapter-error :malformed-input :gcc-assembly line start)))))
    (maphash (lambda (name mnemonics)
               (setf (gethash name functions) (reverse mnemonics)))
             functions)
    functions))
