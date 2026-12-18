#!/usr/bin/env bash
# Runs install.sh's unused_space_hint against stand-ins for findmnt, lvs and vgs, to check that it only
# speaks up when the root disk is on LVM and the volume group has room. Run from the repo root; CI runs
# it in the check job.
set -euo pipefail

fail() {
  echo "INSTALLER HINTS TEST FAILED: $*" >&2
  exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin"

eval "$(sed -n '/^unused_space_hint() {$/,/^}$/p' install.sh)"
[ "$(type -t unused_space_hint)" = function ] || fail "unused_space_hint was not found in install.sh"

stub() { printf '#!/usr/bin/env bash\n%s\n' "$2" >"$work/bin/$1" && chmod +x "$work/bin/$1"; }
run_hint() { PATH="$work/bin:$PATH" unused_space_hint; }

stub findmnt 'echo /dev/mapper/ubuntu--vg-ubuntu--lv'
stub lvs 'case "$*" in *lv_path*) echo "  /dev/ubuntu-vg/ubuntu-lv" ;; *vg_name*) echo "  ubuntu-vg" ;; esac'
stub vgs 'echo "  104857600.00"'
out="$(run_hint)"
case "$out" in *"about 100 GB"*"sudo lvextend -r -l +100%FREE /dev/ubuntu-vg/ubuntu-lv"*) ;; *) fail "no hint with 100 GB free: $out" ;; esac
echo "ok: free space in the volume group is reported with the exact command"

stub vgs 'echo "  0.00"'
[ -z "$(run_hint)" ] || fail "a hint was given with nothing free"
echo "ok: no hint when the volume group is full"

stub vgs 'echo "  524288.00"'
[ -z "$(run_hint)" ] || fail "a hint was given for less than 1 GB"
echo "ok: no hint for less than 1 GB"

stub lvs 'exit 5'
[ -z "$(run_hint)" ] || fail "a hint was given when the root disk is not on LVM"
echo "ok: no hint when the root disk is not on LVM"

stub findmnt 'exit 1'
[ -z "$(run_hint)" ] || fail "a hint was given when findmnt failed"
echo "ok: no hint when the root device is unknown"

stub findmnt 'echo /dev/mapper/ubuntu--vg-ubuntu--lv'
stub lvs 'case "$*" in *lv_path*) echo "  /dev/ubuntu-vg/ubuntu-lv" ;; *vg_name*) echo "  ubuntu-vg" ;; esac'
stub vgs 'echo "  garbage"'
[ -z "$(run_hint)" ] || fail "a hint was given for a value that is not a number"
echo "ok: no hint for output that is not a number"

echo "INSTALLER HINTS TEST PASSED"
