; Etiket seçiminin ACL2 modeli ve ispatları (S-0051).
;
; Model, src/classify.lisp içindeki SELECT-CLASSIFICATION-TUPLE ile
; src/labels.lisp içindeki DERIVE-DISPLAY-LABEL'in elle yazılmış karşılığıdır.
; Buradaki teoremler MODEL hakkındadır.  Modelin gerçek kodla aynı sonucu
; verdiği ispatlanmaz, sınanır: examples/acl2-karsilastir.lisp.
;
; Bir kanıt (tür yürütme hüküm) üçlüsüdür.

(in-package "ACL2")

; Sözleşme §3'ün bağlı ve geçerli kanıt için izin verdiği bütün üçlüler.
(defconst *rv-shapes*
  '((:observation :ran :supported) (:observation :ran :contradicted)
    (:observation :ran :inconclusive) (:observation :ran :unresolved)
    (:test :ran :supported) (:test :ran :contradicted) (:test :ran :inconclusive)
    (:test :not-run :unresolved) (:test :not-run :inconclusive)
    (:proof :ran :supported) (:proof :ran :contradicted) (:proof :ran :inconclusive)
    (:proof :not-run :unresolved) (:proof :not-run :inconclusive)
    (:model-assessment :ran :unresolved) (:model-assessment :ran :inconclusive)))

; ---------------------------------------------------------------------------
; Model

