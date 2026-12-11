#!/usr/bin/env bash
# Resolve exactly one reviewed patch for the requested Immich release.
# stdout contains the verified patch script; diagnostics go to stderr.
set -euo pipefail

fail() { printf 'Immich patch gate: %s. Installation/update blocked.\n' "$*" >&2; exit 1; }

[[ $# == 2 ]] || fail 'expected RELEASE and script origin'
release="$1"
origin="$2"
[[ "$release" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "unsupported release $release"
[[ "$origin" =~ ^https://raw\.githubusercontent\.com/Tooelite/immich-community-installer/[A-Za-z0-9._/-]+$ ]] ||
  fail 'untrusted installer origin'
# Both files must be present in the selected installer ref. An approval is
# deliberately separate from a patch candidate.
tmp="$(mktemp -d)" || fail 'cannot create temporary directory'
trap 'rm -rf -- "$tmp"' EXIT
base="${origin%/}/patches/immich"
curl -fsSL --retry 2 --connect-timeout 10 --max-time 60 "$base/approved-$release.sha256" -o "$tmp/approval" ||
  fail "no approved patch for $release (or approval unavailable)"
expected="$(cat "$tmp/approval")"
[[ "$expected" =~ ^[0-9a-f]{64}$ ]] || fail "invalid approval for $release"
curl -fsSL --retry 2 --connect-timeout 10 --max-time 60 "$base/patch-$release.sh" -o "$tmp/patch" ||
  fail "patch unavailable for $release"
actual="$(sha256sum "$tmp/patch")" || fail 'cannot calculate checksum'
actual="${actual%% *}"
[[ "$actual" == "$expected" ]] || fail "patch checksum mismatch for $release"
[[ -s "$tmp/patch" ]] || fail "empty patch for $release"
bash -n "$tmp/patch" || fail "invalid Bash patch for $release"
cat "$tmp/patch"
