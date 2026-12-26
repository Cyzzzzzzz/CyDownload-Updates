#!/usr/bin/env bash
set -euo pipefail

# CyDownload NAS / Linux 一键安装与更新脚本 [P1-20]
# 同步发布至公开二进制仓：https://github.com/Cyzzzzzzz/CyDownload-Updates
# 用法示例：
#   curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash
#   curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --update
#   curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --with-companion
#   curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --native --proxy http://127.0.0.1:7890

ACTION="install"
NATIVE_MODE="false"
WITH_COMPANION="false"
PROXY_URL=""
INSTALL_DIR=""
CHANNEL="stable"
IMAGE_REF="ghcr.io/cyzzzzzzz/cydownload:stable"
UPDATES_REPO="https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download"

usage() {
  cat <<'EOF'
CyDownload NAS / Linux 安装与更新脚本

选项：
  --install           首次安装并启动服务（默认）
  --update            更新已有实例并保留配置与数据
  --native            Linux / LXC / 软路由原生 systemd 模式（无需 Docker）
  --with-companion    启用内网 Watchtower 伴侣更新器，支持在 Web UI 一键更新容器
  --proxy <url>       下载清单与安装包时使用代理（如 http://127.0.0.1:7890）
  --dir <path>        自定义部署目录
  --channel <name>    原生模式更新通道：stable（默认）或 beta
  -h, --help          显示帮助信息
EOF
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --install) ACTION="install" ;;
    --update) ACTION="update" ;;
    --native) NATIVE_MODE="true" ;;
    --with-companion) WITH_COMPANION="true" ;;
    --proxy)
      shift
      [ "$#" -gt 0 ] || { echo "错误：--proxy 缺少代理地址参数" >&2; exit 1; }
      PROXY_URL="$1"
      ;;
    --dir)
      shift
      [ "$#" -gt 0 ] || { echo "错误：--dir 缺少目录参数" >&2; exit 1; }
      INSTALL_DIR="$1"
      ;;
    --channel)
      shift
      [ "$#" -gt 0 ] || { echo "错误：--channel 缺少通道参数" >&2; exit 1; }
      CHANNEL="$1"
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "未知参数：$1" >&2
      usage >&2
      exit 1
      ;;
  esac
  shift
done

if [ -n "$PROXY_URL" ]; then
  export HTTP_PROXY="$PROXY_URL"
  export HTTPS_PROXY="$PROXY_URL"
  export http_proxy="$PROXY_URL"
  export https_proxy="$PROXY_URL"
fi

detect_arch() {
  case "$(uname -m)" in
    x86_64|amd64) echo "amd64" ;;
    aarch64|arm64) echo "arm64" ;;
    *)
      echo "不支持的 CPU 架构：$(uname -m)（仅支持 amd64 / arm64）" >&2
      exit 1
      ;;
  esac
}

curl_fetch() {
  if [ -n "$PROXY_URL" ]; then
    curl -fsSL --retry 3 -x "$PROXY_URL" "$@"
  else
    curl -fsSL --retry 3 "$@"
  fi
}

generate_token() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -hex 24
  elif [ -r /dev/urandom ]; then
    od -An -N24 -tx1 /dev/urandom | tr -d ' \n'
  else
    date +%s%N | sha256sum | cut -c1-48
  fi
}

