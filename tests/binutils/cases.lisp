;;;; tests/binutils/cases.lisp - S-0034 7.4-7.6 owner cases (O, L, G).
;;;; Owner-derived literal data in the closed S-0034 section 7 recipe
;;;; grammar; not converter output.  Inputs replace only the written
;;;; arguments of B (the all-pass check-vector input).
(defpackage #:reverse/binutils-tests/cases
  (:use #:cl)
  (:export #:owner-cases))

(in-package #:reverse/binutils-tests/cases)

(defun owner-cases ()
  '(
  (:id "O01"
   :changes
   ((:gcc-assembly (:octets (:ascii "f:" :lf "0:" :lf :ht "ret" :lf))))
   :expected (:envelope "all-pass" ()))
  (:id "O02"
   :changes
   ((:disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "0000000000000001 <f>:"
       :lf "   1:" :ht "c3 " :ht " ret" :lf)))
    (:relocation-disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "0000000000000001 <f>:"
       :lf "   1:" :ht "c3 " :ht " ret" :lf))))
   :expected (:envelope "c07-fail" ()))
  (:id "O03"
   :changes
   ((:disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "   1:" :ht "c3 " :ht
       " ret" :lf "   2:" :ht "90 " :ht " nop" :lf)))
    (:relocation-disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "   1:" :ht "c3 " :ht
       " ret" :lf "   2:" :ht "90 " :ht " nop" :lf)))
    (:readelf-sections (:octets (:ascii "There are 2 section headers, starting at offset 0x0:" :lf :lf
       "Section Headers:" :lf
       "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al"
       :lf
       "  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0"
       :lf
       "  [ 1] .text             PROGBITS        0000000000000000 000000 000003 00  AX  0   0  1"
       :lf "Key to Flags:" :lf
       "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),"
       :lf
       "  L (link order), O (extra OS processing required), G (group), T (TLS),"
       :lf
       "  C (compressed), x (unknown), o (OS specific), E (exclude),"
       :lf "  D (mbind), l (large), p (processor specific)" :lf)))
    (:readelf-symbols (:octets (:ascii :lf "Symbol table '.symtab' contains 2 entries:" :lf
       "   Num:    Value          Size Type    Bind   Vis      Ndx Name"
       :lf "     0: 0000000000000000     0 NOTYPE  LOCAL  DEFAULT  UND "
       :lf
       "     1: 0000000000000001     2 FUNC    GLOBAL DEFAULT    1 f"
       :lf)))
    (:nm-symbols (:octets (:ascii "0000000000000001 0000000000000002 T f" :lf)))
    (:raw-sections (:raw (".text" (:octets (:hex "90c390"))))))
   :expected (:envelope "all-pass"
    (((:sections 0 :section-octets) 3)
     ((:sections 0 :instructions)
      (:vector
       (:address 0 :bytes (:octets (:hex "90")) :text " nop" :mnemonic "nop" :operands "" :function :padding)
       (:address 1 :bytes (:octets (:hex "c3")) :text " ret" :mnemonic "ret" :operands "" :function "f")
       (:address 2 :bytes (:octets (:hex "90")) :text " nop" :mnemonic "nop" :operands "" :function "f")))
     ((:functions 0 :size) 2)
     ((:functions 0 :gcc-s-exact-p) nil)
     ((:checks 11 :status) :fail)
     ((:checks 11 :matched) 0))))
  (:id "O04"
   :changes
   ((:relocation-disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " xchg %ax,%ax" :lf "0000000000000001 <f>:" :lf "   1:" :ht "c3 "
       :ht " ret" :ht "2: R_X86_64_PLT32" :ht "f-0x4" :lf))))
   :expected (:envelope "c02-fail"
    (((:relocations)
      (:vector
       (:section ".text" :instruction-address 1 :offset 2 :type "R_X86_64_PLT32" :target "f-0x4"))))))
  (:id "O05"
   :changes
   ((:disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "   1:" :ht "f3 c3 " :ht
       " repz ret" :lf)))
    (:relocation-disassembly (:octets (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf "   0:" :ht "90 " :ht
       " nop" :lf "0000000000000001 <f>:" :lf "   1:" :ht "f3 c3 " :ht
       " repz ret" :lf)))
    (:readelf-sections (:octets (:ascii "There are 2 section headers, starting at offset 0x0:" :lf :lf
       "Section Headers:" :lf
       "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al"
       :lf
       "  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0"
       :lf
       "  [ 1] .text             PROGBITS        0000000000000000 000000 000003 00  AX  0   0  1"
       :lf "Key to Flags:" :lf
       "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),"
       :lf
       "  L (link order), O (extra OS processing required), G (group), T (TLS),"
       :lf
       "  C (compressed), x (unknown), o (OS specific), E (exclude),"
       :lf "  D (mbind), l (large), p (processor specific)" :lf)))
    (:readelf-symbols (:octets (:ascii :lf "Symbol table '.symtab' contains 2 entries:" :lf
       "   Num:    Value          Size Type    Bind   Vis      Ndx Name"
       :lf "     0: 0000000000000000     0 NOTYPE  LOCAL  DEFAULT  UND "
       :lf
       "     1: 0000000000000001     2 FUNC    GLOBAL DEFAULT    1 f"
       :lf)))
    (:nm-symbols (:octets (:ascii "0000000000000001 0000000000000002 T f" :lf)))
    (:raw-sections (:raw (".text" (:octets (:hex "90f3c3")))))
    (:gcc-assembly (:octets (:ascii "f:" :lf :ht "rep ret" :lf))))
   :expected (:envelope "all-pass"
    (((:status) :inconsistent)
     ((:sections 0 :section-octets) 3)
     ((:sections 0 :instructions 1)
      (:address 1 :bytes (:octets (:hex "f3c3")) :text " repz ret" :mnemonic "repz ret" :operands "" :function "f"))
     ((:functions 0 :size) 2)
     ((:functions 0 :gcc-s-exact-p) nil)
     ((:functions 0 :gcc-s-n1-p) nil)
     ((:checks 10 :status) :fail)
     ((:checks 10 :matched) 0)
     ((:checks 11 :status) :fail)
     ((:checks 11 :matched) 0)
     ((:findings)
      (:vector
       (:check :gcc-s-n1 :subject-kind :function :section ".text" :name "f" :index 1))))))
  (:id "L01"
   :changes
   ((:disassembly (:octets (:concat (:repeat 97 1048575) (:hex "0a")))))
   :expected (:condition :malformed-input :disassembly 0 0))
  (:id "L02"
   :changes
   ((:disassembly (:octets (:concat (:repeat 97 1048576) (:hex "0a")))))
   :expected (:condition :input-size :disassembly nil nil))
  (:id "L03a"
   :changes
   ((:disassembly (:octets (:repeat 97 1048576)))
    (:relocation-disassembly (:octets (:repeat 97 1048576)))
    (:readelf-sections (:octets (:repeat 97 1048576)))
    (:readelf-symbols (:octets (:repeat 97 1048574)))
    (:nm-symbols (:octets (:repeat 97 1)))
    (:gcc-assembly (:octets (:repeat 97 1))))
   :expected (:condition :text-not-lf-terminated :disassembly nil 1048576))
  (:id "L03b"
   :changes
   ((:disassembly (:octets (:repeat 97 1048576)))
    (:relocation-disassembly (:octets (:repeat 97 1048576)))
    (:readelf-sections (:octets (:repeat 97 1048576)))
    (:readelf-symbols (:octets (:repeat 97 1048575)))
    (:nm-symbols (:octets (:repeat 97 1)))
    (:gcc-assembly (:octets (:repeat 97 1))))
   :expected (:condition :input-size :gcc-assembly nil nil))
  (:id "L04a"
   :changes
   ((:disassembly (:octets (:hex "7a7a0a")))
    (:raw-sections (:raw (".text" (:octets (:hex "90c3")))
     (".x001" (:octets (:hex ""))) (".x002" (:octets (:hex ""))) (".x003" (:octets (:hex ""))) (".x004" (:octets (:hex ""))) (".x005" (:octets (:hex ""))) (".x006" (:octets (:hex ""))) (".x007" (:octets (:hex ""))) (".x008" (:octets (:hex ""))) (".x009" (:octets (:hex ""))) (".x010" (:octets (:hex ""))) (".x011" (:octets (:hex ""))) (".x012" (:octets (:hex ""))) (".x013" (:octets (:hex ""))) (".x014" (:octets (:hex ""))) (".x015" (:octets (:hex ""))) (".x016" (:octets (:hex ""))) (".x017" (:octets (:hex ""))) (".x018" (:octets (:hex ""))) (".x019" (:octets (:hex ""))) (".x020" (:octets (:hex ""))) (".x021" (:octets (:hex ""))) (".x022" (:octets (:hex ""))) (".x023" (:octets (:hex ""))) (".x024" (:octets (:hex ""))) (".x025" (:octets (:hex ""))) (".x026" (:octets (:hex ""))) (".x027" (:octets (:hex ""))) (".x028" (:octets (:hex ""))) (".x029" (:octets (:hex ""))) (".x030" (:octets (:hex ""))) (".x031" (:octets (:hex ""))) (".x032" (:octets (:hex ""))) (".x033" (:octets (:hex ""))) (".x034" (:octets (:hex ""))) (".x035" (:octets (:hex ""))) (".x036" (:octets (:hex ""))) (".x037" (:octets (:hex ""))) (".x038" (:octets (:hex ""))) (".x039" (:octets (:hex ""))) (".x040" (:octets (:hex ""))) (".x041" (:octets (:hex ""))) (".x042" (:octets (:hex ""))) (".x043" (:octets (:hex ""))) (".x044" (:octets (:hex ""))) (".x045" (:octets (:hex ""))) (".x046" (:octets (:hex ""))) (".x047" (:octets (:hex ""))) (".x048" (:octets (:hex ""))) (".x049" (:octets (:hex ""))) (".x050" (:octets (:hex ""))) (".x051" (:octets (:hex ""))) (".x052" (:octets (:hex ""))) (".x053" (:octets (:hex ""))) (".x054" (:octets (:hex ""))) (".x055" (:octets (:hex ""))) (".x056" (:octets (:hex ""))) (".x057" (:octets (:hex ""))) (".x058" (:octets (:hex ""))) (".x059" (:octets (:hex ""))) (".x060" (:octets (:hex ""))) (".x061" (:octets (:hex ""))) (".x062" (:octets (:hex ""))) (".x063" (:octets (:hex ""))) (".x064" (:octets (:hex ""))) (".x065" (:octets (:hex ""))) (".x066" (:octets (:hex ""))) (".x067" (:octets (:hex ""))) (".x068" (:octets (:hex ""))) (".x069" (:octets (:hex ""))) (".x070" (:octets (:hex ""))) (".x071" (:octets (:hex ""))) (".x072" (:octets (:hex ""))) (".x073" (:octets (:hex ""))) (".x074" (:octets (:hex ""))) (".x075" (:octets (:hex ""))) (".x076" (:octets (:hex ""))) (".x077" (:octets (:hex ""))) (".x078" (:octets (:hex ""))) (".x079" (:octets (:hex ""))) (".x080" (:octets (:hex ""))) (".x081" (:octets (:hex ""))) (".x082" (:octets (:hex ""))) (".x083" (:octets (:hex ""))) (".x084" (:octets (:hex ""))) (".x085" (:octets (:hex ""))) (".x086" (:octets (:hex ""))) (".x087" (:octets (:hex ""))) (".x088" (:octets (:hex ""))) (".x089" (:octets (:hex ""))) (".x090" (:octets (:hex ""))) (".x091" (:octets (:hex ""))) (".x092" (:octets (:hex ""))) (".x093" (:octets (:hex ""))) (".x094" (:octets (:hex ""))) (".x095" (:octets (:hex ""))) (".x096" (:octets (:hex ""))) (".x097" (:octets (:hex ""))) (".x098" (:octets (:hex ""))) (".x099" (:octets (:hex ""))) (".x100" (:octets (:hex ""))) (".x101" (:octets (:hex ""))) (".x102" (:octets (:hex ""))) (".x103" (:octets (:hex ""))) (".x104" (:octets (:hex ""))) (".x105" (:octets (:hex ""))) (".x106" (:octets (:hex ""))) (".x107" (:octets (:hex ""))) (".x108" (:octets (:hex ""))) (".x109" (:octets (:hex ""))) (".x110" (:octets (:hex ""))) (".x111" (:octets (:hex ""))) (".x112" (:octets (:hex ""))) (".x113" (:octets (:hex ""))) (".x114" (:octets (:hex ""))) (".x115" (:octets (:hex ""))) (".x116" (:octets (:hex ""))) (".x117" (:octets (:hex ""))) (".x118" (:octets (:hex ""))) (".x119" (:octets (:hex ""))) (".x120" (:octets (:hex ""))) (".x121" (:octets (:hex ""))) (".x122" (:octets (:hex ""))) (".x123" (:octets (:hex ""))) (".x124" (:octets (:hex ""))) (".x125" (:octets (:hex ""))) (".x126" (:octets (:hex ""))) (".x127" (:octets (:hex ""))) (".x128" (:octets (:hex ""))) (".x129" (:octets (:hex ""))) (".x130" (:octets (:hex ""))) (".x131" (:octets (:hex ""))) (".x132" (:octets (:hex ""))) (".x133" (:octets (:hex ""))) (".x134" (:octets (:hex ""))) (".x135" (:octets (:hex ""))) (".x136" (:octets (:hex ""))) (".x137" (:octets (:hex ""))) (".x138" (:octets (:hex ""))) (".x139" (:octets (:hex ""))) (".x140" (:octets (:hex ""))) (".x141" (:octets (:hex ""))) (".x142" (:octets (:hex ""))) (".x143" (:octets (:hex ""))) (".x144" (:octets (:hex ""))) (".x145" (:octets (:hex ""))) (".x146" (:octets (:hex ""))) (".x147" (:octets (:hex ""))) (".x148" (:octets (:hex ""))) (".x149" (:octets (:hex ""))) (".x150" (:octets (:hex ""))) (".x151" (:octets (:hex ""))) (".x152" (:octets (:hex ""))) (".x153" (:octets (:hex ""))) (".x154" (:octets (:hex ""))) (".x155" (:octets (:hex ""))) (".x156" (:octets (:hex ""))) (".x157" (:octets (:hex ""))) (".x158" (:octets (:hex ""))) (".x159" (:octets (:hex ""))) (".x160" (:octets (:hex ""))) (".x161" (:octets (:hex ""))) (".x162" (:octets (:hex ""))) (".x163" (:octets (:hex ""))) (".x164" (:octets (:hex ""))) (".x165" (:octets (:hex ""))) (".x166" (:octets (:hex ""))) (".x167" (:octets (:hex ""))) (".x168" (:octets (:hex ""))) (".x169" (:octets (:hex ""))) (".x170" (:octets (:hex ""))) (".x171" (:octets (:hex ""))) (".x172" (:octets (:hex ""))) (".x173" (:octets (:hex ""))) (".x174" (:octets (:hex ""))) (".x175" (:octets (:hex ""))) (".x176" (:octets (:hex ""))) (".x177" (:octets (:hex ""))) (".x178" (:octets (:hex ""))) (".x179" (:octets (:hex ""))) (".x180" (:octets (:hex ""))) (".x181" (:octets (:hex ""))) (".x182" (:octets (:hex ""))) (".x183" (:octets (:hex ""))) (".x184" (:octets (:hex ""))) (".x185" (:octets (:hex ""))) (".x186" (:octets (:hex ""))) (".x187" (:octets (:hex ""))) (".x188" (:octets (:hex ""))) (".x189" (:octets (:hex ""))) (".x190" (:octets (:hex ""))) (".x191" (:octets (:hex ""))) (".x192" (:octets (:hex ""))) (".x193" (:octets (:hex ""))) (".x194" (:octets (:hex ""))) (".x195" (:octets (:hex ""))) (".x196" (:octets (:hex ""))) (".x197" (:octets (:hex ""))) (".x198" (:octets (:hex ""))) (".x199" (:octets (:hex ""))) (".x200" (:octets (:hex ""))) (".x201" (:octets (:hex ""))) (".x202" (:octets (:hex ""))) (".x203" (:octets (:hex ""))) (".x204" (:octets (:hex ""))) (".x205" (:octets (:hex ""))) (".x206" (:octets (:hex ""))) (".x207" (:octets (:hex ""))) (".x208" (:octets (:hex ""))) (".x209" (:octets (:hex ""))) (".x210" (:octets (:hex ""))) (".x211" (:octets (:hex ""))) (".x212" (:octets (:hex ""))) (".x213" (:octets (:hex ""))) (".x214" (:octets (:hex ""))) (".x215" (:octets (:hex ""))) (".x216" (:octets (:hex ""))) (".x217" (:octets (:hex ""))) (".x218" (:octets (:hex ""))) (".x219" (:octets (:hex ""))) (".x220" (:octets (:hex ""))) (".x221" (:octets (:hex ""))) (".x222" (:octets (:hex ""))) (".x223" (:octets (:hex ""))) (".x224" (:octets (:hex ""))) (".x225" (:octets (:hex ""))) (".x226" (:octets (:hex ""))) (".x227" (:octets (:hex ""))) (".x228" (:octets (:hex ""))) (".x229" (:octets (:hex ""))) (".x230" (:octets (:hex ""))) (".x231" (:octets (:hex ""))) (".x232" (:octets (:hex ""))) (".x233" (:octets (:hex ""))) (".x234" (:octets (:hex ""))) (".x235" (:octets (:hex ""))) (".x236" (:octets (:hex ""))) (".x237" (:octets (:hex ""))) (".x238" (:octets (:hex ""))) (".x239" (:octets (:hex ""))) (".x240" (:octets (:hex ""))) (".x241" (:octets (:hex ""))) (".x242" (:octets (:hex ""))) (".x243" (:octets (:hex ""))) (".x244" (:octets (:hex ""))) (".x245" (:octets (:hex ""))) (".x246" (:octets (:hex ""))) (".x247" (:octets (:hex ""))) (".x248" (:octets (:hex ""))) (".x249" (:octets (:hex ""))) (".x250" (:octets (:hex ""))) (".x251" (:octets (:hex ""))) (".x252" (:octets (:hex ""))) (".x253" (:octets (:hex ""))) (".x254" (:octets (:hex ""))) (".x255" (:octets (:hex ""))))))
   :expected (:condition :malformed-input :disassembly 0 0))
  (:id "L04b"
   :changes
   ((:disassembly (:octets (:hex "7a7a0a")))
    (:raw-sections (:raw (".text" (:octets (:hex "90c3")))
     (".x001" (:octets (:hex ""))) (".x002" (:octets (:hex ""))) (".x003" (:octets (:hex ""))) (".x004" (:octets (:hex ""))) (".x005" (:octets (:hex ""))) (".x006" (:octets (:hex ""))) (".x007" (:octets (:hex ""))) (".x008" (:octets (:hex ""))) (".x009" (:octets (:hex ""))) (".x010" (:octets (:hex ""))) (".x011" (:octets (:hex ""))) (".x012" (:octets (:hex ""))) (".x013" (:octets (:hex ""))) (".x014" (:octets (:hex ""))) (".x015" (:octets (:hex ""))) (".x016" (:octets (:hex ""))) (".x017" (:octets (:hex ""))) (".x018" (:octets (:hex ""))) (".x019" (:octets (:hex ""))) (".x020" (:octets (:hex ""))) (".x021" (:octets (:hex ""))) (".x022" (:octets (:hex ""))) (".x023" (:octets (:hex ""))) (".x024" (:octets (:hex ""))) (".x025" (:octets (:hex ""))) (".x026" (:octets (:hex ""))) (".x027" (:octets (:hex ""))) (".x028" (:octets (:hex ""))) (".x029" (:octets (:hex ""))) (".x030" (:octets (:hex ""))) (".x031" (:octets (:hex ""))) (".x032" (:octets (:hex ""))) (".x033" (:octets (:hex ""))) (".x034" (:octets (:hex ""))) (".x035" (:octets (:hex ""))) (".x036" (:octets (:hex ""))) (".x037" (:octets (:hex ""))) (".x038" (:octets (:hex ""))) (".x039" (:octets (:hex ""))) (".x040" (:octets (:hex ""))) (".x041" (:octets (:hex ""))) (".x042" (:octets (:hex ""))) (".x043" (:octets (:hex ""))) (".x044" (:octets (:hex ""))) (".x045" (:octets (:hex ""))) (".x046" (:octets (:hex ""))) (".x047" (:octets (:hex ""))) (".x048" (:octets (:hex ""))) (".x049" (:octets (:hex ""))) (".x050" (:octets (:hex ""))) (".x051" (:octets (:hex ""))) (".x052" (:octets (:hex ""))) (".x053" (:octets (:hex ""))) (".x054" (:octets (:hex ""))) (".x055" (:octets (:hex ""))) (".x056" (:octets (:hex ""))) (".x057" (:octets (:hex ""))) (".x058" (:octets (:hex ""))) (".x059" (:octets (:hex ""))) (".x060" (:octets (:hex ""))) (".x061" (:octets (:hex ""))) (".x062" (:octets (:hex ""))) (".x063" (:octets (:hex ""))) (".x064" (:octets (:hex ""))) (".x065" (:octets (:hex ""))) (".x066" (:octets (:hex ""))) (".x067" (:octets (:hex ""))) (".x068" (:octets (:hex ""))) (".x069" (:octets (:hex ""))) (".x070" (:octets (:hex ""))) (".x071" (:octets (:hex ""))) (".x072" (:octets (:hex ""))) (".x073" (:octets (:hex ""))) (".x074" (:octets (:hex ""))) (".x075" (:octets (:hex ""))) (".x076" (:octets (:hex ""))) (".x077" (:octets (:hex ""))) (".x078" (:octets (:hex ""))) (".x079" (:octets (:hex ""))) (".x080" (:octets (:hex ""))) (".x081" (:octets (:hex ""))) (".x082" (:octets (:hex ""))) (".x083" (:octets (:hex ""))) (".x084" (:octets (:hex ""))) (".x085" (:octets (:hex ""))) (".x086" (:octets (:hex ""))) (".x087" (:octets (:hex ""))) (".x088" (:octets (:hex ""))) (".x089" (:octets (:hex ""))) (".x090" (:octets (:hex ""))) (".x091" (:octets (:hex ""))) (".x092" (:octets (:hex ""))) (".x093" (:octets (:hex ""))) (".x094" (:octets (:hex ""))) (".x095" (:octets (:hex ""))) (".x096" (:octets (:hex ""))) (".x097" (:octets (:hex ""))) (".x098" (:octets (:hex ""))) (".x099" (:octets (:hex ""))) (".x100" (:octets (:hex ""))) (".x101" (:octets (:hex ""))) (".x102" (:octets (:hex ""))) (".x103" (:octets (:hex ""))) (".x104" (:octets (:hex ""))) (".x105" (:octets (:hex ""))) (".x106" (:octets (:hex ""))) (".x107" (:octets (:hex ""))) (".x108" (:octets (:hex ""))) (".x109" (:octets (:hex ""))) (".x110" (:octets (:hex ""))) (".x111" (:octets (:hex ""))) (".x112" (:octets (:hex ""))) (".x113" (:octets (:hex ""))) (".x114" (:octets (:hex ""))) (".x115" (:octets (:hex ""))) (".x116" (:octets (:hex ""))) (".x117" (:octets (:hex ""))) (".x118" (:octets (:hex ""))) (".x119" (:octets (:hex ""))) (".x120" (:octets (:hex ""))) (".x121" (:octets (:hex ""))) (".x122" (:octets (:hex ""))) (".x123" (:octets (:hex ""))) (".x124" (:octets (:hex ""))) (".x125" (:octets (:hex ""))) (".x126" (:octets (:hex ""))) (".x127" (:octets (:hex ""))) (".x128" (:octets (:hex ""))) (".x129" (:octets (:hex ""))) (".x130" (:octets (:hex ""))) (".x131" (:octets (:hex ""))) (".x132" (:octets (:hex ""))) (".x133" (:octets (:hex ""))) (".x134" (:octets (:hex ""))) (".x135" (:octets (:hex ""))) (".x136" (:octets (:hex ""))) (".x137" (:octets (:hex ""))) (".x138" (:octets (:hex ""))) (".x139" (:octets (:hex ""))) (".x140" (:octets (:hex ""))) (".x141" (:octets (:hex ""))) (".x142" (:octets (:hex ""))) (".x143" (:octets (:hex ""))) (".x144" (:octets (:hex ""))) (".x145" (:octets (:hex ""))) (".x146" (:octets (:hex ""))) (".x147" (:octets (:hex ""))) (".x148" (:octets (:hex ""))) (".x149" (:octets (:hex ""))) (".x150" (:octets (:hex ""))) (".x151" (:octets (:hex ""))) (".x152" (:octets (:hex ""))) (".x153" (:octets (:hex ""))) (".x154" (:octets (:hex ""))) (".x155" (:octets (:hex ""))) (".x156" (:octets (:hex ""))) (".x157" (:octets (:hex ""))) (".x158" (:octets (:hex ""))) (".x159" (:octets (:hex ""))) (".x160" (:octets (:hex ""))) (".x161" (:octets (:hex ""))) (".x162" (:octets (:hex ""))) (".x163" (:octets (:hex ""))) (".x164" (:octets (:hex ""))) (".x165" (:octets (:hex ""))) (".x166" (:octets (:hex ""))) (".x167" (:octets (:hex ""))) (".x168" (:octets (:hex ""))) (".x169" (:octets (:hex ""))) (".x170" (:octets (:hex ""))) (".x171" (:octets (:hex ""))) (".x172" (:octets (:hex ""))) (".x173" (:octets (:hex ""))) (".x174" (:octets (:hex ""))) (".x175" (:octets (:hex ""))) (".x176" (:octets (:hex ""))) (".x177" (:octets (:hex ""))) (".x178" (:octets (:hex ""))) (".x179" (:octets (:hex ""))) (".x180" (:octets (:hex ""))) (".x181" (:octets (:hex ""))) (".x182" (:octets (:hex ""))) (".x183" (:octets (:hex ""))) (".x184" (:octets (:hex ""))) (".x185" (:octets (:hex ""))) (".x186" (:octets (:hex ""))) (".x187" (:octets (:hex ""))) (".x188" (:octets (:hex ""))) (".x189" (:octets (:hex ""))) (".x190" (:octets (:hex ""))) (".x191" (:octets (:hex ""))) (".x192" (:octets (:hex ""))) (".x193" (:octets (:hex ""))) (".x194" (:octets (:hex ""))) (".x195" (:octets (:hex ""))) (".x196" (:octets (:hex ""))) (".x197" (:octets (:hex ""))) (".x198" (:octets (:hex ""))) (".x199" (:octets (:hex ""))) (".x200" (:octets (:hex ""))) (".x201" (:octets (:hex ""))) (".x202" (:octets (:hex ""))) (".x203" (:octets (:hex ""))) (".x204" (:octets (:hex ""))) (".x205" (:octets (:hex ""))) (".x206" (:octets (:hex ""))) (".x207" (:octets (:hex ""))) (".x208" (:octets (:hex ""))) (".x209" (:octets (:hex ""))) (".x210" (:octets (:hex ""))) (".x211" (:octets (:hex ""))) (".x212" (:octets (:hex ""))) (".x213" (:octets (:hex ""))) (".x214" (:octets (:hex ""))) (".x215" (:octets (:hex ""))) (".x216" (:octets (:hex ""))) (".x217" (:octets (:hex ""))) (".x218" (:octets (:hex ""))) (".x219" (:octets (:hex ""))) (".x220" (:octets (:hex ""))) (".x221" (:octets (:hex ""))) (".x222" (:octets (:hex ""))) (".x223" (:octets (:hex ""))) (".x224" (:octets (:hex ""))) (".x225" (:octets (:hex ""))) (".x226" (:octets (:hex ""))) (".x227" (:octets (:hex ""))) (".x228" (:octets (:hex ""))) (".x229" (:octets (:hex ""))) (".x230" (:octets (:hex ""))) (".x231" (:octets (:hex ""))) (".x232" (:octets (:hex ""))) (".x233" (:octets (:hex ""))) (".x234" (:octets (:hex ""))) (".x235" (:octets (:hex ""))) (".x236" (:octets (:hex ""))) (".x237" (:octets (:hex ""))) (".x238" (:octets (:hex ""))) (".x239" (:octets (:hex ""))) (".x240" (:octets (:hex ""))) (".x241" (:octets (:hex ""))) (".x242" (:octets (:hex ""))) (".x243" (:octets (:hex ""))) (".x244" (:octets (:hex ""))) (".x245" (:octets (:hex ""))) (".x246" (:octets (:hex ""))) (".x247" (:octets (:hex ""))) (".x248" (:octets (:hex ""))) (".x249" (:octets (:hex ""))) (".x250" (:octets (:hex ""))) (".x251" (:octets (:hex ""))) (".x252" (:octets (:hex ""))) (".x253" (:octets (:hex ""))) (".x254" (:octets (:hex ""))) (".x255" (:octets (:hex ""))) (".x256" (:octets (:hex ""))))))
   :expected (:condition :input-size :raw-sections nil nil))
  (:id "L05a"
   :changes
   ((:disassembly (:octets (:hex "7a7a0a")))
    (:raw-sections (:raw (".text" (:octets (:hex "90c3")))
     (".big" (:octets (:repeat 0 4194302))))))
   :expected (:condition :malformed-input :disassembly 0 0))
  (:id "L05b"
   :changes
   ((:disassembly (:octets (:hex "7a7a0a")))
    (:raw-sections (:raw (".text" (:octets (:hex "90c3")))
     (".big" (:octets (:repeat 0 4194303))))))
   :expected (:condition :input-size :raw-sections nil nil))
  (:id "L06a"
   :changes
   ((:readelf-symbols (:octets (:concat (:ascii :lf "Symbol table '.symtab' contains 4097 entries:" :lf
       "   Num:    Value          Size Type    Bind   Vis      Ndx Name"
       :lf "     0: 0000000000000000     0 NOTYPE  LOCAL  DEFAULT  UND "
       :lf)
     (:rows 1 4096 ((:dec 6) ": 0000000000000001     1 FUNC    GLOBAL DEFAULT    1 f" :lf)))))
    (:nm-symbols (:octets (:hex "7a7a0a"))))
   :expected (:condition :malformed-input :nm-symbols 0 0))
  (:id "L06b"
   :changes
   ((:readelf-symbols (:octets (:concat (:ascii :lf "Symbol table '.symtab' contains 4098 entries:" :lf
       "   Num:    Value          Size Type    Bind   Vis      Ndx Name"
       :lf "     0: 0000000000000000     0 NOTYPE  LOCAL  DEFAULT  UND "
       :lf)
     (:rows 1 4097 ((:dec 6) ": 0000000000000001     1 FUNC    GLOBAL DEFAULT    1 f" :lf)))))
    (:nm-symbols (:octets (:hex "7a7a0a"))))
   :expected (:condition :input-size :readelf-symbols 4100 250027))
  (:id "L07a"
   :changes
   ((:disassembly (:octets (:concat (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf)
     (:times 65536 (:ascii "   0:" :ht "90 " :ht " nop" :lf)))))
    (:relocation-disassembly (:octets (:hex "7a7a0a"))))
   :expected (:condition :malformed-input :relocation-disassembly 0 0))
  (:id "L07b"
   :changes
   ((:disassembly (:octets (:concat (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf)
     (:times 65537 (:ascii "   0:" :ht "90 " :ht " nop" :lf)))))
    (:relocation-disassembly (:octets (:hex "7a7a0a"))))
   :expected (:condition :input-size :disassembly 65541 983107))
  (:id "L08a"
   :changes
   ((:relocation-disassembly (:octets (:concat (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf)
     (:times 65536 (:ascii "   0:" :ht "90 " :ht " nop" :lf)))))
    (:readelf-sections (:octets (:hex "7a7a0a"))))
   :expected (:condition :malformed-input :readelf-sections 0 0))
  (:id "L08b"
   :changes
   ((:relocation-disassembly (:octets (:concat (:ascii "x.o:     file format elf64-x86-64" :lf :lf :lf
       "Disassembly of section .text:" :lf :lf)
     (:times 65537 (:ascii "   0:" :ht "90 " :ht " nop" :lf)))))
    (:readelf-sections (:octets (:hex "7a7a0a"))))
   :expected (:condition :input-size :relocation-disassembly 65541 983107))
  (:id "L10a"
   :changes
   ((:readelf-sections (:octets (:concat (:ascii "There are 256 section headers, starting at offset 0x0:" :lf :lf
       "Section Headers:" :lf
       "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al"
       :lf
       "  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0"
       :lf)
     (:rows 1 255 ("  [" (:dec 3) "] .s" (:dec 1) "              PROGBITS        0000000000000000 000000 000000 00      0   0  1" :lf))
     (:ascii "Key to Flags:" :lf
       "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),"
       :lf
       "  L (link order), O (extra OS processing required), G (group), T (TLS),"
       :lf
       "  C (compressed), x (unknown), o (OS specific), E (exclude),"
       :lf "  D (mbind), l (large), p (processor specific)" :lf))))
    (:readelf-symbols (:octets (:hex "7a7a0a"))))
   :expected (:condition :malformed-input :readelf-symbols 0 0))
  (:id "G01"
   :changes
   ((:readelf-sections (:octets (:ascii :lf "Section Headers:" :lf
       "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al"
       :lf
       "  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0"
       :lf
       "  [ 1] .text             PROGBITS        0000000000000000 000000 000002 00  AX  0   0  1"
       :lf "Key to Flags:" :lf
       "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),"
       :lf
       "  L (link order), O (extra OS processing required), G (group), T (TLS),"
       :lf
       "  C (compressed), x (unknown), o (OS specific), E (exclude),"
       :lf "  D (mbind), l (large), p (processor specific)" :lf))))
   :expected (:condition :malformed-input :readelf-sections 0 0))
  (:id "G02"
   :changes
   ((:readelf-sections (:octets (:ascii "There are 2 section headers, starting at offset 0x0:" :lf
       "Section Headers:" :lf
       "  [Nr] Name              Type            Address          Off    Size   ES Flg Lk Inf Al"
       :lf
       "  [ 0]                   NULL            0000000000000000 000000 000000 00      0   0  0"
       :lf
       "  [ 1] .text             PROGBITS        0000000000000000 000000 000002 00  AX  0   0  1"
       :lf "Key to Flags:" :lf
       "  W (write), A (alloc), X (execute), M (merge), S (strings), I (info),"
       :lf
       "  L (link order), O (extra OS processing required), G (group), T (TLS),"
       :lf
       "  C (compressed), x (unknown), o (OS specific), E (exclude),"
       :lf "  D (mbind), l (large), p (processor specific)" :lf))))
   :expected (:condition :malformed-input :readelf-sections 1 53))
  (:id "G03"
   :changes
   ((:readelf-symbols (:octets (:ascii "Symbol table '.symtab' contains 2 entries:" :lf
       "   Num:    Value          Size Type    Bind   Vis      Ndx Name"
       :lf "     0: 0000000000000000     0 NOTYPE  LOCAL  DEFAULT  UND "
       :lf
       "     1: 0000000000000001     1 FUNC    GLOBAL DEFAULT    1 f"
       :lf))))
   :expected (:condition :malformed-input :readelf-symbols 0 0))))
