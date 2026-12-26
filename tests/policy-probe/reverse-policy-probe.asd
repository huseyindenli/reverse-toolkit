;;;; reverse-policy-probe.asd — profil politikası sızmazlık probu.
;;;;
;;;; Bu sisteme profil uygulanmaz (`:around-compile` yoktur). Koşucu, probun
;;;; derleme anı politikasının sürecin temel politikasına eşit olduğunu
;;;; denetler (governance/DECISIONS.md S-0005-A1 F1).

(defsystem "reverse-policy-probe"
  :description "Profil politikasının proje dışına sızmadığını gösteren prob"
  :version "0.0.1"
  :components ((:file "probe")))