detect_nas_defaults() {
  NAS_KIND="linux"
  DEFAULT_DIR="/opt/cydownload"
  DEFAULT_CONFIG_DIR="./config"
  DEFAULT_DATA_VOL="./data"
  DEFAULT_PUID="1000"
  DEFAULT_PGID="1000"
  DEFAULT_UMASK="002"
  DEFAULT_NAME="家庭 NAS"

  if [ -f /etc/synoinfo.conf ] || [ -d /volume1/docker ]; then
    NAS_KIND="synology"
    DEFAULT_DIR="/volume1/docker/cydownload-compose"
    DEFAULT_CONFIG_DIR="/volume1/docker/cydownload"
    DEFAULT_DATA_VOL="/volume1/data"
    DEFAULT_PUID="1026"
    DEFAULT_PGID="100"
    DEFAULT_NAME="群晖 NAS"
  elif [ -f /etc/fnos-release ] || [ -d /vol1/1000/docker ]; then
    NAS_KIND="fnos"
    DEFAULT_DIR="/vol1/1000/docker/cydownload-compose"
    DEFAULT_CONFIG_DIR="/vol1/1000/docker/cydownload"
    DEFAULT_DATA_VOL="/vol1/1000/media"
    DEFAULT_PUID="1000"
    DEFAULT_PGID="1000"
    DEFAULT_NAME="飞牛 NAS"
  elif [ -f /etc/unraid-version ] || [ -d /mnt/user/appdata ]; then
    NAS_KIND="unraid"
    DEFAULT_DIR="/mnt/user/appdata/cydownload-compose"
    DEFAULT_CONFIG_DIR="/mnt/user/appdata/cydownload"
    DEFAULT_DATA_VOL="/mnt/user/data"
    DEFAULT_PUID="99"
    DEFAULT_PGID="100"
    DEFAULT_UMASK="000"
    DEFAULT_NAME="Unraid NAS"
  fi
}

resolve_compose_cmd() {
  if docker compose version >/dev/null 2>&1; then
    echo "docker compose"
  elif command -v docker-compose >/dev/null 2>&1; then
    echo "docker-compose"
  else
    echo "未检测到 docker compose，请先安装 Docker Compose v2 或改用 --native 模式。" >&2
    exit 1
  fi
}

write_compose_yaml() {
  local target="$1"
  cat > "$target" <<EOF
services:
  cydownload:
    image: ${IMAGE_REF}
    container_name: cydownload
    restart: unless-stopped
    stop_grace_period: 30s
    labels:
      - "com.centurylinklabs.watchtower.enable=true"
    environment:
      TZ: "\${TZ:-Asia/Shanghai}"
      PUID: "\${PUID:-${DEFAULT_PUID}}"
      PGID: "\${PGID:-${DEFAULT_PGID}}"
      UMASK: "\${UMASK:-${DEFAULT_UMASK}}"
      CHOWN_DIRS: "\${CHOWN_DIRS:-false}"
      CYD_MODE: nas
      CYD_INSTANCE_NAME: "\${CYD_INSTANCE_NAME:-${DEFAULT_NAME}}"
      CYD_DATA_DIR: /config
      CYD_DOWNLOAD_DIR: /data/downloads
      CYD_UPDATER_HOOK_URL: "\${CYD_UPDATER_HOOK_URL:-}"
      CYD_UPDATER_HOOK_TOKEN: "\${CYD_UPDATER_HOOK_TOKEN:-}"
    ports:
      - "\${CYD_HTTP_PORT:-8080}:8080"
      - "\${CYD_BT_PORT:-6881}:6881/tcp"
      - "\${CYD_BT_PORT:-6881}:6881/udp"
    volumes:
      - "\${CYD_CONFIG_DIR:-${DEFAULT_CONFIG_DIR}}:/config"
      - "\${CYD_DATA_VOLUME:-${DEFAULT_DATA_VOL}}:/data"

  cydownload-updater:
    image: containrrr/watchtower:latest
    container_name: cydownload-updater
    profiles: ["autoupdate"]
    restart: unless-stopped
    command: --http-api-update --label-enable --cleanup
    environment:
      TZ: "\${TZ:-Asia/Shanghai}"
      WATCHTOWER_HTTP_API_UPDATE: "true"
      WATCHTOWER_HTTP_API_TOKEN: "\${CYD_UPDATER_HOOK_TOKEN:?请先在 .env 中设置 CYD_UPDATER_HOOK_TOKEN}"
      WATCHTOWER_LABEL_ENABLE: "true"
      WATCHTOWER_NO_STARTUP_MESSAGE: "true"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
EOF
}

