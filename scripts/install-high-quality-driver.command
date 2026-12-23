#!/bin/zsh
# 安装 HP136wHighQuality 高质量打印队列（1200dpi）：
#   - 从 third_party/splix 编译 rastertoqpdl，装到 CUPS filter 目录
#   - 用 scripts/HP136wHighQuality.ppd 创建 socket://<host>:9100 队列
#   - 把 hpduplex 的默认队列切到 HP136wHighQuality
set -e
trap 'echo; echo "安装失败（第 $LINENO 行）。"; read -r "?按 Enter 关闭窗口..."; exit 1' ZERR

cd "$(dirname "$0")/.." || exit 1
REPO_DIR="$PWD"
QUEUE_NAME="HP136wHighQuality"
PPD_PATH="$REPO_DIR/scripts/HP136wHighQuality.ppd"
SPLIX_DIR="$REPO_DIR/third_party/splix"

HOST="${HP136W_HOST:-}"
while [ $# -gt 0 ]; do
  case "$1" in
    --host)
      [ $# -ge 2 ] || { echo "--host 需要一个主机名或 IP"; exit 1; }
      HOST="$2"
      shift 2
      ;;
    --host=*)
      HOST="${1#--host=}"
      shift
      ;;
    -h|--help)
      echo "用法: $0 [--host 打印机主机名或 IP]"
      echo "默认从现有 136w CUPS 队列推导 Bonjour 主机名。"
      exit 0
      ;;
    *)
      echo "未知参数：$1"
      exit 1
      ;;
  esac
done

detect_host() {
  local line uri rest name
  line=$(lpstat -v 2>/dev/null | grep -iE 'dnssd://|ipps?://|socket://' | grep -iE '136w|131_133_135|HP040E3C87F240' | head -1 || true)
  [ -n "$line" ] || return 1
  uri=$(printf '%s\n' "$line" | sed -E 's/^.*((dnssd|ipps?|socket):\/\/.*)$/\1/')
  case "$uri" in
    dnssd://*)
      rest="${uri#dnssd://}"
      name="${rest%%%20*}"
      name="${name%%._*}"
      name="${name%% *}"
      [ -n "$name" ] || return 1
      if [[ "$name" == *.local ]]; then
        printf '%s\n' "$name"
      else
        printf '%s.local\n' "$name"
      fi
      ;;
    socket://*)
      rest="${uri#socket://}"
      printf '%s\n' "${rest%%:*}"
      ;;
    ipp://*|ipps://*)
      rest="${uri#*://}"
      rest="${rest%%/*}"
      rest="${rest##*@}"
      printf '%s\n' "${rest%:*}"
      ;;
    *) return 1 ;;
  esac
}

if [ -z "$HOST" ]; then
  HOST=$(detect_host || true)
fi
if [ -z "$HOST" ]; then
  HOST="HP040E3C87F240.local"
fi

if [ ! -f "$PPD_PATH" ]; then
  echo "找不到 PPD：$PPD_PATH"
  exit 1
fi
if [ ! -d "$SPLIX_DIR/src" ]; then
  echo "找不到 SpliX 源码：$SPLIX_DIR"
  exit 1
fi

echo "=== 安装 HP 136w 高质量打印队列 ==="
echo "打印机 : $HOST:9100"
echo "队列   : $QUEUE_NAME（SpliX QPDL v3，默认 1200dpi / A4）"
echo

if ! nc -z -G 3 "$HOST" 9100 >/dev/null 2>&1; then
  echo "无法连接 $HOST:9100。"
  echo "请确认打印机已开机并与 Mac 在同一网络，或运行："
  echo "  $0 --host <打印机 IP 或主机名>"
  exit 1
fi

BUILD_DIR=$(mktemp -d -t hp136w-splix) || exit 1
trap 'rm -rf "$BUILD_DIR"' EXIT
FILTER_BIN="$BUILD_DIR/rastertoqpdl"

echo "[1/5] 编译 SpliX rastertoqpdl..."
SDK=$(xcrun --show-sdk-path 2>/dev/null || true)
CXX_ARGS=(
  -O2 -Wno-deprecated-declarations
  -DDISABLE_JBIG -DTHREADS=2 -DCACHESIZE=30
  -I"$SPLIX_DIR/include"
)
if [ -n "$SDK" ]; then
  CXX_ARGS+=(-isysroot "$SDK")
fi
CXX_ARGS+=(
  "$SPLIX_DIR"/src/*.cpp
  -o "$FILTER_BIN"
  -lcups -lcupsimage -lpthread
)
if ! /usr/bin/clang++ "${CXX_ARGS[@]}"; then
  echo "SpliX 编译失败。"
  exit 1
fi

echo "[2/5] 安装过滤器到 /usr/libexec/cups/filter（需要管理员密码）..."
sudo install -d -m 755 /usr/libexec/cups/filter
sudo install -m 755 -o root -g wheel "$FILTER_BIN" /usr/libexec/cups/filter/rastertoqpdl
sudo killall -HUP cupsd 2>/dev/null || true
sleep 1

echo "[3/5] 创建 CUPS 队列 $QUEUE_NAME..."
sudo lpadmin -x "$QUEUE_NAME" 2>/dev/null || true
sudo lpadmin -p "$QUEUE_NAME" -E \
  -v "socket://${HOST}:9100" \
  -P "$PPD_PATH" \
  -D "HP 136w High Quality (1200dpi)" \
  -o printer-is-shared=false \
  -o PageSize=A4 \
  -o Resolution=1200dpi
sudo cupsenable "$QUEUE_NAME" 2>/dev/null || true
sudo cupsaccept "$QUEUE_NAME" 2>/dev/null || true
lpstat -p "$QUEUE_NAME"

echo "[4/5] 更新 hpduplex CLI..."
if [ -x /usr/local/bin/hpduplex ]; then
  if command -v swift >/dev/null 2>&1; then
    swift build -c release >/dev/null
    sudo install -m 755 -o root -g wheel "$REPO_DIR/.build/release/hpduplex" /usr/local/bin/hpduplex
    echo "已更新 /usr/local/bin/hpduplex。"
  else
    echo "未找到 swift，保留现有 /usr/local/bin/hpduplex。"
  fi
else
  echo "未发现 /usr/local/bin/hpduplex；安装虚拟打印机后会自动选用 $QUEUE_NAME。"
fi

echo "[5/5] 配置 hpduplex 默认队列..."
if [ -x /usr/local/bin/hpduplex ]; then
  /usr/local/bin/hpduplex config --set queue="$QUEUE_NAME" >/dev/null
  echo "hpduplex 默认队列已设为 $QUEUE_NAME。"
fi

echo
echo "=== 完成 ==="
echo "高质量队列：$QUEUE_NAME → socket://${HOST}:9100"
echo "虚拟打印机 HP136wManualDuplex 会自动使用这个队列。"
echo "直接单面打印时，在打印对话框里选 HP136wHighQuality 即可。"
echo "如需 600dpi（更快）：lp -d $QUEUE_NAME -o Resolution=600dpi 文件.pdf"
echo "默认使用打印机面板按键续打（翻面后按打印机开始键继续）。"
echo "如需在 Mac 上按 Enter/对话框确认："
echo "  /usr/local/bin/hpduplex config --set handoff=mac"
echo
read -r "?按 Enter 关闭窗口..."
