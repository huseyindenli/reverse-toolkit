(in-package "REVERSE-BINUTILS")

;;; Mnemonic extraction, N1 word walk and the NOP family
;;; (contracts/BINUTILS-ADAPTER.md section 8), and the section/FUNC model
;;; (section 6.3).

(defun %token-character-p (character)
  (not (or (char= character (char " " 0)) (char= character (code-char 9)))))

(defun %string-tokens (string)
  "List of (start . end) token bounds of STRING, in order."
  (let ((tokens '()) (position 0) (count (length string)))
    (loop
      (loop while (and (< position count)
                       (not (%token-character-p (char string position))))
            do (incf position))
      (when (>= position count)
        (return (nreverse tokens)))
      (let ((start position))
        (loop while (and (< position count)
                         (%token-character-p (char string position)))
              do (incf position))
        (push (cons start position) tokens)))))

(defun %prefix-word-p (word)
  (member word '("rep" "repz" "repnz" "notrack" "lock" "data16" "cs" "bnd")
          :test (function string=)))

(defun %mnemonic-and-operands (string)
  "(values mnemonic operands) as fresh strings.  K7 guarantees a token."
  (let* ((tokens (%string-tokens string))
         (first-token (subseq string (car (first tokens)) (cdr (first tokens))))
         (used (if (and (%prefix-word-p first-token) (second tokens)) 2 1))
         (last-used (nth (1- used) tokens))
         (mnemonic (if (= used 2)
                       (concatenate 'string first-token " "
                                    (subseq string (car (second tokens))
                                            (cdr (second tokens))))
                       first-token))
         (rest-start (cdr last-used)))
    (loop while (and (< rest-start (length string))
                     (not (%token-character-p (char string rest-start))))
          do (incf rest-start))
    (values (%fresh-string mnemonic)
            (%fresh-string (subseq string rest-start)))))

(defun %mnemonic (string)
  (values (%mnemonic-and-operands string)))

(defun %split-words (mnemonic)
  "MNEMONIC's words (tokens joined by one SP)."
  (mapcar (lambda (bounds) (subseq mnemonic (car bounds) (cdr bounds)))
          (%string-tokens mnemonic)))

(defun %word-equal-p (gcc objdump)
  "Section 8.2: prefix words exactly equal; the last word equal or gcc's is
objdump's plus exactly one b/w/l/q suffix."
  (let ((left (%split-words gcc)) (right (%split-words objdump)))
    (and (= (length left) (length right))
         ;; MUTANT-ANCHOR M22: every prefix word is compared, not only the last.
         (every (function string=) (butlast left) (butlast right))
         (let ((last-left (car (last left))) (last-right (car (last right))))
           (or (string= last-left last-right)
               ;; MUTANT-ANCHOR M21: one trailing b/w/l/q suffix is tolerated.
               (and (= (length last-left) (1+ (length last-right)))
                    (string= last-left last-right :end1 (length last-right))
                    (find (char last-left (length last-right)) "bwlq")))))))

(defun %trim-spaces (string)
  (string-trim " " string))

(defun %nop-family-p (text)
  "Fullmatch of (?:data16 )*(?:cs )?nop[lw]?(?: .*)?|xchg +%ax,%ax on TEXT
with leading/trailing ASCII SP removed."
  (let* ((string (%trim-spaces text))
         (count (length string))
         (position 0))
    (flet ((prefix-at (literal)
             (let ((stop (+ position (length literal))))
               (and (<= stop count) (string= string literal :start1 position :end1 stop)
                    stop))))
      (or (progn
            (loop for stop = (prefix-at "data16 ")
                  while stop do (setf position stop))
            (let ((stop (prefix-at "cs ")))
              (when stop (setf position stop)))
            (let ((stop (prefix-at "nop")))
              (when stop
                (setf position stop)
                (when (and (< position count)
                           (find (char string position) "lw"))
                  (incf position))
                (or (= position count)
                    (char= (char string position) (char " " 0))))))
          (let ((after (and (>= count 4) (string= string "xchg" :end1 4) 4)))
            (when after
              (let ((operand (position-if-not
                              (lambda (character) (char= character (char " " 0)))
                              string :start after)))
                (and operand (> operand after)
                     (string= string "%ax,%ax" :start1 operand)))))))))

(defun %n1-p (gcc-mnemonics objdump-texts)
  "Section 8.2 N1 walk."
  (let ((gcc gcc-mnemonics) (objdump objdump-texts))
    (loop
      (when (and (null gcc) (null objdump))
        (return t))
      (cond ((and gcc objdump (%word-equal-p (first gcc) (%mnemonic (first objdump))))
             (pop gcc)
             (pop objdump))
            ;; MUTANT-ANCHOR M20: objdump NOP-family tail/padding skip.
            ((and objdump
                  (%nop-family-p (first objdump))
                  (or (null gcc)
                      (not (and (>= (length (first gcc)) 3)
                                (string= (first gcc) "nop" :end1 3)))))
             (pop objdump))
            (t (return nil))))))

;;; Section/FUNC model.

(defstruct (%function (:constructor %make-function
                          (section-index section-name value size name)))
  section-index section-name value size name)

(defun %executable-row-p (row)
  (and (string= (%section-row-type row) "PROGBITS")
       (find (char "X" 0) (%section-row-flags row))))

(defun %ndx-index (ndx)
  "Numeric Ndx as a small integer, or NIL."
  (when (%numeric-ndx-p ndx)
    (let ((value 0))
      (dotimes (index (length ndx) value)
        (setf value (min +decimal-cap+
                         (+ (* value 10)
                            (- (char-code (char ndx index)) 48))))))))

(defun %function< (left right)
  "Envelope FUNC order: section index, value, name."
  (cond ((/= (%function-section-index left) (%function-section-index right))
         (< (%function-section-index left) (%function-section-index right)))
        ((/= (%function-value left) (%function-value right))
         (< (%function-value left) (%function-value right)))
        (t (and (string< (%function-name left) (%function-name right)) t))))

(defun %build-functions (section-rows symbol-rows)
  "(values envelope-functions excluded) where EXCLUDED is a list of
(section-name-or-:not-applicable name value) in symbol input order."
  (let ((functions '()) (excluded '()))
    (dolist (row symbol-rows)
      (when (string= (%symbol-row-type row) "FUNC")
        (let* ((index (%ndx-index (%symbol-row-ndx row)))
               (section (and index (find index section-rows
                                         :key (function %section-row-index)))))
          (if (and section (%executable-row-p section))
              (push (%make-function index (%section-row-name section)
                                    (%symbol-row-value row) (%symbol-row-size row)
                                    (%symbol-row-name row))
                    functions)
              (push (list (if section (%section-row-name section) :not-applicable)
                          (%symbol-row-name row) (%symbol-row-value row))
                    excluded)))))
    (values (stable-sort (nreverse functions) (function %function<))
            (nreverse excluded))))

(defun %function-owner (functions section-name address)
  "First envelope FUNC (in envelope order) of SECTION-NAME whose half-open
range contains ADDRESS, or NIL."
  (dolist (candidate functions nil)
    (when (and (string= (%function-section-name candidate) section-name)
               (<= (%function-value candidate) address)
               (< address (+ (%function-value candidate) (%function-size candidate))))
      (return candidate))))
