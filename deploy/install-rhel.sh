#!/usr/bin/env bash
# ==============================================================================
# LibreSpeed 校园网定制版 —— Rocky Linux / RHEL 系列一键部署脚本
#
# 适用系统：Rocky Linux 8/9/10、RHEL 8/9/10、AlmaLinux、CentOS Stream 等 RHEL 系发行版
#
# 在线一键部署（无需克隆整个仓库）：
#   curl -fsSL https://raw.githubusercontent.com/fangyuan2357/speedtest/master/deploy/install-rhel.sh -o install-rhel.sh
#   sudo bash install-rhel.sh
#
# 常用环境变量（均可选，执行前传入即可覆盖默认值）：
#   DEPLOY_DIR=/docker/librespeed          # 部署工作目录
#   SPEEDTEST_IMAGE=ghcr.io/fangyuan2357/speedtest:latest  # 镜像地址（可换 Docker Hub 或离线加载镜像名）
#   HTTP_PORT=80                           # 宿主机对外 HTTP 端口
#   COMPOSE_PROJECT_NAME=librespeed        # Compose 项目名
#   ENABLE_STATS=false                     # 是否启用 /results/stats.php 统计页
#   MASK_RECENT_IPS=false                  # 是否在首页最近测速表中对客户端 IP 脱敏
#   INSTALL_DOCKER=false                   # 若本机未装 Docker，设为 true 自动通过 dnf 安装 Docker CE
#   DOCKER_REPO_URL=https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo
#   SKIP_FIREWALL=false                    # 设为 true 跳过 firewalld 放行
#   OFFLINE_DIR=""                         # 离线交付包目录（包含 docker-compose.yaml / telemetry_postgresql.sql / site-config.json）
#   GITHUB_RAW_BASE=https://raw.githubusercontent.com/fangyuan2357/speedtest/master
# ==============================================================================

set -euo pipefail

DEPLOY_DIR="${DEPLOY_DIR:-/docker/librespeed}"
SPEEDTEST_IMAGE="${SPEEDTEST_IMAGE:-ghcr.io/fangyuan2357/speedtest:latest}"
HTTP_PORT="${HTTP_PORT:-80}"
COMPOSE_PROJECT_NAME="${COMPOSE_PROJECT_NAME:-librespeed}"
ENABLE_STATS="${ENABLE_STATS:-false}"
MASK_RECENT_IPS="${MASK_RECENT_IPS:-false}"
REDACT_IP_ADDRESSES="${REDACT_IP_ADDRESSES:-false}"
INSTALL_DOCKER="${INSTALL_DOCKER:-false}"
DOCKER_REPO_URL="${DOCKER_REPO_URL:-https://mirrors.aliyun.com/docker-ce/linux/centos/docker-ce.repo}"
SKIP_FIREWALL="${SKIP_FIREWALL:-false}"
OFFLINE_DIR="${OFFLINE_DIR:-}"
GITHUB_RAW_BASE="${GITHUB_RAW_BASE:-https://raw.githubusercontent.com/fangyuan2357/speedtest/master}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "${SCRIPT_DIR}")"

log()  { printf '[LibreSpeed] %s\n' "$*"; }
warn() { printf '[LibreSpeed][WARN] %s\n' "$*" >&2; }
die()  { printf '[LibreSpeed][ERROR] %s\n' "$*" >&2; exit 1; }

gen_password() {
  if command -v openssl >/dev/null 2>&1; then
    openssl rand -base64 24 | tr -dc 'A-Za-z0-9' | head -c 24
  else
    LC_ALL=C tr -dc 'A-Za-z0-9' </dev/urandom | head -c 24
  fi
}

