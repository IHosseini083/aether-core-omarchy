# Checksum-verified installation, upgrade, and removal for Aether Core and Zeptun.

readonly AETHER_CORE_VERSION="v2.5.0"
readonly AETHER_CORE_MAX_BYTES=$((64 * 1024 * 1024))

readonly ZEPTUN_VERSION="v1.1.3"
readonly ZEPTUN_MAX_BYTES=$((8 * 1024 * 1024))

core_expected_sha256() {
  case "$1" in
    aether-linux-x86_64.tar.gz) echo "9568f2a608bc8807edd8e9730199905748b45cf4751d460570fa99045db74ca3" ;;
    aether-linux-arm64.tar.gz)  echo "5ec83bc752b77d5413e6699ec1e4b734d6ceeded238be911a2dbd08f314cb679" ;;
    aether-linux-armv7.tar.gz)  echo "4145bca3e4d439b8698f6055cabb43f60d44006fb9c3ee90f5068bd641075bb6" ;;
    *) return 1 ;;
  esac
}

zeptun_expected_sha256() {
  case "$1" in
    zeptun-linux-x86_64) echo "6e007825868eade9590e7dfe14ee1a0f9af5331f9eeb15856bff7c2f0b940f7b" ;;
    zeptun-linux-arm64)  echo "e031436dae864a83587d0d834766ade0352960f5997f4141d0f221bd7bffd59" ;;
    zeptun-linux-armv7)  echo "30916265a742ed2bec0fc66d43f3b22c1c0b4556ce771bc5f817cb602be7c9f7" ;;
    zeptun-linux-i686)   echo "3fe1b3d2ffb640b640cbbdc3c20f78e57abf8fce651bc9da3e263b84c63ce8d0" ;;
    *) return 1 ;;
  esac
}

download_verified_asset() {
  local url="$1" expected_sha="$2" max_bytes="$3" dest="$4"
  local dl_ok=0
  if curl -fsSL --connect-timeout 10 -m 300 --speed-time 30 --speed-limit 1024 --max-filesize "$max_bytes" "$url" -o "$dest"; then
    dl_ok=1
  elif is_running && curl -fsSL --connect-timeout 10 -m 300 --speed-time 30 --speed-limit 1024 --max-filesize "$max_bytes" -x "socks5h://127.0.0.1:${SOCKS_PORT}" "$url" -o "$dest"; then
    echo "Downloaded via proxy fallback."
    dl_ok=1
  fi

  if (( dl_ok != 1 )); then
    echo "Download failed or exceeded the ${max_bytes}-byte cap. Check your internet connection." >&2
    return 1
  fi

  local actual_sha
  if ! actual_sha=$(sha256sum "$dest" | awk '{print $1}') || [[ "$actual_sha" != "$expected_sha" ]]; then
    echo "Checksum mismatch: expected ${expected_sha}, got ${actual_sha:-none}. Aborting." >&2
    return 1
  fi
  echo "Checksum OK."
}