(defun rv-technical-p (e)
  (member-equal (car e) '(:observation :test :proof)))

(defun rv-ran-p (e)
  (equal (cadr e) :ran))

(defun rv-ran-technical (l)
  (cond ((atom l) nil)
        ((and (rv-technical-p (car l)) (rv-ran-p (car l)))
         (cons (car l) (rv-ran-technical (cdr l))))
        (t (rv-ran-technical (cdr l)))))

(defun rv-not-run-technical (l)
  (cond ((atom l) nil)
        ((and (rv-technical-p (car l)) (not (rv-ran-p (car l))))
         (cons (car l) (rv-not-run-technical (cdr l))))
        (t (rv-not-run-technical (cdr l)))))

(defun rv-with-verdict (v l)
  (cond ((atom l) nil)
        ((equal (caddr (car l)) v)
         (cons (car l) (rv-with-verdict v (cdr l))))
        (t (rv-with-verdict v (cdr l)))))

(defun rv-ran-model-p (l)
  (cond ((atom l) nil)
        ((and (equal (car (car l)) :model-assessment) (rv-ran-p (car l))) t)
        (t (rv-ran-model-p (cdr l)))))

(defun rv-kind-in-p (k l)
  (cond ((atom l) nil)
        ((equal (car (car l)) k) t)
        (t (rv-kind-in-p k (cdr l)))))

(defun rv-first-kind (l priority)
  (cond ((atom priority) nil)
        ((rv-kind-in-p (car priority) l) (car priority))
        (t (rv-first-kind l (cdr priority)))))

(defun rv-select (l)
  (let* ((ran (rv-ran-technical l))
         (contradicted (rv-with-verdict :contradicted ran))
         (supported (rv-with-verdict :supported ran))
         (not-run (rv-not-run-technical l)))
    (cond ((consp contradicted)
           (list (rv-first-kind contradicted '(:proof :test :observation))
                 :ran :contradicted))
          ((consp supported)
           (list (rv-first-kind supported '(:proof :test :observation))
                 :ran :supported))
          ((consp ran)
           (list (rv-first-kind ran '(:proof :test :observation)) :ran :inconclusive))
          ((rv-ran-model-p l) (list :model-assessment :ran :inconclusive))
          ((consp not-run)
           (list (rv-first-kind not-run '(:proof :test)) :not-run :unresolved))
          ((atom l) (list :claim-only :not-run :unresolved))
          (t (list :error :error :error)))))

; Geçersiz tuple'da gerçek kod condition sinyaller; model :INVALID döndürür.
(defun rv-label (kind execution verdict context)
  (let ((technical (member-equal kind '(:observation :test :proof)))
        (open (member-equal verdict '(:unresolved :inconclusive)))
        (decided (member-equal verdict '(:supported :contradicted))))
    (cond ((or (not (member-equal kind '(:claim-only :observation :test :proof
                                         :model-assessment)))
               (not (member-equal execution '(:not-run :ran)))
               (not (or open decided))
               (not (member-equal context '(:complete-with-assumptions
                                            :complete-not-applicable)))
               (and (equal execution :not-run) decided)
               (and (equal kind :model-assessment) decided)
               (and (equal kind :proof) (equal verdict :supported)
                    (not (equal context :complete-with-assumptions)))
               (and (equal kind :claim-only) (equal execution :ran))
               (and (equal kind :claim-only) (not (equal verdict :unresolved))))
           :invalid)
          ((equal kind :claim-only) :hypothesis)
          ((equal execution :not-run) :not-run)
          ((equal kind :model-assessment) :hypothesis)
          ((and technical (equal verdict :contradicted)) :contradicted)
          ((and technical open) :inconclusive)
          ((equal kind :observation) :observed)
          ((equal kind :test) :tested)
          (t :proved))))

(defun rv-classify (l context)
  (let ((tuple (rv-select l)))
    (rv-label (car tuple) (cadr tuple) (caddr tuple) context)))

; ---------------------------------------------------------------------------
; Girdi koşulları

(defun rv-evidence-p (l)
  (if (atom l)
      (equal l nil)
    (and (member-equal (car l) *rv-shapes*)
         (rv-evidence-p (cdr l)))))

(defun rv-context-p (context)
  (or (equal context :complete-with-assumptions)
      (equal context :complete-not-applicable)))

; Sözleşme §6 adım 10: destekleyen ispat varsa claim context'i tamdır.
(defun rv-proof-gate-p (l context)
  (or (equal context :complete-with-assumptions)
      (not (member-equal '(:proof :ran :supported) l))))

(defun rv-contradiction-p (l)
  (or (member-equal '(:observation :ran :contradicted) l)
      (member-equal '(:test :ran :contradicted) l)
      (member-equal '(:proof :ran :contradicted) l)))

(defun rv-only-models-p (l)
  (if (atom l)
      t
    (and (equal (car (car l)) :model-assessment)
         (rv-only-models-p (cdr l)))))

; ---------------------------------------------------------------------------
; Yardımcı teoremler: süzgeçler yalnız hangi üçlülerin bulunduğuna bağlıdır.

(local
 (defthm rv-kind-in-ran-verdict
   (implies (rv-evidence-p l)
            (iff (rv-kind-in-p k (rv-with-verdict v (rv-ran-technical l)))
                 (and (member-equal k '(:observation :test :proof))
                      (member-equal (list k :ran v) l))))))

(local
 (defthm rv-consp-ran-verdict
   (implies (rv-evidence-p l)
            (equal (consp (rv-with-verdict v (rv-ran-technical l)))
                   (or (consp (member-equal (list :observation :ran v) l))
                       (consp (member-equal (list :test :ran v) l))
                       (consp (member-equal (list :proof :ran v) l)))))))

(local
 (defthm rv-kind-in-ran
   (implies (rv-evidence-p l)
            (iff (rv-kind-in-p k (rv-ran-technical l))
                 (and (member-equal k '(:observation :test :proof))
                      (or (member-equal (list k :ran :supported) l)
                          (member-equal (list k :ran :contradicted) l)
                          (member-equal (list k :ran :inconclusive) l)
                          (member-equal (list k :ran :unresolved) l)))))))

(local
 (defthm rv-consp-ran
   (implies (rv-evidence-p l)
            (equal (consp (rv-ran-technical l))
                   (or (rv-kind-in-p :observation (rv-ran-technical l))
                       (rv-kind-in-p :test (rv-ran-technical l))
                       (rv-kind-in-p :proof (rv-ran-technical l)))))
   :hints (("Goal" :in-theory (disable rv-kind-in-ran)))))

(local
 (defthm rv-kind-in-not-run
   (implies (rv-evidence-p l)
            (iff (rv-kind-in-p k (rv-not-run-technical l))
                 (and (member-equal k '(:test :proof))
                      (or (member-equal (list k :not-run :unresolved) l)
                          (member-equal (list k :not-run :inconclusive) l)))))))

(local
 (defthm rv-consp-not-run
   (implies (rv-evidence-p l)
            (equal (consp (rv-not-run-technical l))
                   (or (rv-kind-in-p :test (rv-not-run-technical l))
                       (rv-kind-in-p :proof (rv-not-run-technical l)))))
   :hints (("Goal" :in-theory (disable rv-kind-in-not-run)))))

(local
 (defthm rv-ran-model-is-membership
   (implies (rv-evidence-p l)
            (iff (rv-ran-model-p l)
                 (or (member-equal '(:model-assessment :ran :unresolved) l)
                     (member-equal '(:model-assessment :ran :inconclusive) l))))))

(local
 (defthm rv-nonempty-has-some-shape
   (implies (and (rv-evidence-p l) (consp l))
            (member-equal (car l) *rv-shapes*))
   :rule-classes nil))

(local (in-theory (disable rv-ran-technical rv-not-run-technical rv-with-verdict
                           rv-ran-model-p rv-kind-in-p)))

; ---------------------------------------------------------------------------
; Teoremler.  L her uzunlukta olabilir.

; (a) Olumlu etiket ancak kendi türünden çalışmış destek varsa ve hiçbir çalışmış
; teknik kanıt çelişmiyorsa çıkar; PROVED ayrıca tam context ister.
(defthm rv-proved-is-earned
  (implies (and (rv-evidence-p l) (rv-context-p context)
                (equal (rv-classify l context) :proved))
           (and (member-equal '(:proof :ran :supported) l)
                (equal context :complete-with-assumptions)
                (not (rv-contradiction-p l))))
  :rule-classes nil)

(defthm rv-tested-is-earned
  (implies (and (rv-evidence-p l) (rv-context-p context)
                (equal (rv-classify l context) :tested))
           (and (member-equal '(:test :ran :supported) l)
                (not (rv-contradiction-p l))))
  :rule-classes nil)

(defthm rv-observed-is-earned
  (implies (and (rv-evidence-p l) (rv-context-p context)
                (equal (rv-classify l context) :observed))
           (and (member-equal '(:observation :ran :supported) l)
                (not (rv-contradiction-p l))))
  :rule-classes nil)

; (b) Çelişki hiçbir zaman örtülmez ve dayanaksız bildirilmez.
(defthm rv-contradiction-is-never-hidden
  (implies (and (rv-evidence-p l) (rv-context-p context))
           (iff (equal (rv-classify l context) :contradicted)
                (rv-contradiction-p l)))
  :rule-classes nil)

; (c) Sıra ve tekrar önemsizdir: aynı üçlüleri içeren iki liste aynı sonucu verir.
; Önce seçimin yalnız 16 üçlünün varlığına bağlı bir tablo olduğu gösterilir.
(local (defun rv-has (x l) (if (member-equal x l) t nil)))

(local
 (defun rv-table (os oc oi ou ts tc ti tnu tni ps pc prf-i pnu pni mu mi)
   (cond (pc (list :proof :ran :contradicted))
         (tc (list :test :ran :contradicted))
         (oc (list :observation :ran :contradicted))
         (ps (list :proof :ran :supported))
         (ts (list :test :ran :supported))
         (os (list :observation :ran :supported))
         (prf-i (list :proof :ran :inconclusive))
         (ti (list :test :ran :inconclusive))
         ((or oi ou) (list :observation :ran :inconclusive))
         ((or mu mi) (list :model-assessment :ran :inconclusive))
         ((or pnu pni) (list :proof :not-run :unresolved))
         ((or tnu tni) (list :test :not-run :unresolved))
         (t (list :claim-only :not-run :unresolved)))))

(local
 (defthm rv-only-shapes-are-members
   (implies (and (rv-evidence-p l) (not (member-equal x *rv-shapes*)))
            (not (member-equal x l)))))

(local
 (defthm rv-select-is-a-table
   (implies (rv-evidence-p l)
            (equal (rv-select l)
                   (rv-table
                      (rv-has '(:observation :ran :supported) l)
                      (rv-has '(:observation :ran :contradicted) l)
                      (rv-has '(:observation :ran :inconclusive) l)
                      (rv-has '(:observation :ran :unresolved) l)
                      (rv-has '(:test :ran :supported) l)
                      (rv-has '(:test :ran :contradicted) l)
                      (rv-has '(:test :ran :inconclusive) l)
                      (rv-has '(:test :not-run :unresolved) l)
                      (rv-has '(:test :not-run :inconclusive) l)
                      (rv-has '(:proof :ran :supported) l)
                      (rv-has '(:proof :ran :contradicted) l)
                      (rv-has '(:proof :ran :inconclusive) l)
                      (rv-has '(:proof :not-run :unresolved) l)
                      (rv-has '(:proof :not-run :inconclusive) l)
                      (rv-has '(:model-assessment :ran :unresolved) l)
                      (rv-has '(:model-assessment :ran :inconclusive) l))))
   :hints (("Goal" :use rv-nonempty-has-some-shape))
   :rule-classes nil))

(local
 (defthm rv-member-of-subset
   (implies (and (subsetp-equal a b) (member-equal x a))
            (member-equal x b))))

(local
 (defthm rv-same-members
   (implies (and (subsetp-equal a b) (subsetp-equal b a))
            (equal (rv-has x a) (rv-has x b)))
   :rule-classes nil))

(local
 (defthm rv-same-members-same-tuple
   (implies (and (rv-evidence-p a) (rv-evidence-p b)
                 (subsetp-equal a b) (subsetp-equal b a))
            (equal (rv-select a) (rv-select b)))
   :hints (("Goal"
            :in-theory (disable rv-select rv-table rv-has rv-member-of-subset)
            :use ((:instance rv-same-members (x '(:observation :ran :supported)))
                 (:instance rv-same-members (x '(:observation :ran :contradicted)))
                 (:instance rv-same-members (x '(:observation :ran :inconclusive)))
                 (:instance rv-same-members (x '(:observation :ran :unresolved)))
                 (:instance rv-same-members (x '(:test :ran :supported)))
                 (:instance rv-same-members (x '(:test :ran :contradicted)))
                 (:instance rv-same-members (x '(:test :ran :inconclusive)))
                 (:instance rv-same-members (x '(:test :not-run :unresolved)))
                 (:instance rv-same-members (x '(:test :not-run :inconclusive)))
                 (:instance rv-same-members (x '(:proof :ran :supported)))
                 (:instance rv-same-members (x '(:proof :ran :contradicted)))
                 (:instance rv-same-members (x '(:proof :ran :inconclusive)))
                 (:instance rv-same-members (x '(:proof :not-run :unresolved)))
                 (:instance rv-same-members (x '(:proof :not-run :inconclusive)))
                 (:instance rv-same-members (x '(:model-assessment :ran :unresolved)))
                 (:instance rv-same-members (x '(:model-assessment :ran :inconclusive)))
                  (:instance rv-select-is-a-table (l a))
                  (:instance rv-select-is-a-table (l b)))))
   :rule-classes nil))

(defthm rv-order-and-repetition-do-not-matter
  (implies (and (rv-evidence-p a) (rv-evidence-p b)
                (subsetp-equal a b) (subsetp-equal b a))
           (and (equal (rv-select a) (rv-select b))
                (equal (rv-classify a context) (rv-classify b context))))
  :hints (("Goal" :in-theory (disable rv-select rv-label rv-member-of-subset)
           :use rv-same-members-same-tuple))
  :rule-classes nil)

; (d) Yapay zekâ değerlendirmesi tek başına varsayım (HYPOTHESIS) olarak kalır ve
; çalışmış teknik kanıtın sonucunu değiştiremez.
(local
 (defthm rv-only-models-have-no-technical-evidence
   (implies (and (rv-only-models-p l) (not (equal k :model-assessment)))
            (not (member-equal (list k x v) l)))))

(local
 (defthm rv-only-models-nonempty
   (implies (and (rv-evidence-p l) (rv-only-models-p l) (consp l))
            (or (member-equal '(:model-assessment :ran :unresolved) l)
                (member-equal '(:model-assessment :ran :inconclusive) l)))
   :rule-classes nil))

(defthm rv-models-alone-stay-hypothesis
  (implies (and (rv-evidence-p l) (rv-context-p context) (rv-only-models-p l))
           (equal (rv-classify l context) :hypothesis))
  :hints (("Goal" :use rv-only-models-nonempty))
  :rule-classes nil)

(defthm rv-models-do-not-change-technical-results
  (implies (and (rv-evidence-p l)
                (consp (rv-ran-technical l))
                (member-equal model *rv-shapes*)
                (equal (car model) :model-assessment))
           (and (equal (rv-select (cons model l)) (rv-select l))
                (equal (rv-classify (cons model l) context) (rv-classify l context))))
  :rule-classes nil)

; (e) Sözleşme §6 adım 18: kapıları geçen girdi geçersiz tuple üretmez.
(defthm rv-gated-input-always-has-a-label
  (implies (and (rv-evidence-p l) (rv-context-p context) (rv-proof-gate-p l context))
           (not (equal (rv-classify l context) :invalid)))
  :hints (("Goal" :use rv-nonempty-has-some-shape))
  :rule-classes nil)
