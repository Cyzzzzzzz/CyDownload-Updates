#!/usr/bin/env sh
set -eu

OPT_TOOLS_DIR="${CYD_OPT_TOOLS_DIR:-/opt/cydownload/tools}"
CFG_TOOLS_DIR="${CYD_CONFIG_TOOLS_DIR:-/config/tools}"

read_manifest_ver() {
  file="$1"
  key="$2"
  [ -f "$file" ] || return 0
  tr '\r\n' '  ' < "$file" \
    | sed -n "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"\([^\"]*\)\".*/\1/p"
}

strip_leading_zeros() {
  val=$(printf '%s' "$1" | sed 's/[^0-9].*$//; s/^0*\([0-9]\)/\1/')
  printf '%s' "${val:-0}"
}

# Returns 0 if version $1 is strictly greater than version $2, else 1.
ver_gt() {
  a="${1#v}"
  a="${a#V}"
  b="${2#v}"
  b="${b#V}"
  [ -n "$a" ] || return 1
  [ -n "$b" ] || return 0

  a_pre=""
  case "$a" in *-*) a_pre="${a#*-}" ;; esac
  b_pre=""
  case "$b" in *-*) b_pre="${b#*-}" ;; esac
  a_core="${a%%-*}"
  a_core="${a_core%%+*}"
  b_core="${b%%-*}"
  b_core="${b_core%%+*}"

  while [ -n "$a_core" ] || [ -n "$b_core" ]; do
    case "$a_core" in
      *.*) a_seg="${a_core%%.*}"; a_core="${a_core#*.}" ;;
      *)   a_seg="$a_core"; a_core="" ;;
    esac
    case "$b_core" in
      *.*) b_seg="${b_core%%.*}"; b_core="${b_core#*.}" ;;
      *)   b_seg="$b_core"; b_core="" ;;
    esac
    a_num=$(strip_leading_zeros "$a_seg")
    b_num=$(strip_leading_zeros "$b_seg")
    if [ "$a_num" -gt "$b_num" ]; then
      return 0
    fi
    if [ "$a_num" -lt "$b_num" ]; then
      return 1
    fi
  done

  if [ -z "$a_pre" ] && [ -n "$b_pre" ]; then
    return 0
  fi
  return 1
}

sync_one_tool() {
  bin="$1"
  opt_manifest="$OPT_TOOLS_DIR/manifest.json"
  cfg_manifest="$CFG_TOOLS_DIR/manifest.json"
  builtin_ver=$(read_manifest_ver "$opt_manifest" "$bin")
  cur_ver=$(read_manifest_ver "$cfg_manifest" "$bin")
  eff_ver="$cur_ver"

  if [ -f "$OPT_TOOLS_DIR/$bin" ]; then
    if [ ! -f "$CFG_TOOLS_DIR/$bin" ] || ver_gt "$builtin_ver" "$cur_ver"; then
      cp -L "$OPT_TOOLS_DIR/$bin" "$CFG_TOOLS_DIR/$bin.tmp"
      chmod +x "$CFG_TOOLS_DIR/$bin.tmp"
      mv -f "$CFG_TOOLS_DIR/$bin.tmp" "$CFG_TOOLS_DIR/$bin"
      if [ -n "$builtin_ver" ]; then
        eff_ver="$builtin_ver"
      fi
    fi
  fi
  printf '%s' "$eff_ver"
}

sync_seeded_tools() {
  mkdir -p "$CFG_TOOLS_DIR"
  eff_ytdlp=$(sync_one_tool yt-dlp)
  eff_gallerydl=$(sync_one_tool gallery-dl)
  eff_deno=$(sync_one_tool deno)

  if [ -n "$eff_ytdlp" ] || [ -n "$eff_gallerydl" ] || [ -n "$eff_deno" ]; then
    tmp_manifest="$CFG_TOOLS_DIR/.manifest.json.tmp"
    printf '{"yt-dlp":"%s","gallery-dl":"%s","deno":"%s"}\n' \
      "$eff_ytdlp" "$eff_gallerydl" "$eff_deno" > "$tmp_manifest"
    mv -f "$tmp_manifest" "$CFG_TOOLS_DIR/manifest.json"
  fi
}

if [ "${1:-}" = "--sync-tools-only" ]; then
  sync_seeded_tools
  exit 0
fi

PUID="${PUID:-1000}"
PGID="${PGID:-1000}"
UMASK="${UMASK:-002}"
CHOWN_DIRS="${CHOWN_DIRS:-false}"

umask "$UMASK"

if ! getent group cyd >/dev/null 2>&1; then
  groupadd -o -g "$PGID" cyd
fi
if ! id -u cyd >/dev/null 2>&1; then
  useradd -o -u "$PUID" -g "$PGID" -d /config -s /bin/sh -M cyd
fi

mkdir -p "$CFG_TOOLS_DIR" "${CYD_DOWNLOAD_DIR:-/data/downloads}"
sync_seeded_tools

chown -R "$PUID:$PGID" /config
if [ "$CHOWN_DIRS" = "true" ]; then
  chown -R "$PUID:$PGID" "${CYD_DOWNLOAD_DIR:-/data/downloads}"
fi

exec gosu "$PUID:$PGID" "$@"