# 按优先级获取文件：离线目录 -> 本地仓库 -> GitHub Raw
fetch_file() {
  local offline_rel="$1"
  local repo_rel="$2"
  local dest="$3"

  if [ -n "$OFFLINE_DIR" ] && [ -f "${OFFLINE_DIR}/${offline_rel}" ]; then
    cp -f "${OFFLINE_DIR}/${offline_rel}" "$dest"
    log "已从离线目录复制: ${offline_rel}"
    return 0
  fi

  if [ -n "$REPO_ROOT" ] && [ -f "${REPO_ROOT}/${repo_rel}" ]; then
    cp -f "${REPO_ROOT}/${repo_rel}" "$dest"
    log "已从本地仓库复制: ${repo_rel}"
    return 0
  fi

  command -v curl >/dev/null 2>&1 || die "缺少 curl，无法在线下载 ${repo_rel}，请先安装 curl 或指定 OFFLINE_DIR"
  log "正在从 GitHub 下载: ${repo_rel}"
  curl -fsSL "${GITHUB_RAW_BASE}/${repo_rel}" -o "$dest" \
    || die "下载失败：${GITHUB_RAW_BASE}/${repo_rel}（如处于内网环境，请使用 OFFLINE_DIR 或克隆仓库后运行）"
}

install_docker_rhel() {
  local pkg_mgr="dnf"
  command -v dnf >/dev/null 2>&1 || pkg_mgr="yum"

  log "正在通过 ${pkg_mgr} 安装 Docker CE 与 Docker Compose 插件..."
  "${pkg_mgr}" install -y dnf-plugins-core curl >/dev/null 2>&1 || "${pkg_mgr}" install -y yum-utils curl
  if "${pkg_mgr}" config-manager --help >/dev/null 2>&1; then
    "${pkg_mgr}" config-manager --add-repo "${DOCKER_REPO_URL}" 2>/dev/null \
      || "${pkg_mgr}" config-manager addrepo --from-repofile="${DOCKER_REPO_URL}"
  else
    curl -fsSL "${DOCKER_REPO_URL}" -o /etc/yum.repos.d/docker-ce.repo
  fi
  "${pkg_mgr}" install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
}

# ---- [1/6] 权限与系统校验 ----
log "[1/6] 检查运行权限与操作系统..."
if [ "$(id -u)" -ne 0 ]; then
  die "请使用 root 或 sudo 运行本脚本，例如：sudo bash $0"
fi

if [ -f /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  log "检测到系统：${PRETTY_NAME:-unknown}"
  case " ${ID:-} ${ID_LIKE:-} " in
    *" rocky "*|*" rhel "*|*" centos "*|*" almalinux "*|*" fedora "*|*" ol "*|*" anolis "*|*" openEuler "*)
      ;;
    *)
      warn "当前系统不是标准 RHEL/Rocky 发行版，建议使用仓库内的 deploy/ansible/ 跨系统部署方案"
      ;;
  esac
fi

if ! [[ "${HTTP_PORT}" =~ ^[0-9]+$ ]] || [ "${HTTP_PORT}" -lt 1 ] || [ "${HTTP_PORT}" -gt 65535 ]; then
  die "HTTP_PORT 无效：${HTTP_PORT}（应为 1-65535）"
fi

# ---- [2/6] Docker 与 Compose 检查 ----
log "[2/6] 检查 Docker 与 Docker Compose 插件..."
if ! command -v docker >/dev/null 2>&1 || ! docker compose version >/dev/null 2>&1; then
  if [ "${INSTALL_DOCKER}" = "true" ]; then
    install_docker_rhel
  else
    die "未检测到 Docker 或 docker compose 插件。请先安装 Docker，或执行：sudo INSTALL_DOCKER=true bash $0"
  fi
fi

if ! systemctl is-active --quiet docker 2>/dev/null; then
  systemctl enable --now docker 2>/dev/null || true
fi
docker info >/dev/null 2>&1 || die "Docker 守护进程未正常运行，请检查 systemctl status docker"

# ---- [3/6] 准备工作目录与配置文件 ----
log "[3/6] 准备部署目录：${DEPLOY_DIR}"
mkdir -p "${DEPLOY_DIR}/site"

fetch_file "docker-compose.yaml" "deploy/docker-compose.yaml" "${DEPLOY_DIR}/docker-compose.yaml"

if [ ! -f "${DEPLOY_DIR}/telemetry_postgresql.sql" ]; then
  fetch_file "telemetry_postgresql.sql" "results/telemetry_postgresql.sql" "${DEPLOY_DIR}/telemetry_postgresql.sql"
else
  log "保留已有初始化 SQL：${DEPLOY_DIR}/telemetry_postgresql.sql"
fi

if [ ! -f "${DEPLOY_DIR}/site/site-config.json" ]; then
  fetch_file "site-config.json" "docker/default-site/site-config.json" "${DEPLOY_DIR}/site/site-config.json"
