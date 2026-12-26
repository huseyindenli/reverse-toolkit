;;;; tests/binutils/properties.lisp - T13 input invariance, T14 fresh output
;;;; and T15 mutation isolation (S-0034 6).
;;;;
;;;; These properties compare production with itself, not with the oracle,
;;;; so a semantic production mutant (S-0034 10) can only fail CASE
;;;; assertions.  Their non-vacuity in the GREEN run rests on the CASE
;;;; assertions for the same inputs (check/all-pass and golden/*), which
;;;; require an envelope.

(in-package "REVERSE/BINUTILS-TESTS/ACCEPTANCE")

(defun %golden-inputs ()
  "(name positional keywords) for each golden vector."
  (mapcar (lambda (spec)
            (multiple-value-bind (positional keywords) (funcall (getf spec :inputs))
              (list (spec-id spec) positional keywords)))
          (golden-case-specs)))

(deftest inputs-and-caller-values-unchanged
  (dolist (row (cons (list "check/all-pass" (base-positional) (base-keywords))
                     (%golden-inputs)))
    (destructuring-bind (name positional keywords) row
      (let ((positional-copy (deep-copy positional))
            (keywords-copy (deep-copy keywords))
            (positional-cells (copy-list positional))
            (keyword-cells (copy-list keywords)))
        (call-adapter positional keywords)
        (ok (and (= (length positional) 7)
                 (value= positional-copy positional)
                 (every #'eq positional-cells positional))
            (format nil "T13 ~A positional values" name))
        (ok (and (= (length keywords) 16)
                 (value= keywords-copy keywords)
                 (every #'eq keyword-cells keywords))
            (format nil "T13 ~A keyword values" name)))))
  (note-acceptance :T13 'inputs-and-caller-values-unchanged))

(deftest all-mutable-output-objects-are-unique
  (dolist (row (cons (list "check/all-pass" (base-positional) (base-keywords))
                     (%golden-inputs)))
    (destructuring-bind (name positional keywords) row
      (let ((outputs (loop repeat 2
                           for result = (call-adapter positional keywords)
                           when (eq (first result) :value)
                             collect (second result))))
        (ok (null (output-sharing-violations outputs positional keywords))
            (format nil "T14 ~A envelope, inputs and two calls" name)))))
  (note-acceptance :T14 'all-mutable-output-objects-are-unique))

(defun %mutate-envelope (envelope)
  "Mutates a string, an octet vector and two vectors of ENVELOPE in place,
when present; returns ENVELOPE."
  (let ((format-name (getf envelope :format)))
    (when (and (stringp format-name) (plusp (length format-name)))
      (setf (char format-name 0) #\X)))
  (let* ((sections (getf envelope :sections))
         (section (and (simple-vector-p sections) (plusp (length sections))
                       (svref sections 0)))
         (instructions (and (listp section) (getf section :instructions)))
         (instruction (and (simple-vector-p instructions)
                           (plusp (length instructions))
                           (svref instructions 0))))
    (when (listp instruction)
      (let ((bytes (getf instruction :bytes)) (text (getf instruction :text)))
        (when (and (vectorp bytes) (plusp (length bytes)))
          (setf (aref bytes 0) 255))
        (when (and (stringp text) (plusp (length text)))
          (setf (char text 0) #\Y))))
    (when (and (simple-vector-p instructions) (plusp (length instructions)))
      (setf (svref instructions 0) :mutated)))
  (let ((checks (getf envelope :checks)))
    (when (and (simple-vector-p checks) (plusp (length checks)))
      (setf (svref checks 0) :mutated)))
  envelope)

(deftest returned-object-mutation-is-isolated
  (let* ((positional (base-positional))
         (keywords (base-keywords))
         (call-1 (call-adapter positional keywords)))
    (when (eq (first call-1) :value)
      (let* ((envelope (second call-1))
             (original (deep-copy envelope))
             (mirrored (%mutate-envelope (deep-copy envelope))))
        (%mutate-envelope envelope)
        (ok (value= mirrored envelope) "T15 mutation reaches no other field")
        (let ((call-2 (call-adapter positional keywords)))
          (ok (and (eq (first call-2) :value) (value= original (second call-2)))
              "T15 next call is unaffected")))))
  (note-acceptance :T15 'returned-object-mutation-is-isolated))
