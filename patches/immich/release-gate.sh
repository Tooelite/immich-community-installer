#!/usr/bin/env bash
# Shared by the host and container installer. The core provides downloads and logging.
immich_read_patch_file() {
  if declare -F _cs_fetch_text >/dev/null; then
    _cs_fetch_text "patches/immich/$1"
  else
    _cs_curl_retry "${COMMUNITY_SCRIPTS_URL%/}/patches/immich/$1"
  fi
}

immich_check_release() {
  local requested="${var_appversion:-${APPLICATION_VERSION:-}}"
  if [[ ! "$1" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ||
    ( -n "$requested" && "${requested#v}" != "${1#v}" ) ]]; then
    msg_error "Unsupported Immich release: ${requested:-$1}"
    return 1
  fi
}

immich_prepare_patch() {
  local release="$1" actual
  immich_check_release "$release" || return 1
  msg_info "Checking Immich $release patch"
  # Only an exact version directory is supported; never fall back to another patch.
  if ! IMMICH_PATCH_CONTENT="$(immich_read_patch_file "${release#v}/patch.sh" && printf '.')"; then
    msg_error "No patch available for Immich $release"
    return 1
  fi
  IMMICH_PATCH_CONTENT="${IMMICH_PATCH_CONTENT%.}"
  if [[ -z "$IMMICH_PATCH_CONTENT" ]] || ! bash -n <<<"$IMMICH_PATCH_CONTENT"; then
    msg_error "Invalid Immich patch for $release"
    return 1
  fi
  # Detect changes between host and container and updates to an installed patch.
  actual="$(printf '%s' "$IMMICH_PATCH_CONTENT" | sha256sum)" || return 1
  actual="${actual%% *}"
  if [[ -n "${IMMICH_PATCH_SHA256:-}" && "$IMMICH_PATCH_SHA256" != "$actual" ]]; then
    msg_error "Immich patch changed during installation"
    return 1
  fi
  export IMMICH_PATCH_SHA256="$actual"
  msg_ok "Immich $release patch available"
}

immich_apply_patch() {
  msg_info "Applying Immich $1 patch"
  if ! $STD bash -c "$IMMICH_PATCH_CONTENT" -- "$2"; then
    msg_error "Immich patch failed; build aborted"
    return 1
  fi
  msg_ok "Immich patch applied"
}