ensure_docker_env() {
  local env_file="$1"
  if [ ! -f "$env_file" ]; then
    local hook_url=""
    local hook_token=""
    if [ "$WITH_COMPANION" = "true" ]; then
      hook_url="http://cydownload-updater:8080/v1/update"
      hook_token="$(generate_token)"
    fi
    cat > "$env_file" <<EOF
TZ=Asia/Shanghai
PUID=${DEFAULT_PUID}
PGID=${DEFAULT_PGID}
UMASK=${DEFAULT_UMASK}
CHOWN_DIRS=false
CYD_INSTANCE_NAME=${DEFAULT_NAME}
CYD_HTTP_PORT=8080
CYD_BT_PORT=6881
CYD_CONFIG_DIR=${DEFAULT_CONFIG_DIR}
CYD_DATA_VOLUME=${DEFAULT_DATA_VOL}
CYD_UPDATER_HOOK_URL=${hook_url}
CYD_UPDATER_HOOK_TOKEN=${hook_token}
EOF
    chmod 600 "$env_file"
    return
  fi

  if [ "$WITH_COMPANION" = "true" ]; then
    if ! grep -q '^CYD_UPDATER_HOOK_TOKEN=.\+' "$env_file"; then
      local tok
      tok="$(generate_token)"
      sed -i.bak '/^CYD_UPDATER_HOOK_URL=/d; /^CYD_UPDATER_HOOK_TOKEN=/d' "$env_file"
      rm -f "${env_file}.bak"
      printf 'CYD_UPDATER_HOOK_URL=http://cydownload-updater:8080/v1/update\n' >> "$env_file"
      printf 'CYD_UPDATER_HOOK_TOKEN=%s\n' "$tok" >> "$env_file"
      chmod 600 "$env_file"
    fi
  fi
}

run_docker_mode() {
  local arch compose_cmd work_dir
  arch="$(detect_arch)"
  detect_nas_defaults
  compose_cmd="$(resolve_compose_cmd)"
  work_dir="${INSTALL_DIR:-$DEFAULT_DIR}"
  mkdir -p "$work_dir"

  echo "[CyDownload] 检测到环境：${NAS_KIND} (${arch})，部署目录：${work_dir}"
  if [ ! -f "$work_dir/compose.yaml" ] || [ "$ACTION" = "install" ]; then
    write_compose_yaml "$work_dir/compose.yaml"
  fi
  ensure_docker_env "$work_dir/.env"

  local profile_args=()
  if [ "$WITH_COMPANION" = "true" ] || grep -q '^CYD_UPDATER_HOOK_TOKEN=.\+' "$work_dir/.env"; then
    profile_args=(--profile autoupdate)
  fi

  cd "$work_dir"
  echo "[CyDownload] 拉取最新镜像并启动服务..."
  $compose_cmd "${profile_args[@]}" pull
  $compose_cmd "${profile_args[@]}" up -d
  echo "[CyDownload] 完成！请在浏览器访问 http://<NAS_IP>:8080"
}

