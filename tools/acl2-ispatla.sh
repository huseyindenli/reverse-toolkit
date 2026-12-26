#!/bin/bash
# Bir ACL2 kitabını sertifikalatır ve adı verilen teoremlerin ispatlandığını yazar.
#
#   tools/acl2-ispatla.sh KİTAP.lisp ÇIKTI.txt TEOREM...
#
# Kitap tek dosya olmalıdır.  skip-proofs, aksiyom (defaxiom) ve güven etiketi
# (trust tag) içeren kitap reddedilir.  ÇIKTI.txt yalnız her teorem ispatlandıysa
# yazılır; kitabın özetini, ACL2 sürümünü ve teorem adlarını taşır.
# ACL2: REVERSE_ACL2 (varsayılan ~/reverse-tools/acl2/acl2-*/saved_acl2).
set -u
dur() { echo "acl2-ispatla: ${1//[[:cntrl:]]/?}" >&2; exit 2; }
[ $# -ge 3 ] || dur "kullanım: tools/acl2-ispatla.sh KİTAP.lisp ÇIKTI.txt TEOREM..."
kitap=$1 cikti=$2; shift 2
[ -f "$kitap" ] && [ -r "$kitap" ] || dur "kitap bulunamadı veya okunamıyor: $kitap"
[ ! -e "$cikti" ] && [ ! -L "$cikti" ] || dur "çıktı zaten var, üzerine yazılmaz: $cikti"
[ -d "$(dirname -- "$cikti")" ] || dur "çıktı dizini yok: $cikti"
for t; do [[ $t =~ ^[a-z][a-z0-9-]*$ ]] || dur "teorem adı geçersiz: $t"; done
acl2=${REVERSE_ACL2:-$(printf '%s\n' "$HOME"/reverse-tools/acl2/acl2-*/saved_acl2 | tail -n 1)}
[ -x "$acl2" ] || dur "ACL2 bulunamadı: $acl2"

is=$(mktemp -d) || exit 2
trap 'rm -rf "$is"' EXIT
cp -- "$kitap" "$is/kitap.lisp" || dur "kitap okunamadı: $kitap"
kos() {   # kos GÜNLÜK: komutları standart girdiden alır, her zaman geçici dizinde
  (cd "$is" && HOME=$is TMPDIR=$is ACL2_CUSTOMIZATION=NONE SBCL_USER_ARGS= \
    timeout "${REVERSE_ACL2_SURE:-600}" "$acl2") > "$is/$1" 2>&1
}
echo '(certify-book "kitap" 0 nil :skip-proofs-okp nil :defaxioms-okp nil :ttags nil)' | kos ispat
[ -s "$is/kitap.cert" ] ||
  dur "kitap sertifikalanmadı: $(grep -a -m 1 -E '^(ACL2 Error|HARD ACL2 ERROR)|not found' "$is/ispat")"

iz=$(od -An -N8 -tx8 /dev/urandom | tr -d ' ')   # kitabın bilemeyeceği satır başı
# İkinci, temiz süreç: sertifika geçerli mi, teoremler gerçekten içinde mi?
{ echo '(include-book "kitap" :uncertified-okp nil :skip-proofs-okp nil :defaxioms-okp nil :ttags nil)'
  echo '(cw "~%@'"$iz"' ~s0~%" (f-get-global (quote acl2-version) state))'
  for t; do
    echo "(if (getpropc '$t 'theorem nil (w state)) (cw \"~%@$iz $t~%\") nil)"
  done; } | kos denetim
grep -aq "^@$iz ACL2 Version " "$is/denetim" || dur "sertifika denetlenemedi"
for t; do grep -aqx "@$iz $t" "$is/denetim" || dur "kitapta ispatlanmış teorem yok: $t"; done
{ echo "reverse-acl2/1"
  echo "arac $(sed -n 's/^@'"$iz"' \(ACL2 .*\)/\1/p' "$is/denetim")"
  echo "kitap-sha256 $(sha256sum < "$is/kitap.lisp" | cut -c1-64)"
  printf 'teorem %s\n' "$@"
  echo "SON $#"; } > "$is/cikti"
(set -C; cat "$is/cikti" > "$cikti") 2>/dev/null || dur "çıktı yazılamadı: $cikti"
echo "ispatlandı: $# teorem"
