;;;; src/observation-summary.lisp — `compare-observations` ve
;;;; `summarize-test-results` (B15).
;;;;
;;;; Sözleşme: contracts/MANUAL-CORE.md §2.4, §3.7–3.8, §4.3, §7.6–7.7.
;;;; Donmuş metin: governance/DECISIONS.md S-0022 + S-0022-A1. Bu dosyanın
;;;; exact metni S-0022-A1'de dondurulmuştur; saflığın güven kökü bu metnin
;;;; bağımsız incelemesidir. Kapı adımları sırayla uygulanır ve ilk kusur tek
;;;; condition'ı belirler; seçim adımları condition üretmez.

(in-package #:reverse)

;;; ---------------------------------------------------------------------------
;;; Condition ve çıktı kayıtları (private)

(define-condition unexpected-evidence-kind (manual-contract-error)
  ((evidence-id :initarg :evidence-id
                :reader unexpected-evidence-kind-evidence-id)
   (expected-kind :initarg :expected-kind
                  :reader unexpected-evidence-kind-expected-kind)
   (actual-kind :initarg :actual-kind
                :reader unexpected-evidence-kind-actual-kind)))

(defstruct observation-comparison-record
  (claim-id +missing+ :read-only t)
  (outcome +missing+ :read-only t)
  (shared-verdict +missing+ :read-only t)
  (left-evidence-ids +missing+ :read-only t)
  (right-evidence-ids +missing+ :read-only t))

(defstruct test-results-summary-record
  (total-count +missing+ :read-only t)
  (supported-count +missing+ :read-only t)
  (contradicted-count +missing+ :read-only t)
  (inconclusive-count +missing+ :read-only t)
  (not-run-count +missing+ :read-only t)
  (claim-ids +missing+ :read-only t))

;;; ---------------------------------------------------------------------------
;;; Ortak kapı adımları

(defun check-unique-ids (ids)
  "Bölüm 6 adım 4 kuralı: yalnız geçerli kimlikler katılır; kendinden önceki
bir kimliğe eşit ilk kimlik `global-id-collision` sinyaller."
  (let ((seen (make-hash-table :test 'equal)))
    (dolist (id ids)
      (when (id-p id)
        (when (gethash id seen)
          (error 'global-id-collision :id (copy-seq id)))
        (setf (gethash id seen) t)))))

(defun check-evidence-records (records expected-kind)
  "Bölüm 7.6 kapı adımları 5–6: önce bütün kayıtların doğrulaması, sonra
türleri; ikisi de RECORDS sırasıyla."
  (dolist (record records)
    (let ((diagnostics (nth-value 1 (validate-evidence-record record))))
      (when (plusp (length diagnostics))
        (error 'invalid-evidence-record
               :evidence-id (identity-or-marker (evidence-record-id record))
               :diagnostics diagnostics))))
  (dolist (record records)
    (unless (eq (evidence-record-kind record) expected-kind)
      (error 'unexpected-evidence-kind
             :evidence-id (copy-seq (evidence-record-id record))
             :expected-kind expected-kind
             :actual-kind (evidence-record-kind record)))))

;;; ---------------------------------------------------------------------------
;;; `compare-observations` (Bölüm 7.6)

(defun check-observation-arguments (left right)
  "Bölüm 7.6 kapı adımları 1–6."
  (unless (typep left 'vector) (error 'invalid-record-type))
  (unless (typep right 'vector) (error 'invalid-record-type))
  (when (> (length left) +collection-limit+)
    (error 'size-limit-exceeded :collection :left))
  (when (> (length right) +collection-limit+)
    (error 'size-limit-exceeded :collection :right))
  (let ((records (concatenate 'list left right)))
    (unless (every #'evidence-record-p records)
      (error 'invalid-record-type))
    (check-unique-ids (mapcar #'evidence-record-id records))
    (check-evidence-records records :observation)))

(defun group-observations (left right)
  "Bölüm 7.6 seçim adımları 1–2: iddia kimliklerinin `string=` ile ilk
görünüş sırasıyla (claim-id sol-kayıtlar sağ-kayıtlar) listeleri. Kayıt
listeleri kendi vektörlerinin sırasındadır."
  (let ((groups (make-hash-table :test 'equal))
        (order '()))
    (flet ((visit (record side)
             (let* ((claim-id (evidence-record-claim-id record))
                    (group (gethash claim-id groups)))
               (unless group
                 (setf group (vector claim-id '() '()))
                 (setf (gethash claim-id groups) group)
                 (push group order))
               (push record (aref group side)))))
      (loop for record across left do (visit record 1))
      (loop for record across right do (visit record 2)))
    (mapcar (lambda (group)
              (list (aref group 0)
                    (reverse (aref group 1))
                    (reverse (aref group 2))))
            (reverse order))))

(defun observation-outcome (left-records right-records)
  "Bölüm 7.6 seçim adımları 3–5; (values outcome shared-verdict)."
  (let ((left-verdicts (mapcar #'evidence-record-verdict left-records))
        (right-verdicts (mapcar #'evidence-record-verdict right-records)))
    (flet ((on-either-side-p (verdict)
             (or (member verdict left-verdicts) (member verdict right-verdicts)))
           (on-both-sides-p (verdict)
             (and (member verdict left-verdicts) (member verdict right-verdicts))))
      (cond ((and (on-either-side-p :supported) (on-either-side-p :contradicted))
             (values :conflicting :not-applicable))
            ((on-both-sides-p :supported) (values :matching :supported))
            ((on-both-sides-p :contradicted) (values :matching :contradicted))
            (t (values :uncertain :not-applicable))))))

(defun fresh-evidence-ids (records)
  "RECORDS kimliklerinin taze kopyalarından taze simple-vector."
  (map 'simple-vector
       (lambda (record) (copy-seq (evidence-record-id record)))
       records))

(defun comparison-record (group)
  "Bir (claim-id sol-kayıtlar sağ-kayıtlar) grubundan Bölüm 3.7 kaydı."
  (destructuring-bind (claim-id left-records right-records) group
    (multiple-value-bind (outcome shared-verdict)
        (observation-outcome left-records right-records)
      (make-observation-comparison-record
       :claim-id (copy-seq claim-id)
       :outcome outcome
       :shared-verdict shared-verdict
       :left-evidence-ids (fresh-evidence-ids left-records)
       :right-evidence-ids (fresh-evidence-ids right-records)))))

(defun compare-observations (left right)
  "MANUAL-CORE §7.6: iki gözlem vektörünü iddia kimliği bazında karşılaştırır."
  (check-observation-arguments left right)
  (let ((groups (group-observations left right)))
    (map 'simple-vector #'comparison-record groups)))

;;; ---------------------------------------------------------------------------
;;; `summarize-test-results` (Bölüm 7.7)

(defun test-result-counter (record)
  "Bölüm 7.7 Davranış: geçerli test kaydının girdiği tek sayaç."
  (if (eq (evidence-record-execution record) :not-run)
      :not-run
      (evidence-record-verdict record)))

(defun distinct-claim-ids (records)
  "RECORDS iddia kimliklerinin `string=` ile ilk görünüş sırasıyla taze
kopyalarından taze simple-vector."
  (let ((seen (make-hash-table :test 'equal))
        (claim-ids '()))
    (dolist (record records)
      (let ((claim-id (evidence-record-claim-id record)))
        (unless (gethash claim-id seen)
          (setf (gethash claim-id seen) t)
          (push (copy-seq claim-id) claim-ids))))
    (fresh-vector (reverse claim-ids))))

(defun summarize-test-results (evidence runs)
  "MANUAL-CORE §7.7: test kanıtlarını run kapısından geçirip özetler."
  (unless (typep evidence 'vector) (error 'invalid-record-type))
  (unless (typep runs 'vector) (error 'invalid-record-type))
  (check-collection-sizes evidence runs)
  (check-element-types evidence runs)
  (check-unique-ids
   (append (map 'list #'evidence-record-id evidence)
           (map 'list #'verification-run-record-run-id runs)))
  (let ((records (concatenate 'list evidence)))
    (check-evidence-records records :test)
    (check-run-verdicts (gate-referenced-runs records runs))
    (let ((counters (mapcar #'test-result-counter records)))
      (make-test-results-summary-record
       :total-count (length records)
       :supported-count (count :supported counters)
       :contradicted-count (count :contradicted counters)
       :inconclusive-count (count :inconclusive counters)
       :not-run-count (count :not-run counters)
       :claim-ids (distinct-claim-ids records)))))