parse_native_artifact() {
  local manifest_file="$1"
  local platform_key="$2"
  if command -v python3 >/dev/null 2>&1; then
    python3 - "$manifest_file" "$platform_key" <<'PY'
import json, sys
with open(sys.argv[1], "r", encoding="utf-8") as f:
    data = json.load(f)
art = (data.get("artifacts") or {}).get(sys.argv[2]) or {}
url = str(art.get("url") or "").strip()
sha = str(art.get("sha256") or "").strip().lower()
ver = str(data.get("version") or "").strip()
if not url or not sha:
    sys.exit(1)
print(f"{ver}\t{url}\t{sha}")
PY
    return
  fi

  local ver block url sha
  ver=$(tr '\r\n' '  ' < "$manifest_file" \
    | sed -n 's/.*"version"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  block=$(tr '\r\n' '  ' < "$manifest_file" \
    | sed -n "s/.*\"${platform_key}\"[[:space:]]*:[[:space:]]*{\([^}]*\)}.*/\1/p")
  url=$(printf '%s' "$block" | sed -n 's/.*"url"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  sha=$(printf '%s' "$block" | sed -n 's/.*"sha256"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p')
  if [ -z "$url" ] || [ -z "$sha" ]; then
    return 1
  fi
  printf '%s\t%s\t%s\n' "$ver" "$url" "$sha"
}

run_native_mode() {
  local arch platform_key manifest_url tmp_dir
  arch="$(detect_arch)"
  platform_key="linux-${arch}-daemon"
  if [ -n "${CYD_UPDATE_MANIFEST_URL:-}" ]; then
    manifest_url="$CYD_UPDATE_MANIFEST_URL"
  elif [ "$CHANNEL" = "beta" ]; then
    manifest_url="${UPDATES_REPO}/beta.json"
  else
    manifest_url="${UPDATES_REPO}/latest.json"
  fi

  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "${tmp_dir:-}"' EXIT

  echo "[CyDownload] 原生模式 (${platform_key})：获取更新清单 ${manifest_url}"
  curl_fetch "$manifest_url" -o "$tmp_dir/manifest.json"

  local parsed ver art_url art_sha
  if ! parsed="$(parse_native_artifact "$tmp_dir/manifest.json" "$platform_key")"; then
    echo "错误：清单中未找到适配 ${platform_key} 的安装包信息。" >&2
    exit 1
  fi
  IFS=$'\t' read -r ver art_url art_sha <<< "$parsed"

  echo "[CyDownload] 下载 ${ver} (${art_url})..."
  curl_fetch "$art_url" -o "$tmp_dir/package.tar.gz"
  printf '%s  %s\n' "$art_sha" "$tmp_dir/package.tar.gz" | sha256sum -c -

  mkdir -p "$tmp_dir/extract"
  tar -xzf "$tmp_dir/package.tar.gz" -C "$tmp_dir/extract"
  local bin_src
  bin_src="$(find "$tmp_dir/extract" -maxdepth 2 -type f -name cydownload | head -n 1)"
  if [ -z "$bin_src" ]; then
    echo "错误：压缩包内未找到 cydownload 可执行文件。" >&2
    exit 1
  fi

  local data_dir="${INSTALL_DIR:-/var/lib/cydownload}"
  mkdir -p "$data_dir" "${data_dir}/downloads"
  install -m 0755 "$bin_src" /usr/local/bin/cydownload.new
  mv -f /usr/local/bin/cydownload.new /usr/local/bin/cydownload

  if [ ! -f /etc/systemd/system/cydownload.service ]; then
    cat > /etc/systemd/system/cydownload.service <<EOF
[Unit]
Description=CyDownload Self-Hosted Download Manager
After=network-online.target
Wants=network-online.target

[Service]
Type=simple
ExecStart=/usr/local/bin/cydownload
Environment=CYD_MODE=nas
Environment=CYD_DATA_DIR=${data_dir}
Environment=CYD_DOWNLOAD_DIR=${data_dir}/downloads
Environment=CYD_LISTEN_ADDR=0.0.0.0:8080
TimeoutStopSec=30
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
  fi

  if command -v systemctl >/dev/null 2>&1; then
    systemctl daemon-reload
    if [ "$ACTION" = "update" ]; then
      systemctl restart cydownload
    else
      systemctl enable --now cydownload
    fi
    echo "[CyDownload] 原生服务已就绪（${ver}）：systemctl status cydownload"
  else
    echo "[CyDownload] 已安装至 /usr/local/bin/cydownload（${ver}），当前环境未检测到 systemd。"
  fi
}

if [ "$NATIVE_MODE" = "true" ]; then
  run_native_mode
else
  run_docker_mode
fi