else
  log "保留已有站点配置：${DEPLOY_DIR}/site/site-config.json"
fi

# ---- [4/6] 生成 .env（幂等，已有则保留） ----
log "[4/6] 检查环境变量文件：${DEPLOY_DIR}/.env"
if [ ! -f "${DEPLOY_DIR}/.env" ]; then
  PG_PASS="$(gen_password)"
  ST_PASS="$(gen_password)"
  cat > "${DEPLOY_DIR}/.env" <<EOF
POSTGRES_PASSWORD=${PG_PASS}
SPEEDTEST_PASSWORD=${ST_PASS}
SPEEDTEST_IMAGE=${SPEEDTEST_IMAGE}
COMPOSE_PROJECT_NAME=${COMPOSE_PROJECT_NAME}
HTTP_PORT=${HTTP_PORT}
ENABLE_STATS=${ENABLE_STATS}
MASK_RECENT_IPS=${MASK_RECENT_IPS}
REDACT_IP_ADDRESSES=${REDACT_IP_ADDRESSES}
PG_INIT_SQL=./telemetry_postgresql.sql
SITE_DIR=./site
EOF
  chmod 600 "${DEPLOY_DIR}/.env"
  log "已生成 ${DEPLOY_DIR}/.env（权限 600，已自动生成随机强密码）"
else
  chmod 600 "${DEPLOY_DIR}/.env"
  log "保留已有 ${DEPLOY_DIR}/.env（如需修改密码或镜像，请直接编辑该文件）"
fi

# ---- [5/6] 配置 firewalld ----
log "[5/6] 配置 firewalld 防火墙..."
if [ "${SKIP_FIREWALL}" = "true" ]; then
  log "已按 SKIP_FIREWALL=true 跳过防火墙配置"
elif command -v firewall-cmd >/dev/null 2>&1 && systemctl is-active --quiet firewalld; then
  if [ "${HTTP_PORT}" = "80" ]; then
    firewall-cmd --permanent --add-service=http >/dev/null
  else
    firewall-cmd --permanent --add-port="${HTTP_PORT}/tcp" >/dev/null
  fi
  firewall-cmd --reload >/dev/null
  log "已在 firewalld 放行端口 ${HTTP_PORT}/tcp"
else
  log "未检测到运行中的 firewalld，跳过防火墙配置"
fi

# ---- [6/6] 启动服务与健康验证 ----
log "[6/6] 启动 Docker Compose 服务并验证..."
cd "${DEPLOY_DIR}"
docker compose up -d

READY=0
for _ in $(seq 1 30); do
  if curl -fsS "http://127.0.0.1:${HTTP_PORT}/site-config.php?action=config" 2>/dev/null | grep -q '"ok":true'; then
    READY=1
    break
  fi
  sleep 1
done

if [ "${READY}" -ne 1 ]; then
  warn "服务在 30 秒内未返回预期响应，请检查容器日志："
  docker compose ps || true
  docker compose logs --tail=50 speedtest || true
  exit 1
fi

cat <<EOF

====================================================================
 LibreSpeed 部署完成并已通过健康检查！
====================================================================
 访问地址：http://<服务器IP>$([ "${HTTP_PORT}" = "80" ] && echo "" || echo ":${HTTP_PORT}")/
 工作目录：${DEPLOY_DIR}
 站点配置：${DEPLOY_DIR}/site/site-config.json
 环境配置：${DEPLOY_DIR}/.env（权限 600）

 后续定制学校品牌：
   1. 编辑 ${DEPLOY_DIR}/site/site-config.json（校名、标题、页脚、网段、节点）
   2. 将校徽放入 ${DEPLOY_DIR}/site/（例如 logo.png / icon.png）
   3. 重启测速容器生效（无需重建镜像）：
      cd ${DEPLOY_DIR} && sudo docker compose restart speedtest

 常用排障命令：
   sudo docker compose -f ${DEPLOY_DIR}/docker-compose.yaml ps
   sudo docker compose -f ${DEPLOY_DIR}/docker-compose.yaml logs speedtest | grep '\[site\]'
   curl -s http://127.0.0.1:${HTTP_PORT}/site-config.php?action=config
====================================================================
EOF
