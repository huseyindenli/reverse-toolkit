;;;; tests/json/helpers.lisp — reverse/json-tests ortak yardımcıları.
;;;;
;;;; Sözleşme: governance/DECISIONS.md S-0014 §3.3, S-0014-A1 §3 (scratch
;;;; kapısı), §4.1 (golden literal okuma), S-0014-A3 §2. Bu dosya oracle
;;;; package'ındaki hiçbir sembole anlam vermez; oracle'a yalnız export edilmiş
;;;; giriş işleviyle erişilir.

(in-package #:reverse/json-tests)

;;; ---------------------------------------------------------------------------
;;; Repo kökü ve süreç scratch kökü R (S-0014-A1 §3.2)

(defun repo-root ()
  "Repo kökünün truename'i; `asdf:system-source-directory \"reverse\"`."
  (truename (asdf:system-source-directory "reverse")))

(defvar *scratch-root* nil
  "Süreç scratch kökü R (truename); ilk kullanımda bir kez oluşturulur.")

(defun utc-stamp ()
  (multiple-value-bind (second minute hour day month year)
      (decode-universal-time (get-universal-time) 0)
    (format nil "~4,'0D~2,'0D~2,'0DT~2,'0D~2,'0D~2,'0DZ"
            year month day hour minute second)))

(defun scratch-root ()
  "R = `build/json-scratch/run-<utc>-<pid>/`. Dizin oluşturulmadan önce var
olmadığı assert edilir; truename namestring'i repo kökü truename'ine eklenmiş
göreli yola exact eşit olmalıdır. Önce `id -u` ≠ 0 önkoşulu. Aksi hata
(atlanmaz)."
  (or *scratch-root*
      (let* ((root (progn (require-non-root) (repo-root)))
             (relative (format nil "build/json-scratch/run-~A-~D/"
                               (utc-stamp) (sb-unix:unix-getpid)))
             (directory (uiop:subpathname root relative)))
        (when (probe-file directory)
          (error "Scratch kökü zaten var."))
        (ensure-directories-exist directory)
        (let ((truename (truename directory)))
          (unless (string= (namestring truename)
                           (concatenate 'string (namestring root) relative))
            (error "Scratch kökü beklenen fiziksel yolda değil."))
          (setf *scratch-root* truename)))))

;;; ---------------------------------------------------------------------------
;;; Kapı: scratch-path (S-0014-A1 §3.3)

(define-condition scratch-escape (error)
  ((detail :initarg :detail :reader scratch-escape-detail))
  (:report (lambda (condition stream)
             (format stream "Scratch kapısı reddetti: ~A."
                     (scratch-escape-detail condition)))))

(defun scratch-reject (detail)
  (error 'scratch-escape :detail detail))

(defun directory-from-segments (segments)
  (uiop:parse-native-namestring (format nil "/~{~A/~}" segments)))

(defun under-scratch-root-p (directory)
  "DIRECTORY'nin truename'i R altındaysa T; yoksa veya truename alınamıyorsa NIL.
İkinci değer: truename alınabildi mi."
  (let ((true (handler-case (truename directory)
                (file-error () nil))))
    (if true
        (let ((name (namestring true))
              (root (namestring (scratch-root))))
          (values (and (>= (length name) (length root))
                       (string= root name :end2 (length root)))
                  t))
        (values nil nil))))

(defun scratch-path (pathname)
  "PATHNAME'i döndürür ya da `scratch-escape` sinyaller. Kurallar sırasıyla
S-0014-A1 §3.3 madde 1–6'dır; kapı dosya açmaz, yazmaz veya silmez."
  ;; 1
  (unless (and (pathnamep pathname)
               (not (typep pathname 'logical-pathname))
               (not (wild-pathname-p pathname)))
    (scratch-reject "not-physical-pathname"))
  ;; 2
  (let ((native (uiop:native-namestring pathname)))
    (unless (and (plusp (length native)) (char= (char native 0) #\/))
      (scratch-reject "not-absolute"))
    (let* ((body (subseq native 1))
           (body (if (and (plusp (length body))
                          (char= (char body (1- (length body))) #\/))
                     (subseq body 0 (1- (length body)))
                     body))
           (segments (uiop:split-string body :separator "/")))
      (when (some (lambda (segment)
                    (or (zerop (length segment))
                        (string= segment ".")
                        (string= segment "..")))
                  segments)
        (scratch-reject "bad-segment"))
      ;; 3: son segment çözülmez; D parent dizinidir.
      (let ((parent-segments (butlast segments)))
        (multiple-value-bind (under exists)
            (under-scratch-root-p (directory-from-segments parent-segments))
          (cond
            ;; 4
            (exists
             (unless under
               (scratch-reject "parent-outside-root")))
            ;; 5
            ((null parent-segments)
             (scratch-reject "parent-missing"))
            (t
             (multiple-value-bind (grand-under grand-exists)
                 (under-scratch-root-p (directory-from-segments
                                        (butlast parent-segments)))
               (unless (and grand-exists grand-under)
                 (scratch-reject "grandparent-outside-root"))))))))
    pathname))

(defun scratch-dir (name)
  "R/NAME/ dizinini kapıdan geçirip oluşturur ve döndürür."
  (let ((directory (uiop:subpathname (scratch-root) (concatenate 'string name "/"))))
    (scratch-path directory)
    (ensure-directories-exist directory)
    directory))

(defun scratch-file (directory name)
  "DIRECTORY (scratch-dir) altında NAME dosya pathname'i; kapıdan geçer."
  (scratch-path (uiop:subpathname directory name)))

;;; ---------------------------------------------------------------------------
;;; Dış programlar: yalnız argv, shell yok (S-0014 §3.3 madde 2)

(defparameter +chmod-modes+ '("0500" "0700" "0000" "0600"))

(defun run-argv (argv)
  "ARGV'yi shell'siz koşar; exit code'u döndürür."
  (nth-value 2 (uiop:run-program argv :output nil :error-output nil
                                      :ignore-error-status t)))

(defun scratch-chmod (mode path)
  (unless (member mode +chmod-modes+ :test #'string=)
    (error "İzinsiz chmod modu."))
  (scratch-path path)
  (unless (eql 0 (run-argv (list "/usr/bin/chmod" mode (uiop:native-namestring path))))
    (error "chmod başarısız.")))

(defun scratch-symlink (target link)
  "`ln -s TARGET LINK`. TARGET kapıdan geçen mutlak scratch yolu ya da exact
\"..\" (yalnız escape-parent fixture'ı); LINK kapıdan geçer."
  (scratch-path link)
  (let ((target-string (if (equal target "..")
                           ".."
                           (uiop:native-namestring (scratch-path target)))))
    (unless (eql 0 (run-argv (list "/usr/bin/ln" "-s" target-string
                                   (uiop:native-namestring link))))
      (error "ln -s başarısız."))))

(defun require-non-root ()
  "Önkoşul `id -u` ≠ 0; değilse hata (atlanmaz)."
  (let ((output (uiop:run-program (list "/usr/bin/id" "-u") :output :string)))
    (when (string= (string-trim '(#\Newline #\Space) output) "0")
      (error "Testler root olarak koşamaz."))
    t))

(defun read-scratch-octets (path)
  "Kapıdan geçen PATH'in bütün octet'leri."
  (with-open-file (stream (scratch-path path) :direction :input
                                              :element-type '(unsigned-byte 8))
    (let ((buffer (make-array (file-length stream) :element-type '(unsigned-byte 8))))
      (read-sequence buffer stream)
      buffer)))

(defun write-scratch-octets (path octets)
  "Kapıdan geçen, önceden var olmayan PATH'e OCTETS yazar."
  (with-open-file (stream (scratch-path path) :direction :output
                                              :element-type '(unsigned-byte 8)
                                              :if-exists :error
                                              :if-does-not-exist :create)
    (write-sequence octets stream))
  path)

(defun scratch-exists-p (path)
  (and (probe-file (scratch-path path)) t))

;;; ---------------------------------------------------------------------------
;;; Golden literal okuma (contract §11.3; S-0014-A1 §4.1)

(defun contract-golden-octets (marker)
  "`sed -n '/^MARKER$/{n;n;p;}' contracts/DATA-ADAPTER.md | tr -d '\\n'`
eşdeğeri: MARKER satırından iki satır sonraki satırın octet'leri, LF hariç.
JSON ayrıştırıcısı kullanılmaz."
  (let* ((path (uiop:subpathname (repo-root) "contracts/DATA-ADAPTER.md"))
         (octets (with-open-file (stream path :direction :input
                                              :element-type '(unsigned-byte 8))
                   (let ((buffer (make-array (file-length stream)
                                             :element-type '(unsigned-byte 8))))
                     (read-sequence buffer stream)
                     buffer)))
         (marker-octets (map 'vector #'char-code marker))
         (lines '())
         (start 0))
    (dotimes (index (length octets))
      (when (= (aref octets index) 10)
        (push (subseq octets start index) lines)
        (setf start (1+ index))))
    (when (< start (length octets))
      (push (subseq octets start) lines))
    (setf lines (nreverse lines))
    (let ((position (position-if (lambda (line) (equalp line marker-octets)) lines)))
      (unless (and position (< (+ position 2) (length lines)))
        (error "Golden marker bulunamadı."))
      (coerce (nth (+ position 2) lines) '(simple-array (unsigned-byte 8) (*))))))

;;; ---------------------------------------------------------------------------
;;; Octet yardımcıları

(defun utf8 (string)
  (sb-ext:string-to-octets string :external-format :utf-8))

(defun octets (&rest items)
  "ITEMS'i birleştirir: tamsayı octet, string UTF-8, vector octet dizisi."
  (let ((buffer (make-array 0 :element-type '(unsigned-byte 8)
                              :adjustable t :fill-pointer 0)))
    (dolist (item items)
      (etypecase item
        (integer (vector-push-extend item buffer))
        (string (loop for octet across (utf8 item) do (vector-push-extend octet buffer)))
        (vector (loop for octet across item do (vector-push-extend octet buffer)))))
    (coerce buffer '(simple-array (unsigned-byte 8) (*)))))

(defun repeat-string (count character)
  (make-string count :initial-element character))

(defun octets-prefix-p (prefix whole)
  (and (<= (length prefix) (length whole))
       (every #'= prefix (subseq whole 0 (length prefix)))))

;;; ---------------------------------------------------------------------------
;;; Adapter çağrısı ve gözlem kaydı (S-0014 §3.3 madde 4)

(defvar *observations* '()
  "Kabul testlerinde sinyallenen her JSON-ADAPTER-ERROR için
(code path-kind cause-form path-list cause-list), gözlem sırasının tersi.")

(defun path-kind (path)
  (let ((length (length path)))
    (cond ((zerop length) :root)
          ((and (= length 2) (equal (aref path 0) "argument") (integerp (aref path 1)))
           :argument)
          ((and (= length 2) (equal (aref path 0) "file") (stringp (aref path 1)))
           :file)
          ((and (= length 2) (equal (aref path 0) "byte") (integerp (aref path 1)))
           :byte)
          ((and (= length 2) (equal (aref path 0) "output") (integerp (aref path 1)))
           :output)
          ((equal (aref path 0) "report-model") :report)
          (t :package))))

(defun cause-form (cause)
  (cond ((zerop (length cause)) :empty)
        ((and (= (length cause) 1) (keywordp (aref cause 0))) :one)
        ((and (= (length cause) 2)
              (eq (aref cause 0) :report-rederivation-failed)
              (keywordp (aref cause 1)))
         :rederivation)
        (t :other)))

(defun call-adapter (thunk)
  "THUNK'ı çağırır. Başarıda (:ok . değerler); JSON-ADAPTER-ERROR'da
(:error code path-list cause-list) ve gözlemi kaydeder."
  (handler-case (cons :ok (multiple-value-list (funcall thunk)))
    (reverse-json:json-adapter-error (condition)
      (let ((code (reverse-json:json-adapter-error-code condition))
            (path (reverse-json:json-adapter-error-path condition))
            (cause (reverse-json:json-adapter-error-cause condition)))
        (push (list code (path-kind path) (cause-form cause)
                    (coerce path 'list) (coerce cause 'list))
              *observations*)
        (list :error code (coerce path 'list) (coerce cause 'list))))))

(defmacro outcome (form)
  `(call-adapter (lambda () ,form)))

(defun error-outcome (outcome)
  "OUTCOME bir hata ise (code path-list cause-list), değilse :ok."
  (if (eq (first outcome) :error) (rest outcome) :ok))

;;; ---------------------------------------------------------------------------
;;; Kabul kaydı (S-0014 §3.3 madde 5)

(defvar *acceptance-log* '()
  "(id . test-adı) çiftleri; her eşlenmiş testin son formu ekler.")

(defun note-acceptance (id test)
  (push (cons id (symbol-name test)) *acceptance-log*)
  t)

;;; ---------------------------------------------------------------------------
;;; Writer fault seam'i (S-0014 §3.3 madde 7; S-0014-A1 §4.3)

(defparameter +writer-seams+
  '(reverse-json::%writer-open reverse-json::%writer-write
    reverse-json::%writer-finish reverse-json::%writer-close
    reverse-json::%writer-abort))

(defparameter *writer-seam-originals*
  (mapcar (lambda (seam) (cons seam (fdefinition seam))) +writer-seams+)
  "Yükleme anındaki beş seam fdefinition'ı.")

(defun writer-seams-original-p ()
  "Beş seam'in fdefinition'ı yükleme anındakiyle EQ ise T."
  (every (lambda (entry) (eq (fdefinition (car entry)) (cdr entry)))
         *writer-seam-originals*))

(defun call-with-writer-fault (seam make-replacement thunk)
  (unless (member seam +writer-seams+ :test #'eq)
    (error "with-writer-fault yalnız beş writer seam'ini kabul eder."))
  (let ((original (fdefinition seam)))
    (unwind-protect
         (progn
           (setf (fdefinition seam) (funcall make-replacement original))
           (funcall thunk))
      (setf (fdefinition seam) original))))

(defmacro with-writer-fault ((seam make-replacement) &body body)
  "SEAM'in fdefinition'ını (MAKE-REPLACEMENT orijinal) sonucu ile
unwind-protect içinde değiştirir; çıkışta orijinali geri koyar."
  `(call-with-writer-fault ',seam ,make-replacement (lambda () ,@body)))

(defun emit-file-outcome (scenario code target octets prefix abort-calls)
  "REV-AUX/1 json-file-outcome satırı; değerler kapalı ASCII kümelerdendir."
  (format *standard-output*
          "~&REV-AUX/1~Cjson-file-outcome~Cscenario=~A;code=~A;target=~A;octets=~A;prefix=~A;abort-calls=~D~%"
          #\Tab #\Tab scenario
          (if code (string-downcase (symbol-name code)) "none")
          (if target "present" "absent")
          (if octets octets "not-applicable")
          (case prefix ((:yes) "yes") ((:no) "no") (t "not-applicable"))
          abort-calls))

;;; ---------------------------------------------------------------------------
;;; JSON ağacı fixture'ları (oracle ağaç biçimi)

(defun golden-header-tree ()
  (list (cons "id" "RPT") (cons "source-kind" "human") (cons "source-id" "owner")
        (cons "review-mode" "manual") (cons "scope" "demo") (cons "assumptions" :null)
        (cons "title" "Demo")))

(defun golden-claim-tree ()
  (list (cons "id" "C1") (cons "source-kind" "human") (cons "source-id" "owner")
        (cons "review-mode" "manual") (cons "scope" "demo") (cons "assumptions" :null)
        (cons "statement" "Claim") (cons "evidence-ids" (vector "E1"))))

(defun golden-evidence-tree ()
  (list (cons "id" "E1") (cons "source-kind" "tool") (cons "source-id" "runner")
        (cons "review-mode" "manual") (cons "scope" "demo") (cons "assumptions" :null)
        (cons "claim-id" "C1") (cons "kind" "test") (cons "execution" "ran")
        (cons "verdict" "supported") (cons "detail" "ok") (cons "artifact-refs" (vector))
        (cons "test-id" "T1") (cons "verification-run-id" "RUN1")
        (cons "proof-model" :null) (cons "proof-check-kind" :null)
        (cons "assessment-stance" :null)))

(defun golden-run-tree ()
  (list (cons "run-id" "RUN1")
        (cons "exact-commit" "0000000000000000000000000000000000000001")
        (cons "sbcl-version" "2.6.3") (cons "platform" "x86-64-linux")
        (cons "profile" "correctness") (cons "fasl-cache-directory" "build/fasl/")
        (cons "seed" :null) (cons "input-version" "v1") (cons "configuration-id" "cfg")
        (cons "metrics" :null) (cons "exit-code" 0) (cons "failure-code" :null)))

(defun golden-review-tree ()
  (list (cons "format" "reverse-review-package/1")
        (cons "header" (golden-header-tree))
        (cons "claims" (vector (golden-claim-tree)))
        (cons "evidence" (vector (golden-evidence-tree)))
        (cons "runs" (vector (golden-run-tree)))))

(defun golden-classification-tree ()
  (list (cons "claim-id" "C1") (cons "kind-state" "test") (cons "execution-state" "ran")
        (cons "verdict-state" "supported") (cons "context-state" "complete-not-applicable")
        (cons "display-label" "tested") (cons "used-evidence-ids" (vector "E1"))
        (cons "diagnostics" (vector))))

(defun golden-report-tree ()
  (list (cons "format" "reverse-report-model/1")
        (cons "report-model"
              (append (golden-header-tree)
                      (list (cons "claims" (vector (golden-claim-tree)))
                            (cons "classifications" (vector (golden-classification-tree)))
                            (cons "evidence-closure" (vector (golden-evidence-tree)))
                            (cons "run-closure" (vector (golden-run-tree))))))))

(defun tree-get (tree path)
  (if (null path)
      tree
      (let ((step (first path)))
        (etypecase step
          (string (let ((entry (assoc step tree :test #'equal)))
                    (unless entry (error "Ağaçta key yok: ~A" step))
                    (tree-get (cdr entry) (rest path))))
          (integer (tree-get (aref tree step) (rest path)))))))

(defun tree-with (tree path value)
  "TREE'nin PATH'teki değeri VALUE olan fresh kopyası; key var olmalıdır."
  (if (null path)
      value
      (let ((step (first path)))
        (etypecase step
          (string
           (unless (assoc step tree :test #'equal)
             (error "Ağaçta key yok: ~A" step))
           (mapcar (lambda (entry)
                     (if (equal (car entry) step)
                         (cons (car entry) (tree-with (cdr entry) (rest path) value))
                         entry))
                   tree))
          (integer
           (let ((copy (copy-seq tree)))
             (setf (aref copy step) (tree-with (aref tree step) (rest path) value))
             copy))))))

(defun tree-without (tree path)
  "PATH'in son key'i object'ten çıkarılmış fresh kopya."
  (let ((parent (butlast path))
        (key (car (last path))))
    (tree-with tree parent
               (remove key (tree-get tree parent) :key #'car :test #'equal))))

(defun tree-plus (tree path key value)
  "PATH'teki object'in sonuna (KEY . VALUE) eklenmiş fresh kopya."
  (tree-with tree path (append (tree-get tree path) (list (cons key value)))))

(defun tree-octets (tree)
  (reverse/json-tests/oracle:canonical-octets tree))

;;; ---------------------------------------------------------------------------
;;; Core kayıt fixture'ları (golden değerleri; OVERRIDES önce gelir)

(defun header-record (&rest overrides)
  (apply #'reverse::make-report-header
         (append overrides
                 (list :id "RPT" :source-kind :human :source-id "owner"
                       :review-mode :manual :scope "demo" :assumptions :not-applicable
                       :title "Demo"))))

(defun claim-record (&rest overrides)
  (apply #'reverse::make-claim-record
         (append overrides
                 (list :id "C1" :source-kind :human :source-id "owner"
                       :review-mode :manual :scope "demo" :assumptions :not-applicable
                       :statement "Claim" :evidence-ids (vector "E1")))))

(defun evidence-record (&rest overrides)
  (apply #'reverse::make-evidence-record
         (append overrides
                 (list :id "E1" :source-kind :tool :source-id "runner"
                       :review-mode :manual :scope "demo" :assumptions :not-applicable
                       :claim-id "C1" :kind :test :execution :ran :verdict :supported
                       :detail "ok" :artifact-refs (vector) :test-id "T1"
                       :verification-run-id "RUN1" :proof-model :not-applicable
                       :proof-check-kind :not-applicable
                       :assessment-stance :not-applicable))))

(defun run-record (&rest overrides)
  (apply #'reverse::make-verification-run-record
         (append overrides
                 (list :run-id "RUN1"
                       :exact-commit "0000000000000000000000000000000000000001"
                       :sbcl-version "2.6.3" :platform "x86-64-linux"
                       :profile :correctness :fasl-cache-directory "build/fasl/"
                       :seed :not-applicable :input-version "v1"
                       :configuration-id "cfg" :metrics :not-applicable
                       :exit-code 0 :failure-code :not-applicable))))

(defun golden-package ()
  "Golden review package'ın core kayıtları: (header claims evidence runs)."
  (list (header-record) (vector (claim-record)) (vector (evidence-record))
        (vector (run-record))))

(defun golden-model ()
  (apply #'reverse:build-report-model (golden-package)))

(defun model-with (model &rest overrides)
  "MODEL'in slotlarını OVERRIDES ile değiştirilmiş yeni report-model."
  (apply #'reverse::make-report-model
         (append overrides
                 (list :id (reverse::report-model-id model)
                       :source-kind (reverse::report-model-source-kind model)
                       :source-id (reverse::report-model-source-id model)
                       :review-mode (reverse::report-model-review-mode model)
                       :scope (reverse::report-model-scope model)
                       :assumptions (reverse::report-model-assumptions model)
                       :title (reverse::report-model-title model)
                       :claims (reverse::report-model-claims model)
                       :classifications (reverse::report-model-classifications model)
                       :evidence-closure (reverse::report-model-evidence-closure model)
                       :run-closure (reverse::report-model-run-closure model)))))

(defun classification-with (record &rest overrides)
  (apply #'reverse::make-classification-record
         (append overrides
                 (list :claim-id (reverse::classification-record-claim-id record)
                       :kind-state (reverse::classification-record-kind-state record)
                       :execution-state
                       (reverse::classification-record-execution-state record)
                       :verdict-state (reverse::classification-record-verdict-state record)
                       :context-state (reverse::classification-record-context-state record)
                       :display-label (reverse::classification-record-display-label record)
                       :used-evidence-ids
                       (reverse::classification-record-used-evidence-ids record)
                       :diagnostics (reverse::classification-record-diagnostics record)))))

(defun golden-model-with-classification (&rest overrides)
  (let ((model (golden-model)))
    (model-with model
                :classifications
                (vector (apply #'classification-with
                               (aref (reverse::report-model-classifications model) 0)
                               overrides)))))
