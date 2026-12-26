(in-package "REVERSE-TOOL-EVIDENCE")

;;; contracts/TOOL-EVIDENCE.md sections 2.1, 2.3 and 4.2: the two public
;;; functions.  K1 is the exact required lambda list.  The order is
;;; K2 -> K3 -> K4 -> K5 -> K6 -> K7.  The K5 adapter call is not wrapped by
;;; any handler; an adapter or ANSI condition propagates unchanged.  Four
;;; values: claims, evidence, runs and the adapter's own fresh envelope.

(defun map-sbcl-trace-evidence (octets context)
  (%check-shape context :sbcl-trace)
  (%check-domain context :sbcl-trace)
  (%check-run-binding context :sbcl-trace)
  (let ((envelope
          (reverse-sbcl-trace:parse-sbcl-trace
           octets
           :run-id (%field-value context :adapter-run-id :sbcl-trace)
           ;; MUTANT-ANCHOR M13
           :profile (%field-value context :profile :sbcl-trace)
           :source-sha256 (%field-value context :source-sha256 :sbcl-trace)
           :implementation (%field-value context :implementation :sbcl-trace)
           :implementation-version
           (%field-value context :implementation-version :sbcl-trace)
           :machine (%field-value context :machine :sbcl-trace)
           :software (%field-value context :software :sbcl-trace)
           :compile-warnings-p
           (%field-value context :compile-warnings-p :sbcl-trace)
           :compile-failure-p
           (%field-value context :compile-failure-p :sbcl-trace))))
    ;; K6: K3 already fixes the trace exit/failure pair to exactly 0 and NA.
    (multiple-value-bind (claims evidence runs)
        (%trace-records context envelope)
      (values claims evidence runs envelope))))

(defun map-binutils-evidence
    (disassembly relocation-disassembly readelf-sections readelf-symbols
     nm-symbols raw-sections gcc-assembly context)
  (%check-shape context :binutils)
  (%check-domain context :binutils)
  (%check-run-binding context :binutils)
  (let ((envelope
          (reverse-binutils:analyze-binutils-bundle
           disassembly relocation-disassembly readelf-sections readelf-symbols
           nm-symbols raw-sections gcc-assembly
           :run-id (%field-value context :adapter-run-id :binutils)
           :source-id (%field-value context :source-id :binutils)
           :source-sha256 (%field-value context :source-sha256 :binutils)
           :object-name (%field-value context :object-name :binutils)
           :object-sha256 (%field-value context :object-sha256 :binutils)
           :optimization (%field-value context :optimization :binutils)
           :material-origin (%field-value context :material-origin :binutils)
           :toolchain-id (%field-value context :toolchain-id :binutils))))
    (%check-binutils-verdict context envelope)
    (multiple-value-bind (claims evidence runs)
        (%binutils-records context envelope)
      (values claims evidence runs envelope))))
