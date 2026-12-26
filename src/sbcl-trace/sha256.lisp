(in-package "REVERSE-SBCL-TRACE")

(defun %u32 (value)
  (logand value 4294967295))

(defun %rotr32 (value count)
  (%u32 (logior (ash value (- count))
                (ash value (- 32 count)))))

(defun %sha256-round-constants ()
  (vector
    1116352408 1899447441 3049323471 3921009573 961987163 1508970993
    2453635748 2870763221 3624381080 310598401 607225278 1426881987
    1925078388 2162078206 2614888103 3248222580 3835390401 4022224774
    264347078 604807628 770255983 1249150122 1555081692 1996064986
    2554220882 2821834349 2952996808 3210313671 3336571891 3584528711
    113926993 338241895 666307205 773529912 1294757372 1396182291
    1695183700 1986661051 2177026350 2456956037 2730485921 2820302411
    3259730800 3345764771 3516065817 3600352804 4094571909 275423344
    430227734 506948616 659060556 883997877 958139571 1322822218
    1537002063 1747873779 1955562222 2024104815 2227730452 2361852424
    2428436474 2756734187 3204031479 3329325298))

(defun %sha256-word (octets start)
  (%u32 (logior (ash (aref octets start) 24)
                (ash (aref octets (+ start 1)) 16)
                (ash (aref octets (+ start 2)) 8)
                (aref octets (+ start 3)))))

(defun %sha256-hex (octets &optional (start 0) (end (length octets)))
  (let* ((length (- end start))
         ;; MUTANT-ANCHOR M08
         (bit-length (* length 8))
         (padded-length (* 64 (ceiling (+ length 9) 64)))
         (message (make-array padded-length :element-type '(unsigned-byte 8)
                              :initial-element 0))
         (round-constants (%sha256-round-constants))
         (hash (vector 1779033703 3144134277 1013904242 2773480762
                       1359893119 2600822924 528734635 1541459225)))
    (replace message octets :start2 start :end2 end)
    (setf (aref message length) 128)
    (dotimes (index 8)
      (setf (aref message (- padded-length 1 index))
            (logand (ash bit-length (* -8 index)) 255)))
    (loop for block from 0 below padded-length by 64
          do (let ((words (make-array 64 :element-type '(unsigned-byte 32))))
               (dotimes (index 16)
                 (setf (aref words index)
                       (%sha256-word message (+ block (* index 4)))))
               (loop for index from 16 below 64
                     do (let* ((x (aref words (- index 15)))
                               (y (aref words (- index 2)))
                               (s0 (logxor (%rotr32 x 7) (%rotr32 x 18)
                                           (ash x -3)))
                               (s1 (logxor (%rotr32 y 17) (%rotr32 y 19)
                                           (ash y -10))))
                          (setf (aref words index)
                                (%u32 (+ (aref words (- index 16)) s0
                                         (aref words (- index 7)) s1)))))
               (let ((a (aref hash 0)) (b (aref hash 1))
                     (c (aref hash 2)) (d (aref hash 3))
                     (e (aref hash 4)) (f (aref hash 5))
                     (g (aref hash 6)) (h (aref hash 7)))
                 (dotimes (index 64)
                   (let* ((sum1 (logxor (%rotr32 e 6) (%rotr32 e 11)
                                        (%rotr32 e 25)))
                          (choice (logxor (logand e f)
                                          (logand (lognot e) g)))
                          (temporary1 (%u32 (+ h sum1 choice
                                                 (aref round-constants index)
                                                 (aref words index))))
                          (sum0 (logxor (%rotr32 a 2) (%rotr32 a 13)
                                        (%rotr32 a 22)))
                          (majority (logxor (logand a b) (logand a c)
                                            (logand b c)))
                          (temporary2 (%u32 (+ sum0 majority))))
                     (setq h g g f f e e (%u32 (+ d temporary1))
                           d c c b b a a (%u32 (+ temporary1 temporary2)))))
                 (setf (aref hash 0) (%u32 (+ (aref hash 0) a))
                       (aref hash 1) (%u32 (+ (aref hash 1) b))
                       (aref hash 2) (%u32 (+ (aref hash 2) c))
                       (aref hash 3) (%u32 (+ (aref hash 3) d))
                       (aref hash 4) (%u32 (+ (aref hash 4) e))
                       (aref hash 5) (%u32 (+ (aref hash 5) f))
                       (aref hash 6) (%u32 (+ (aref hash 6) g))
                       (aref hash 7) (%u32 (+ (aref hash 7) h))))))
    (let ((result (make-string 64)))
      (dotimes (word 8 result)
        (dotimes (digit 8)
          (setf (char result (+ (* word 8) digit))
                (char-downcase
                 (digit-char (logand (ash (aref hash word)
                                          (* -4 (- 7 digit))) 15) 16))))))))
