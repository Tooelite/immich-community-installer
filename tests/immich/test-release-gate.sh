#!/usr/bin/env bash
# Test release selection without contacting GitHub or changing the system.
set -euo pipefail
root="$(cd "$(dirname "$0")/../.." && pwd)"
gate="$root/patches/immich/release-gate.sh"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export FIXTURE="$tmp/files"
mkdir -p "$FIXTURE" "$tmp/bin"
cat > "$tmp/bin/curl" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
url=''
out=''
while (($#)); do
  case "$1" in
    https://*) url="$1"; shift ;;
    -o) out="$2"; shift 2 ;;
    *) shift ;;
  esac
done
[[ -n "$url" && -n "$out" ]] || exit 22
cp "$FIXTURE/${url##*/}" "$out"
MOCK
chmod +x "$tmp/bin/curl"
export PATH="$tmp/bin:$PATH"
origin=https://raw.githubusercontent.com/Tooelite/immich-community-installer/main
release=v9.8.7
patch="$FIXTURE/patch-$release.sh"
approval="$FIXTURE/approved-$release.sha256"
expect_blocked() {
  if bash "$gate" "$@" >"$tmp/output" 2>"$tmp/error"; then
    echo "Expected blocked release: $*" >&2
    exit 1
  fi
  [[ ! -s "$tmp/output" ]]
  grep -q 'blocked' "$tmp/error"
}
expect_blocked "$release" "$origin"
expect_blocked latest "$origin"
expect_blocked "$release" https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main
printf '#!/usr/bin/env bash\nprintf "test patch\\n"\n' >"$patch"
expect_blocked "$release" "$origin"
printf '%064d\n' 0 >"$approval"
expect_blocked "$release" "$origin"
sha256sum "$patch" | cut -d' ' -f1 >"$approval"
bash "$gate" "$release" "$origin" >"$tmp/output"
cmp "$patch" "$tmp/output"
printf '# altered\n' >>"$patch"
expect_blocked "$release" "$origin"
printf 'not valid bash (\n' >"$patch"
sha256sum "$patch" | cut -d' ' -f1 >"$approval"
expect_blocked "$release" "$origin"
rm "$patch"
expect_blocked "$release" "$origin"
echo 'Release gate tests passed'
