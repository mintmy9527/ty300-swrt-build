#!/usr/bin/env bash
set -euo pipefail

# Build script for SCTY TY-300 SWRT firmware (x86_64 Linux host / container)
# Usage: ./docker/build_ty300.sh [--allow-todo-dryrun]

ALLOW_DRYRUN="${1:-}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
SRC_DIR="${SRC_DIR:-/workspace/asuswrt-bcm}"
BRANCH="${SWRT_BRANCH:-master}"

if [ "$(uname -m)" != "x86_64" ]; then
  echo "[ERROR] Broadcom HND 5.02axhnd prebuilt toolchains require x86_64 Linux."
  echo "        Current arch: $(uname -m). Run inside Docker (--platform=linux/amd64) or GitHub Actions."
  exit 1
fi

if grep -rn "TODO_FROM_DUMP" "$ROOT_DIR/patches/" >/dev/null 2>&1; then
  echo "[WARN] Unresolved TODO_FROM_DUMP placeholders detected in patches/:"
  grep -rn "TODO_FROM_DUMP" "$ROOT_DIR/patches/" || true
  if [ "$ALLOW_DRYRUN" != "--allow-todo-dryrun" ]; then
    echo "[ABORT] Refusing to build a flashable image with unresolved hardware placeholders."
    echo "        Run scripts/backfill_from_dump.py first, or pass --allow-todo-dryrun for compile-only testing."
    exit 2
  fi
fi

if [ ! -d "$SRC_DIR/.git" ]; then
  echo "[1/5] Cloning SWRT-dev/asuswrt-bcm (branch: $BRANCH)..."
  git clone --depth=1 -b "$BRANCH" https://github.com/SWRT-dev/asuswrt-bcm.git "$SRC_DIR"
fi

echo "[2/5] Pre-flight check: verifying BCM43217 support in Broadcom impl69 wl prebuilt binaries..."
WL_DIR="$SRC_DIR/release/src-rt-5.02axhnd.675x/bcmdrivers/broadcom/net/wl/impl69"
if [ -d "$WL_DIR" ]; then
  if strings $(find "$WL_DIR" -name 'wl*.o' -o -name 'wl*.ko' 2>/dev/null) 2>/dev/null | grep -qiE '43217|43a9|a8db'; then
    echo "[OK] Found BCM43217 reference in impl69 wl binaries."
  else
    echo "[CRITICAL] BCM43217 (43217/43a9/a8db) NOT detected in SWRT impl69 prebuilt wl blobs!"
    echo "           2.4G Wi-Fi will NOT work unless wl.ko is sourced from stock TY-300 V1.0.1 or Archer AX10 v1 GPL."
    if [ "$ALLOW_DRYRUN" != "--allow-todo-dryrun" ]; then
      exit 3
    fi
  fi
fi

echo "[3/5] Creating router-sysdep.ty300 and applying TY-300 patches..."
cd "$SRC_DIR"
if [ ! -e "release/src-rt-5.02axhnd.675x/router-sysdep.ty300" ] && [ -d "release/src-rt-5.02axhnd.675x/router-sysdep.rt-ax58u" ]; then
  cp -a "release/src-rt-5.02axhnd.675x/router-sysdep.rt-ax58u" "release/src-rt-5.02axhnd.675x/router-sysdep.ty300"
  echo "  -> initialized router-sysdep.ty300 from router-sysdep.rt-ax58u"
fi
if [ ! -e "release/src-rt-5.02axhnd.675x/targets/96750GW/96750GW.TY300" ] && [ -f "release/src-rt-5.02axhnd.675x/targets/96750GW/96750GW.RT-AX58U" ]; then
  cp -a "release/src-rt-5.02axhnd.675x/targets/96750GW/96750GW.RT-AX58U" "release/src-rt-5.02axhnd.675x/targets/96750GW/96750GW.TY300"
  sed -i 's/^BRCM_BOARD_ID=.*/BRCM_BOARD_ID="96750REF4"/' "release/src-rt-5.02axhnd.675x/targets/96750GW/96750GW.TY300"
  echo "  -> initialized targets/96750GW/96750GW.TY300 (BRCM_BOARD_ID=96750REF4)"
fi
for d in $(find release/src-rt-5.02axhnd.675x release/src \( -type d -o -type l \) -name 'RT-AX58U' 2>/dev/null); do
  dst="$(dirname "$d")/TY300"
  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
    cp -a "$d" "$dst"
    echo "  -> cloned model path $dst from $d"
  fi
done
# Also clone lowercase rt-ax58u / rtax58u asset files (e.g. lltd.arm/icon.rtax58u.ico -> icon.ty300.ico)
for f in $(find release/src/router/lltd.arm release/src/router/www/images -maxdepth 3 \( -name '*rt-ax58u*' -o -name '*RT-AX58U*' -o -name '*rtax58u*' -o -name '*RTAX58U*' \) 2>/dev/null); do
  dst="$(echo "$f" | sed 's/rt-ax58u/ty300/g; s/RT-AX58U/TY300/g; s/rtax58u/ty300/g; s/RTAX58U/TY300/g')"
  if [ ! -e "$dst" ] && [ ! -L "$dst" ]; then
    cp -a "$f" "$dst"
    echo "  -> cloned asset $dst from $f"
  fi
done
for p in "$ROOT_DIR/patches/"*.patch; do
  echo "  -> applying $(basename "$p")"
  git apply --check "$p" && git apply "$p" || { echo "  [ERROR] Patch $(basename "$p") failed to apply"; exit 4; }
done

echo "[4/5] Injecting TY-300 RF calibration (.nvm) & appending TUN/TPROXY/PBR kernel config fragment..."
if [ -d "$ROOT_DIR/overlay/etc/wlan" ]; then
  mkdir -p "$SRC_DIR/release/src-rt-5.02axhnd.675x/targets/96750GW/fs.src/etc/wlan"
  cp -av "$ROOT_DIR/overlay/etc/wlan/"*.nvm "$ROOT_DIR/overlay/etc/wlan/nvram_params" \
    "$SRC_DIR/release/src-rt-5.02axhnd.675x/targets/96750GW/fs.src/etc/wlan/" 2>/dev/null || true
fi
KCFG=$(find "$SRC_DIR/release/src-rt-5.02axhnd.675x/targets" -path "*96750GW*config*" -type f 2>/dev/null | head -n 1 || true)
if [ -n "$KCFG" ]; then
  cat "$ROOT_DIR/patches/05-kernel-netfilter-tproxy-tun.config.fragment" >> "$KCFG"
  echo "  -> appended to $KCFG"
fi

echo "[5/5] Ready to build TY300 in release/src-rt-5.02axhnd.675x"
echo "      Run: cd $SRC_DIR/release/src-rt-5.02axhnd.675x && make TY300"
