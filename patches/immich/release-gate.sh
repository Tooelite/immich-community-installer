#!/usr/bin/env bash
# Immich-specific checks; downloads and console output use the Community core.

immich_read_patch_file() {
  local rel="patches/immich/$1"
  if declare -F _cs_fetch_text >/dev/null; then
    _cs_fetch_text "$rel"
  else
    curl_with_retry "${COMMUNITY_SCRIPTS_URL%/}/$rel" -
  fi
}

immich_prepare_patch() {
  local release="$1" expected actual source_ref expected_ref
  msg_info "Verifying approved Immich $release protection patch"
  if [[ ! "$release" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ||
    ! "$COMMUNITY_SCRIPTS_URL" =~ ^https://raw\.githubusercontent\.com/Tooelite/immich-community-installer/[0-9a-f]{40}$ ]]; then
    msg_error "Immich patch gate: invalid release or installer snapshot; installation/update blocked"
    return 1
  fi
  if ! expected="$(immich_read_patch_file "approved-$release.sha256")" ||
    [[ ! "$expected" =~ ^[0-9a-f]{64}$ ]]; then
    msg_error "Immich patch gate: no valid approval for $release; installation/update blocked"
    return 1
  fi
  # The sentinel preserves trailing newlines so the digest covers the exact bytes.
  if ! IMMICH_PATCH_CONTENT="$(immich_read_patch_file "patch-$release.sh" && printf '.')"; then
    msg_error "Immich patch gate: patch unavailable for $release; installation/update blocked"
    return 1
  fi
  IMMICH_PATCH_CONTENT="${IMMICH_PATCH_CONTENT%.}"
  actual="$(printf '%s' "$IMMICH_PATCH_CONTENT" | sha256sum)" || return 1
  actual="${actual%% *}"
  if [[ "$actual" != "$expected" || -z "$IMMICH_PATCH_CONTENT" ]] ||
    ! bash -n <<<"$IMMICH_PATCH_CONTENT"; then
    msg_error "Immich patch gate: invalid patch or checksum mismatch for $release; installation/update blocked"
    return 1
  fi
  expected_ref="$(sed -nE "s/^expected_ref='([0-9a-f]{40})'$/\1/p" <<<"$IMMICH_PATCH_CONTENT")"
  if [[ ! "$expected_ref" =~ ^[0-9a-f]{40}$ ]] ||
    ! source_ref="$(curl_with_retry "https://api.github.com/repos/immich-app/immich/commits/tags/$release" - '-H Accept:application/vnd.github.sha')" ||
    [[ "$source_ref" != "$expected_ref" ]]; then
    msg_error "Immich patch gate: upstream source commit does not match approval; installation/update blocked"
    return 1
  fi
  IMMICH_PATCH_SHA256="$actual"
  msg_ok "Verified approved Immich $release protection patch"
}

immich_apply_patch() {
  msg_info "Applying Immich $1 manual deletion protection patch"
  if ! $STD bash -c "$IMMICH_PATCH_CONTENT" -- "$1" "$2"; then
    msg_error "Immich patch failed; refusing to build or deploy unpatched code"
    return 1
  fi
  msg_ok "Applied Immich $1 manual deletion protection patch"
  msg_warn "Protection defaults to enabled; configure it in Administration > External Library"
}

immich_record_patch() {
  # Only the patch digest is tracked here. The core owns the Immich version stamp.
  printf '%s\n' "$IMMICH_PATCH_SHA256" >"$HOME/.immich_patch_sha256"
}
