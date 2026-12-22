#!/usr/bin/env bash
# ============================================================
# AstrBot Docker 一键部署脚本 (Debian / NAS 环境)
# 作用: 只拉取官方 compose.yml 并启动容器, 无需 git clone 整个仓库
# 用法: sudo bash astrbot_deploy.sh [选项]
#   --dir <路径>    部署目录, 默认 /srv/docker/astrbot
#   --mirror        使用 DaoCloud 镜像加速地址拉取镜像 (国内网络)
#   --no-start      只准备文件, 不启动容器
# ============================================================
set -euo pipefail

BASE_DIR="/srv/docker/astrbot"
USE_MIRROR=0
NO_START=0
COMPOSE_URL="https://raw.githubusercontent.com/AstrBotDevs/AstrBot/master/compose.yml"
MIRROR_PREFIX="m.daocloud.io/docker.io"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dir)      BASE_DIR="${2:?--dir 需要参数}"; shift 2 ;;
    --mirror)   USE_MIRROR=1; shift ;;
    --no-start) NO_START=1; shift ;;
    -h|--help)  sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "未知参数: $1"; exit 1 ;;
  esac
done

log()  { printf '\033[36m[INFO]\033[0m %s\n' "$*"; }
warn() { printf '\033[33m[WARN]\033[0m %s\n' "$*"; }
die()  { printf '\033[31m[ERR ]\033[0m %s\n' "$*" >&2; exit 1; }

# ---------- 0. 环境检查 ----------
[[ $EUID -eq 0 ]] || die "请用 root 或 sudo 运行: sudo bash $0"
command -v docker >/dev/null 2>&1 || die "未检测到 docker, 请先安装 Docker 引擎"
docker compose version >/dev/null 2>&1 || die "未检测到 docker compose v2 插件 (Debian: apt install docker-compose-plugin)"

log "Docker: $(docker --version)"
log "Compose: $(docker compose version --short)"
log "系统: $(. /etc/os-release && echo "$PRETTY_NAME")"

# ---------- 1. 端口冲突检查 ----------
for p in 6185 6199; do
  if ss -tlnp 2>/dev/null | grep -qE "[:.]$p[[:space:]]"; then
    warn "端口 $p 已被占用, 容器将启动失败。占用详情:"
    ss -tlnp | grep -E "[:.]$p[[:space:]]"
  fi
done

# ---------- 2. 创建部署目录 ----------
mkdir -p "$BASE_DIR/data"
cd "$BASE_DIR"
log "部署目录: $BASE_DIR"

# ---------- 3. 获取 compose.yml (带国内回退) ----------
if [[ -f compose.yml ]]; then
  cp -n compose.yml "compose.yml.bak.$(date +%Y%m%d%H%M%S)"
  log "已备份既有 compose.yml"
fi

log "下载官方 compose.yml ..."
if ! curl -fsSL --connect-timeout 15 -o compose.yml "$COMPOSE_URL"; then
  warn "raw.githubusercontent.com 直连失败, 尝试 ghfast 镜像回退"
  curl -fsSL --connect-timeout 20 -o compose.yml \
    "https://ghfast.top/raw.githubusercontent.com/AstrBotDevs/AstrBot/master/compose.yml" \
    || die "compose.yml 下载失败, 请检查网络/代理后重试"
fi
grep -q "image:" compose.yml || die "下载的 compose.yml 内容异常, 已中止 (文件: $BASE_DIR/compose.yml)"

# ---------- 4. 可选: 镜像加速 ----------
if [[ $USE_MIRROR -eq 1 ]]; then
  sed -i -E "s#(image:[[:space:]]*)(docker\.io/)?(soulter/)#\1${MIRROR_PREFIX}/\3#" compose.yml
  log "已改写为加速镜像地址:"
  grep "image:" compose.yml
fi

# ---------- 5. 启动 ----------
[[ $NO_START -eq 1 ]] && { log "--no-start 已指定, 跳过启动。请手动执行: cd $BASE_DIR && docker compose up -d"; exit 0; }

log "拉取镜像并启动容器 (首次较慢, 请耐心) ..."
docker compose up -d

# ---------- 6. 验证 ----------
sleep 5
echo
if docker ps --format '{{.Names}}\t{{.Status}}\t{{.Ports}}' | grep -q '^astrbot'; then
  log "容器已运行:"
  docker ps --filter name=astrbot --format '  名称: {{.Names}}\n  状态: {{.Status}}\n  端口: {{.Ports}}'
  echo
  log "===== 初始日志 (含 Dashboard 初始用户名/密码) ====="
  docker logs astrbot 2>&1 | tail -n 30
  echo
  log "管理面板: http://<NAS内网IP>:6185  (Docker 隔离网络, 不要用 localhost 访问)"
  log "查看实时日志: docker logs -f astrbot"
else
  die "容器未正常运行, 请执行: cd $BASE_DIR && docker compose logs --tail=50"
fi
