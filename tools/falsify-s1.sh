#!/bin/bash
# tools/falsify-s1.sh — REV-MANUAL-CORE-01-S1 koşucusu için adlandırılmış
# hata-enjeksiyon vakaları (I-0004 F1-F2 düzeltmesi, I-0004-A1).
#
# Kullanım:
#   tools/falsify-s1.sh --repo DIZIN --deps-root DIZIN VAKA
#
# --repo: tools/run-tests.lisp'i koşulacak temiz git çalışma ağacı (örneğin
# düzeltme öncesi commit'in ayrı bir klonu). Varsayılan yoktur.
#
# Vakalar ve düzeltilmiş koşucudan beklenen makbuz:
#   GIT-HEAD-FAULT-001       `git rev-parse --verify HEAD` başarısız  -> git-unavailable
#   GIT-STATUS-FAULT-001     `git status` başarısız                   -> git-unavailable
#   GIT-BLOB-FAULT-001       bağımlılık kaydı blob sorgusu başarısız  -> git-unavailable
#   GIT-BLOB-MALFORMED-001   blob sorgusu exit 0 ama 40-hex değil     -> git-unavailable
#   POLICY-API-FAULT-001     SB-C::POLICY-TO-DECL-SPEC paketten kalkar -> policy-probe-failed
#
# Harness hüküm vermez: koşucunun stdout'unu aynen geçirir ve koşucunun exit
# code'uyla çıkar. Hükmü makbuzu okuyan owner/reviewer verir. Sahte `git`
# yalnız `mktemp -d` ile açılan repo-dışı geçici dizinde yaşar ve çıkışta
# silinir; harness repo içine yazmaz. Koşucu her zaman correctness profili ve
# inventory seçimiyle çalışır.

set -u

usage() {
  echo "Kullanım: tools/falsify-s1.sh --repo DIZIN --deps-root DIZIN VAKA" >&2
  echo "Vakalar: GIT-HEAD-FAULT-001 GIT-STATUS-FAULT-001 GIT-BLOB-FAULT-001 GIT-BLOB-MALFORMED-001 POLICY-API-FAULT-001" >&2
  exit 2
}

repo=""; deps=""; case_id=""
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) [ $# -ge 2 ] && [ -z "$repo" ] || usage; repo=$2; shift 2 ;;
    --deps-root) [ $# -ge 2 ] && [ -z "$deps" ] || usage; deps=$2; shift 2 ;;
    -*) usage ;;
    *) [ -z "$case_id" ] || usage; case_id=$1; shift ;;
  esac
done
[ -n "$repo" ] && [ -n "$deps" ] && [ -n "$case_id" ] || usage
[ -f "$repo/tools/run-tests.lisp" ] || usage

fault=""; policy_fault=0
case "$case_id" in
  GIT-HEAD-FAULT-001) fault=head ;;
  GIT-STATUS-FAULT-001) fault=status ;;
  GIT-BLOB-FAULT-001) fault=blob ;;
  GIT-BLOB-MALFORMED-001) fault=blob-malformed ;;
  POLICY-API-FAULT-001) policy_fault=1 ;;
  *) usage ;;
esac

real_git=$(command -v git) || { echo "falsify-s1: git bulunamadı" >&2; exit 2; }
shim_dir=$(mktemp -d) || exit 2
trap 'rm -rf "$shim_dir"' EXIT

# Sahte git: koşucu her zaman `git -C <repo> <komut> ...` biçiminde çağırır;
# hedef işlem $3 ve sonrasındaki argümanlarla seçilir, gerisi gerçek git'e gider.
cat >"$shim_dir/git" <<'EOF'
#!/bin/sh
case "${REV_FALSIFY_FAULT:-}:${3:-}:${4:-}:${5:-}" in
  head:rev-parse:--verify:HEAD) exit 128 ;;
  status:status:*) exit 128 ;;
  blob:rev-parse:--verify:HEAD:*) exit 128 ;;
  blob-malformed:rev-parse:--verify:HEAD:*) echo "not-a-blob-id"; exit 0 ;;
esac
exec "$REV_FALSIFY_REAL_GIT" "$@"
EOF
chmod +x "$shim_dir/git"

echo "falsify-s1: vaka=$case_id repo=$repo" >&2
cd "$repo" || exit 2
if [ "$policy_fault" = 1 ]; then
  sbcl --non-interactive --no-sysinit --no-userinit \
       --eval '(progn (sb-ext:unlock-package "SB-C") (unintern (find-symbol "POLICY-TO-DECL-SPEC" "SB-C") "SB-C") (sb-ext:lock-package "SB-C"))' \
       --load tools/run-tests.lisp --end-toplevel-options \
       --deps-root "$deps" --profile correctness --select inventory
else
  PATH="$shim_dir:$PATH" REV_FALSIFY_FAULT=$fault REV_FALSIFY_REAL_GIT=$real_git \
  sbcl --non-interactive --no-sysinit --no-userinit \
       --load tools/run-tests.lisp --end-toplevel-options \
       --deps-root "$deps" --profile correctness --select inventory
fi