extract_core_archive() {
  local archive="$1" dest="$2"
  local members entry line type_char

  if ! members=$(tar -tzf "$archive"); then
    echo "Error: downloaded file is not a valid tar.gz archive." >&2
    return 1
  fi

  while IFS= read -r entry; do
    [[ -n "$entry" ]] || continue
    if [[ "$entry" == /* || "$entry" == *".."* ]]; then
      echo "Error: invalid or dangerous path detected in core archive: $entry" >&2
      return 1
    fi
    case "$entry" in
      aether|pt|pt/*|LICENSES|LICENSES/*) ;;
      *)
        echo "Error: archive contains unexpected member '$entry'." >&2
        return 1
        ;;
    esac
  done <<< "$members"

  for entry in aether pt/ pt/lyrebird pt/psiphon-tunnel-core; do
    if ! line=$(tar -tvzf "$archive" "$entry" 2>/dev/null); then
      echo "Error: expected member '$entry' missing from archive." >&2
      return 1
    fi
    type_char="${line:0:1}"
    case "$entry" in
      pt/) [[ "$type_char" == "d" ]] || { echo "Error: '$entry' is not a directory." >&2; return 1; } ;;
      *)   [[ "$type_char" == "-" ]] || { echo "Error: '$entry' is not a regular file." >&2; return 1; } ;;
    esac
  done

  tar -xzf "$archive" -C "$dest" --no-same-owner --no-same-permissions
  chmod 0755 "$dest/aether" "$dest/pt" "$dest/pt/lyrebird" "$dest/pt/psiphon-tunnel-core"
  if [[ -d "$dest/LICENSES" ]]; then
    chmod 0755 "$dest/LICENSES"
    chmod 0644 "$dest"/LICENSES/* 2>/dev/null || true
  fi
}

cmd_install() {
  local arch release_file=""
  arch=$(uname -m)
  case "$arch" in
    x86_64)        release_file="aether-linux-x86_64.tar.gz" ;;
    aarch64|arm64) release_file="aether-linux-arm64.tar.gz" ;;
    armv7l)        release_file="aether-linux-armv7.tar.gz" ;;
    *)             echo "Unsupported architecture: $arch" >&2; return 1 ;;
  esac

  local expected_sha
  expected_sha=$(core_expected_sha256 "$release_file") || {
    echo "Error: no pinned checksum for $release_file." >&2
    return 1
  }

  mkdir -p "$BIN_DIR" "$RUN_DIR/.staging"
  local url="https://github.com/CluvexStudio/Aether/releases/download/${AETHER_CORE_VERSION}/${release_file}"
  local tmp_file staging
  tmp_file=$(mktemp "$RUN_DIR/.staging/aether-dl.XXXXXX")
  staging=$(mktemp -d "$RUN_DIR/.staging/aether-ext.XXXXXX")
  echo "Downloading Aether ${AETHER_CORE_VERSION} ($arch)…"

  if ! download_verified_asset "$url" "$expected_sha" "$AETHER_CORE_MAX_BYTES" "$tmp_file"; then
    rm -rf "$tmp_file" "$staging"
    return 1
  fi

  if ! extract_core_archive "$tmp_file" "$staging"; then
    rm -rf "$staging" "$tmp_file"
    return 1
  fi
  rm -f "$tmp_file"

  rm -rf "$BIN_DIR/pt" "$BIN_DIR/LICENSES"
  mkdir -p "$BIN_DIR"
  mv "$staging/aether" "$BIN_DIR/aether"
  mv "$staging/pt" "$BIN_DIR/pt"
  [[ -d "$staging/LICENSES" ]] && mv "$staging/LICENSES" "$BIN_DIR/LICENSES"
  rmdir "$staging" 2>/dev/null || rm -rf "$staging"

  CUSTOM_BIN="$BIN_DIR/aether"
  save_config
  echo "Installed Aether ${AETHER_CORE_VERSION} to $BIN_DIR/aether"

  if command -v setcap &>/dev/null && sudo -n setcap cap_net_admin+ep "$BIN_DIR/aether" 2>/dev/null; then
    echo "Granted CAP_NET_ADMIN to Aether core."
  fi

  if is_running; then
    echo "Restarting tunnel with new core…"
    cmd_restart
  fi
}

cmd_remove_core() {
  local target="${1:-}"
  [[ -n "$target" ]] || target="$(detect_aether_bin || true)"
  [[ -n "$target" ]] || { echo "No core found to remove." >&2; return 1; }

  target="$(readlink -f "$target" 2>/dev/null || echo "$target")"
  if ! is_cluvex_aether "$target"; then
    echo "Error: '$target' is not a valid Aether binary." >&2
    return 1
  fi

  local active
  active=$(detect_aether_bin || true)
  active="$(readlink -f "$active" 2>/dev/null || echo "$active")"
  if [[ -n "$active" && "$target" == "$active" ]] && is_running; then
    echo "Stopping Aether daemon before removing active core…"
    cmd_stop >/dev/null 2>&1 || true
  fi

  local managed_bin
  managed_bin="$(readlink -f "$BIN_DIR/aether" 2>/dev/null || echo "$BIN_DIR/aether")"
  if [[ "$target" == "$managed_bin" ]]; then
    rm -f "$BIN_DIR/aether"
    rm -rf "$BIN_DIR/pt" "$BIN_DIR/LICENSES"
    rmdir "$BIN_DIR" 2>/dev/null || true
    echo "Removed managed core files from $BIN_DIR"
  else
    if ! rm -f "$target" 2>/dev/null; then
      echo "Error: failed to remove '$target' (permission denied?)." >&2
      return 1
    fi
    echo "Removed $target"
  fi

  if [[ -n "$CUSTOM_BIN" && "$(readlink -f "$CUSTOM_BIN" 2>/dev/null || echo "$CUSTOM_BIN")" == "$target" ]]; then
    CUSTOM_BIN=""
    save_config
  fi
  rm -f "$RUN_DIR/cores.cache" 2>/dev/null || true
}

cmd_zeptun_install() {
  local arch release_file=""
  arch=$(uname -m)
  case "$arch" in
    x86_64)        release_file="zeptun-linux-x86_64" ;;
    aarch64|arm64) release_file="zeptun-linux-arm64" ;;
    armv7l)        release_file="zeptun-linux-armv7" ;;
    i686)          release_file="zeptun-linux-i686" ;;
    *)             echo "Unsupported architecture: $arch" >&2; return 1 ;;
  esac

  local expected_sha
  expected_sha=$(zeptun_expected_sha256 "$release_file") || {
    echo "Error: no pinned checksum for $release_file." >&2
    return 1
  }

  mkdir -p "$BIN_DIR" "$RUN_DIR/.staging"
  local url="https://github.com/Noisemux/zeptun/releases/download/${ZEPTUN_VERSION}/${release_file}"
  local tmp_file
  tmp_file=$(mktemp "$RUN_DIR/.staging/zeptun-dl.XXXXXX")
  echo "Downloading Zeptun ${ZEPTUN_VERSION} ($arch)…"

  if ! download_verified_asset "$url" "$expected_sha" "$ZEPTUN_MAX_BYTES" "$tmp_file"; then
    rm -f "$tmp_file"
    return 1
  fi

  if ! mv -f "$tmp_file" "$BIN_DIR/zeptun.new"; then
    rm -f "$tmp_file"
    return 1
  fi
  chmod 0755 "$BIN_DIR/zeptun.new"
  mv -f "$BIN_DIR/zeptun.new" "$BIN_DIR/zeptun"
  rm -f "$RUN_DIR/zeptun.cache" 2>/dev/null || true

  echo "Installed Zeptun ${ZEPTUN_VERSION} to $BIN_DIR/zeptun"

  if ! zeptun_ensure_cap "$BIN_DIR/zeptun"; then
    zeptun_log "CAP_NET_ADMIN not granted during install"
  fi

  local abin
  if abin=$(detect_aether_bin 2>/dev/null) && [[ -n "$abin" ]]; then
    ensure_cap_net_admin "$abin" "Aether core" || true
  fi

  zeptun_state_read
  if [[ "$SYSROUTE_ENABLED" == "1" && "$Z_STATE" == "RUNNING" ]]; then
    echo "Restarting system routing with new engine…"
    zeptun_stop_engine
    zeptun_spawn_async_start
  fi
}

cmd_zeptun_remove() {
  local target="${1:-}"
  if [[ -z "$target" ]]; then
    target="$(zeptun_discover_bin_cached 2>/dev/null || true)"
    [[ -n "$target" ]] || target="$BIN_DIR/zeptun"
  fi
  target="$(readlink -f "$target" 2>/dev/null || echo "$target")"

  zeptun_state_read
  if [[ "$Z_STATE" == "RUNNING" || "$Z_STATE" == "STARTING" || "$Z_STATE" == "STOPPING" ]]; then
    echo "Stopping system routing before removing Zeptun…"
    cmd_system_route_stop >/dev/null 2>&1 || true
  fi

  local managed_zbin
  managed_zbin="$(readlink -f "$BIN_DIR/zeptun" 2>/dev/null || echo "$BIN_DIR/zeptun")"
  if [[ -f "$target" ]]; then
    if [[ "$target" == "$managed_zbin" ]]; then
      rm -f "$BIN_DIR/zeptun" "$BIN_DIR/zeptun.new"
      rmdir "$BIN_DIR" 2>/dev/null || true
      echo "Removed managed Zeptun binary from $BIN_DIR"
    else
      if ! rm -f "$target" "${target}.new" 2>/dev/null; then
        echo "Error: failed to remove '$target' (permission denied?)." >&2
        return 1
      fi
      echo "Removed Zeptun binary ($target)"
    fi
  elif [[ -f "$BIN_DIR/zeptun" ]]; then
    rm -f "$BIN_DIR/zeptun" "$BIN_DIR/zeptun.new"
    rmdir "$BIN_DIR" 2>/dev/null || true
    echo "Removed managed Zeptun binary from $BIN_DIR"
  else
    echo "No Zeptun binary found at $target."
  fi

  if [[ -n "$ZEPTUN_BIN" && "$(readlink -f "$ZEPTUN_BIN" 2>/dev/null || echo "$ZEPTUN_BIN")" == "$target" ]]; then
    ZEPTUN_BIN=""
    save_config
  fi
  rm -f "$RUN_DIR/zeptun.cache" 2>/dev/null || true
}

cmd_update_cores() {
  local updated=0 failed=0
  local zbin="$BIN_DIR/zeptun" abin="$BIN_DIR/aether"

  if [[ -f "$zbin" ]]; then
    local zver
    zver=$(get_zeptun_version "$zbin")
    if is_version_older "$zver" "$ZEPTUN_VERSION"; then
      echo "Upgrading managed Zeptun from $zver to $ZEPTUN_VERSION…"
      if cmd_zeptun_install; then
        updated=1
      else
        failed=1
      fi
    else
      echo "Managed Zeptun is up to date ($zver)."
    fi
  fi

  if [[ -f "$abin" ]]; then
    local aver
    aver=$(get_binary_version "$abin")
    if is_version_older "$aver" "$AETHER_CORE_VERSION"; then
      echo "Upgrading managed Aether core from $aver to $AETHER_CORE_VERSION…"
      if cmd_install; then
        updated=1
      else
        failed=1
      fi
    else
      echo "Managed Aether core is up to date ($aver)."
    fi
  fi

  if (( failed != 0 )); then
    return 1
  fi

  if (( updated == 0 )); then
    echo "All managed cores are up to date."
  fi
}
