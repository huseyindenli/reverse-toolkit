(in-package "REVERSE-BINUTILS")

;;; K1-K4 and K6 (contracts/BINUTILS-ADAPTER.md sections 3 and 4.3).

(defun %octet-vector-p (value)
  (typep value '(vector (unsigned-byte 8))))

(defun %check-positional-types (fields values)
  "K1: shallow positional types in signature order."
  (loop for field in fields
        for value in values
        do (unless (if (eq field :raw-sections)
                       (vectorp value)
                       (%octet-vector-p value))
             (%adapter-error :invalid-argument field))))

(defun %utf8-octet-count (string)
  "UTF-8 length of STRING, or NIL when a surrogate code point makes it
unencodable."
  (let ((total 0))
    (dotimes (index (length string) total)
      (let ((code (char-code (char string index))))
        (cond ((< code 128) (incf total 1))
              ((< code 2048) (incf total 2))
              ((<= 55296 code 57343) (return nil))
              ((< code 65536) (incf total 3))
              (t (incf total 4)))))))

(defun %utf8-provenance-p (value)
  (and (stringp value)
       (let ((count (%utf8-octet-count value)))
         (and count (<= 1 count 256)))))

(defun %sha256-text-p (value)
  (and (stringp value)
       (= (length value) 64)
       (every (lambda (character)
                (let ((code (char-code character)))
                  (or (<= 48 code 57) (<= 97 code 102))))
              value)))

(defun %object-name-p (value)
  (and (stringp value)
       (<= 1 (length value) 255)
       (every (lambda (character)
                (let ((code (char-code character)))
                  (and (< code 128) (%name-octet-p code))))
              value)))

(defun %ascii-string-p (value)
  (and (stringp value)
       (<= 1 (length value) 256)
       (every (lambda (character) (< (char-code character) 128)) value)))

(defun %toolchain-literal ()
  "gnu-binutils-2.42-4ubuntu2.12+gcc-13.3.0-6ubuntu2~24.04.2+x86_64-linux-gnu")

(defun %check-provenance (entries)
  "K2 then K3.  ENTRIES is a list of (field value supplied-p) in contract
order; each field is checked for missing, then grammar, before the next."
  (dolist (entry entries)
    (destructuring-bind (field value supplied-p) entry
      (unless supplied-p
        (%adapter-error :missing-provenance field))
      (unless (ecase field
                ((:run-id :source-id) (%utf8-provenance-p value))
                ((:source-sha256 :object-sha256) (%sha256-text-p value))
                (:object-name (%object-name-p value))
                (:optimization (or (eq value :o0) (eq value :o2)))
                (:material-origin (keywordp value))
                (:toolchain-id (%ascii-string-p value)))
        (%adapter-error :invalid-provenance field))))
  (let ((origin (second (assoc :material-origin entries)))
        (toolchain (second (assoc :toolchain-id entries))))
    (unless (eq origin :first-party)
      (%adapter-error :unsupported-provenance :material-origin))
    (unless (string= toolchain (%toolchain-literal))
      (%adapter-error :unsupported-provenance :toolchain-id))))

(defun %check-sizes (text-fields texts raw-sections)
  "K4: individual text sizes in signature order, the text total, then the
raw entry count."
  (let ((total 0))
    (loop for field in text-fields
          for text in texts
          do (let ((count (length text)))
               (unless (<= 1 count +max-text-octets+)
                 (%adapter-error :input-size field))
               (incf total count)))
    ;; MUTANT-ANCHOR M26: a valid-per-text total overflow reports :gcc-assembly.
    (when (> total +max-text-total+)
      (%adapter-error :input-size :gcc-assembly))
    (unless (<= 1 (length raw-sections) +max-raw-entries+)
      (%adapter-error :input-size :raw-sections))))

(defun %raw-section-name-p (value)
  (and (stringp value)
       (>= (length value) 2)
       (char= (char value 0) (char "." 0))
       (every (lambda (character)
                (let ((code (char-code character)))
                  (and (< code 128) (%name-octet-p code))))
              value)))

(defun %check-raw-entries (raw-sections)
  "K6: entry shape, name, duplicate and octet type in order; the running
octet total is checked before a valid current entry is added.  Returns a
list of (name . fresh-simple-octets) in input order."
  (let ((total 0) (seen '()) (entries '()))
    (dotimes (index (length raw-sections))
      (let ((entry (aref raw-sections index)))
        (unless (and (vectorp entry) (= (length entry) 2))
          (%adapter-error :malformed-input :raw-sections))
        (let ((name (aref entry 0)) (octets (aref entry 1)))
          (unless (and (%raw-section-name-p name)
                       (not (member name seen :test (function string=)))
                       (%octet-vector-p octets))
            (%adapter-error :malformed-input :raw-sections))
          ;; MUTANT-ANCHOR M25: the raw octet total limit is strict (>).
          (when (> (+ total (length octets)) +max-raw-total+)
            (%adapter-error :input-size :raw-sections))
          (incf total (length octets))
          (push name seen)
          (push (cons (%fresh-string name) (%simple-octets octets)) entries))))
    (nreverse entries)))
