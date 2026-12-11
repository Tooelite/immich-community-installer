#!/usr/bin/env bash
set -euo pipefail
script="${1:-$(dirname "$0")/../../ct/immich.sh}"
source <(sed -n '/^immich_sshfs_details() {/,/^immich_check_fork || exit 1/{/^immich_check_fork || exit 1/d;p;}' "$script")
msg_error() { printf 'error: %s\n' "$*" >&2; }
msg_warn() { printf 'warning: %s\n' "$*" >&2; }
msg_ok() { printf '%s\n' "$*"; }
msg_info() { :; }
SSHFS_HOST=storage SSHFS_USER=reader SSHFS_PATH=/photos SSHFS_MOUNT=/mnt/immich-library
entry="reader@storage:/photos /mnt/immich-library fuse.sshfs ro,_netdev,nofail,allow_other,IdentityFile=/root/.ssh/id_ed25519_immich,IdentitiesOnly=yes,BatchMode=yes,StrictHostKeyChecking=yes,ConnectTimeout=10 0 0"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export work
reset_case() {
  : > "$work/fstab"; : > "$work/active"; : > "$work/log"
  bad_dir=0 mount_fail=0 access_fail=0 backup_fail=0
}
immich_sshfs_exec() {
  case "$1" in
    awk) awk "$2" "$3" "$4" "$work/fstab" ;;
    findmnt) [[ -s "$work/active" ]] && cat "$work/active" ;;
    bash)
      if [[ "$3" == *realpath* ]]; then
        [[ "$bad_dir" == 0 ]]
      elif [[ "$3" == *mktemp* ]]; then
        [[ "$backup_fail" == 0 ]] || return 1
        cp "$work/fstab" "$work/backup"
        printf '%s\n' "$5" >> "$work/fstab"
        echo backup >> "$work/log"
      else return 99; fi ;;
    install|systemctl) echo "$1" >> "$work/log" ;;
    mount) echo mount >> "$work/log"; [[ "$mount_fail" == 0 ]] || return 1
      echo "reader@storage:/photos fuse.sshfs ro,nosuid" > "$work/active" ;;
    runuser) [[ "$*" == "runuser -u immich -- ls -A -- /mnt/immich-library" ]] && [[ "$access_fail" == 0 ]] ;;
    *) return 99 ;;
  esac
}
assert_fail() { if immich_sshfs_mount; then echo "unexpected success" >&2; exit 1; fi; }
reset_case
printf "%s\n" "# existing comment" "UUID=abc / ext4 defaults 0 1" > "$work/fstab"
immich_sshfs_mount
[[ "$(tail -n 1 "$work/fstab")" == "$entry" ]]
[[ -f "$work/backup" ]]
immich_sshfs_mount
[[ "$(wc -l <"$work/fstab")" == 3 ]]
[[ "$(grep -c '^mount$' "$work/log")" == 1 ]]
echo PASS fresh and repeated configuration
reset_case
printf '%s\n%s\n' "$entry" "$entry" > "$work/fstab"
assert_fail
[[ ! -s "$work/log" ]]
echo PASS duplicate fstab rejected
reset_case
echo "other:/path /mnt/immich-library fuse.sshfs rw 0 0" > "$work/fstab"
assert_fail
[[ ! -s "$work/log" ]]
echo PASS conflicting fstab rejected
reset_case
echo "reader@storage:/photos fuse.sshfs rw,nosuid" > "$work/active"
assert_fail
[[ ! -s "$work/log" ]]
echo PASS writable existing mount rejected
reset_case
bad_dir=1
assert_fail
[[ ! -s "$work/fstab" ]]
echo PASS nonempty or unsafe directory rejected
reset_case
backup_fail=1
assert_fail
[[ ! -s "$work/fstab" ]]
echo PASS backup failure prevents fstab write
reset_case
mount_fail=1
assert_fail
[[ "$(cat "$work/fstab")" == "$entry" ]]
mount_fail=0
immich_sshfs_mount
[[ "$(wc -l <"$work/fstab")" == 1 ]]
echo PASS retry after failed mount
reset_case
access_fail=1
assert_fail
echo PASS service user access failure reported
prompt_confirm() { return 0; }
key="$work/keydir/testkey"
immich_sshfs_key "$key"
hash=$(sha256sum "$key")
immich_sshfs_key "$key"
[[ "$(sha256sum "$key")" == "$hash" ]]
rm "$key.pub"
if immich_sshfs_key "$key"; then exit 1; fi
[[ "$(sha256sum "$key")" == "$hash" ]]
echo PASS key reuse and incomplete pair rejection
