(in-package "REVERSE-BINUTILS")

;;; nm -S state machine (contracts/BINUTILS-ADAPTER.md section 5.4): exactly
;;; WITH-SIZE, SIZELESS or UNDEFINED per line.

(defstruct (%nm-row (:constructor %make-nm-row (kind value size type name)))
  kind value size type name)

(defun %nm-type-and-name (text start end)
  "\"T NAME\" from START to END: (values type-octet name-start), or NIL."
  (when (and (< (+ start 2) end)
             (%alpha-octet-p (aref text start))
             (= (aref text (1+ start)) 32)
             (= (%run-end text (+ start 2) end (function %token-octet-p)) end))
    (values (aref text start) (+ start 2))))

(defun %nm-row-fields (text start end)
  "One nm line as a %NM-ROW, or NIL."
  (let ((value-end (%hex-exact text start end 16)))
    (if value-end
        (let* ((size-start (%literal-end text value-end end " "))
               (size-end (and size-start (%hex-exact text size-start end 16)))
               (sized-rest (and size-end (%literal-end text size-end end " "))))
          (multiple-value-bind (type name-start)
              (and sized-rest (%nm-type-and-name text sized-rest end))
            (if type
                (%make-nm-row :with-size
                              (%hex-value text start value-end)
                              (%hex-value text size-start size-end)
                              (code-char type)
                              (%octets-string text name-start end))
                (multiple-value-bind (type name-start)
                    (and size-start (%nm-type-and-name text size-start end))
                  (when type
                    (%make-nm-row :sizeless
                                  (%hex-value text start value-end)
                                  nil
                                  (code-char type)
                                  (%octets-string text name-start end)))))))
        (let ((type-start (%space-end text start end)))
          (when (> type-start start)
            (multiple-value-bind (type name-start)
                (%nm-type-and-name text type-start end)
              (when type
                (%make-nm-row :undefined nil nil (code-char type)
                              (%octets-string text name-start end)))))))))

(defun %parse-nm (text)
  "Rows in input order."
  (let* ((starts (%line-starts text))
         (lines (%line-count starts))
         (rows '()))
    (dotimes (line lines (nreverse rows))
      (let* ((start (%line-start starts line))
             (row (%nm-row-fields text start (%line-end starts line))))
        (unless row
          (%adapter-error :malformed-input :nm-symbols line start))
        (push row rows)))))
