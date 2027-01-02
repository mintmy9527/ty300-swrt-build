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

echo "[4/5] Patching targets/buildFS for TY-300 overlay (RF .nvm + Clash + UI + <47MiB slimming) & appending kernel config..."
BUILDFS="$SRC_DIR/release/src-rt-5.02axhnd.675x/targets/buildFS"
if [ -f "$BUILDFS" ] && ! grep -q "TY300_OVERLAY_HOOK" "$BUILDFS"; then
  cat >> "$BUILDFS" << 'HOOK_EOF'

# === TY300_OVERLAY_HOOK ===
TY300_FS="$TARGETS_DIR/$ROOTFS"
if [ -d "/opt/ty300_overlay" ] && [ -d "$TY300_FS" ]; then
  echo "[TY300] Injecting TY-300 overlay (RF .nvm + mihomo + MetaCubeXD + Module_clash.asp) into $TY300_FS..."
  cp -af /opt/ty300_overlay/* "$TY300_FS/"
  ln -sf /usr/bin/mihomo "$TY300_FS/usr/bin/clash"
  echo "[TY300] Trimming unused non-TY300 USB/Samba/MediaSrv/Ookla/43684/ADSL/dict blobs to fit < 47 MiB..."
  rm -rf \
    "$TY300_FS/rom/etc/wlan/dhd/43684b0" \
    "$TY300_FS/rom/etc/wlan/dhd/43684c0" \
    "$TY300_FS/rom/etc/adsl1" \
    "$TY300_FS/usr/sbin/samba_multicall" \
    "$TY300_FS/usr/sbin/smbd" \
    "$TY300_FS/usr/sbin/nmbd" \
    "$TY300_FS/usr/sbin/smbpasswd" \
    "$TY300_FS/usr/lib/libsmbclient.so"* \
    "$TY300_FS/usr/sbin/ookla" \
    "$TY300_FS/usr/sbin/minidlna" \
    "$TY300_FS/usr/sbin/mt-daapd" \
    "$TY300_FS/usr/lib/libavcodec.so"* \
    "$TY300_FS/usr/lib/libavformat.so"* \
    "$TY300_FS/usr/lib/libavutil.so"* \
    "$TY300_FS/usr/sbin/fatfsck" \
    "$TY300_FS/usr/sbin/mkfatfs" \
    "$TY300_FS/usr/sbin/ntfsck" \
    "$TY300_FS/usr/sbin/mkntfs" \
    "$TY300_FS/usr/sbin/chkntfs" \
    "$TY300_FS/usr/sbin/hfsck" \
    "$TY300_FS/usr/sbin/mkhfs" \
    "$TY300_FS/usr/sbin/afpd" \
    "$TY300_FS/usr/sbin/cnid_dbd" \
    "$TY300_FS/usr/sbin/cnid_metad" \
    "$TY300_FS/usr/sbin/u2ec" \
    "$TY300_FS/usr/sbin/lpd" \
    "$TY300_FS/usr/sbin/vsftpd" \
    "$TY300_FS/usr/sbin/usb_modeswitch" \
    "$TY300_FS/usr/sbin/lighttpd" \
    "$TY300_FS/usr/sbin/lighttpd-arpping" \
    "$TY300_FS/usr/lib/libdb-4.8.so"* \
    "$TY300_FS/usr/lib/libgcrypt.so"* \
    "$TY300_FS/usr/lib/libgpg-error.so"* \
    "$TY300_FS/usr/lib/libasusnatnl.so"* \
    "$TY300_FS/usr/lib/libshn_pctrl.so"* \
    "$TY300_FS/usr/lib/libshn_utils.so"* \
    "$TY300_FS/usr/lib/libatalk.so"* \
    "$TY300_FS/usr/lib/libFLAC.so"* \
    "$TY300_FS/usr/lib/libvorbis.so"* \
    "$TY300_FS/usr/lib/libogg.so"* \
    "$TY300_FS/usr/lib/libexif.so"* \
    "$TY300_FS/usr/lib/libid3tag.so"* \
    "$TY300_FS/usr/lib/libjpeg.so"* \
    "$TY300_FS/usr/lib/libneon.so"* \
    "$TY300_FS/usr/lib/libsmartsync_api.so"* \
    "$TY300_FS/usr/sbin/dcd" \
    "$TY300_FS/usr/sbin/wred" \
    "$TY300_FS/usr/sbin/fsck_hfs" \
    "$TY300_FS/usr/sbin/newfs_hfs" \
    "$TY300_FS/usr/sbin/e2fsck" \
    "$TY300_FS/usr/sbin/mke2fs" \
    "$TY300_FS/usr/sbin/tune2fs" \
    "$TY300_FS/usr/sbin/resize2fs" \
    "$TY300_FS/usr/sbin/fdisk" \
    "$TY300_FS/usr/sbin/sqlite3" \
    "$TY300_FS/usr/bwdpi/rule.trf" \
    "$TY300_FS/usr/bwdpi/"*.db \
    "$TY300_FS/usr/sbin/ipsec" \
    "$TY300_FS/usr/lib/ipsec" \
    "$TY300_FS/usr/libexec/ipsec" \
    "$TY300_FS/usr/sbin/charon-cmd" \
    "$TY300_FS/usr/sbin/pki" \
    "$TY300_FS/usr/sbin/swanctl" \
    "$TY300_FS/usr/sbin/lighttpd-monitor" \
    "$TY300_FS/usr/sbin/sambaclient" \
    "$TY300_FS/usr/sbin/google_client" \
    "$TY300_FS/usr/sbin/webdav_client" \
    "$TY300_FS/usr/bin/ad" \
    "$TY300_FS/usr/bin/afppasswd" \
    "$TY300_FS/usr/bin/dbd" \
    "$TY300_FS/usr/bin/uniconv" \
    "$TY300_FS/usr/sbin/openvpn" \
    "$TY300_FS/usr/bin/iperf3" \
    "$TY300_FS/lib/modules/4.1.52/kernel/fs/tfat.ko" \
    "$TY300_FS/lib/modules/4.1.52/kernel/fs/tntfs.ko" \
    "$TY300_FS/lib/modules/4.1.52/kernel/fs/thfsplus.ko"
  [ -f "$TY300_FS/usr/networkmap/networkmap.oui.js" ] && printf '{}\n' > "$TY300_FS/usr/networkmap/networkmap.oui.js"
  # Lower jffsinit.sh minimum JFFS free space from 10 MiB to 3 MiB so TY-300's 8 MiB /data (/jffs) initializes Softcenter cleanly
  if [ -f "$TY300_FS/usr/sbin/jffsinit.sh" ]; then
    sed -i 's/-gt 10240/-gt 3072/g' "$TY300_FS/usr/sbin/jffsinit.sh"
    if ! grep -q "softcenter_module_clash_install" "$TY300_FS/usr/sbin/jffsinit.sh"; then
      cat >> "$TY300_FS/usr/sbin/jffsinit.sh" << 'CLASH_REG_EOF'

# Register built-in Clash (mihomo) module in SWRT Software Center
dbus set softcenter_module_clash_install="1"
dbus set softcenter_module_clash_name="clash"
dbus set softcenter_module_clash_title="Clash (mihomo)"
dbus set softcenter_module_clash_version="1.0.0"
dbus set softcenter_module_clash_description="Built-in mihomo + Yacd-meta (TPROXY / Socket Match / TUN)"
CLASH_REG_EOF
    fi
  fi
  find "$TY300_FS/www" -maxdepth 2 -type f -name '*.dict' ! -name 'EN.dict' ! -name 'CN.dict' ! -name 'TW.dict' -delete 2>/dev/null || true
fi
# === END TY300_OVERLAY_HOOK ===
HOOK_EOF
  echo "  -> installed TY300_OVERLAY_HOOK in targets/buildFS"
fi
KCFG=$(find "$SRC_DIR/release/src-rt-5.02axhnd.675x/targets" -path "*96750GW*config*" -type f 2>/dev/null | head -n 1 || true)
if [ -n "$KCFG" ]; then
  cat "$ROOT_DIR/patches/05-kernel-netfilter-tproxy-tun.config.fragment" >> "$KCFG"
  echo "  -> appended to $KCFG"
fi

echo "[5/5] Ready to build TY300 in release/src-rt-5.02axhnd.675x"
echo "      Run: cd $SRC_DIR/release/src-rt-5.02axhnd.675x && make TY300"
