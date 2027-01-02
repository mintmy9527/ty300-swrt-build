#!/bin/sh
# SCTY TY-300 SWRT Clash (mihomo) Control & TPROXY/Socket-Match Script
# Usage: /usr/sbin/clash_ctl.sh {start|stop|restart|status|update_sub [url]}

CLASH_BIN="/usr/bin/mihomo"
CLASH_DIR="/jffs/clash"
CLASH_CFG="$CLASH_DIR/config.yaml"
DEFAULT_CFG="/rom/etc/clash/config.yaml"
UI_DIR="/rom/etc/clash/ui"
PID_FILE="/var/run/mihomo.pid"
LOG_FILE="/tmp/clash.log"
TPROXY_PORT="7893"
ROUTING_MARK="255"
FWMARK="1"
ROUTE_TABLE="100"

mkdir -p "$CLASH_DIR"
ln -sfn "$UI_DIR" "$CLASH_DIR/ui"
[ -f "$CLASH_CFG" ] || cp -f "$DEFAULT_CFG" "$CLASH_CFG"
export SAFE_PATHS="/rom/etc/clash:/rom/etc/clash/ui:$CLASH_DIR"

load_modules() {
  for mod in xt_TPROXY xt_socket tun nf_tproxy_core nf_tproxy_ipv4 nf_tproxy_ipv6; do
    modprobe "$mod" 2>/dev/null || true
    ko=$(find /lib/modules -name "${mod}.ko" 2>/dev/null | head -n 1)
    [ -n "$ko" ] && insmod "$ko" 2>/dev/null || true
  done
}

clear_tproxy() {
  ip rule del fwmark "$FWMARK" table "$ROUTE_TABLE" 2>/dev/null || true
  ip route flush table "$ROUTE_TABLE" 2>/dev/null || true
  iptables -t mangle -D PREROUTING -j CLASH_TPROXY 2>/dev/null || true
  iptables -t mangle -D PREROUTING -p tcp -m socket -j CLASH_DIVERT 2>/dev/null || true
  iptables -t mangle -D PREROUTING -p udp -m socket -j CLASH_DIVERT 2>/dev/null || true
  iptables -t mangle -D PREROUTING -j CLASH_DIVERT 2>/dev/null || true
  iptables -t mangle -F CLASH_TPROXY 2>/dev/null || true
  iptables -t mangle -X CLASH_TPROXY 2>/dev/null || true
  iptables -t mangle -F CLASH_DIVERT 2>/dev/null || true
  iptables -t mangle -X CLASH_DIVERT 2>/dev/null || true
}

setup_tproxy() {
  clear_tproxy
  load_modules

  ip rule add fwmark "$FWMARK" table "$ROUTE_TABLE"
  ip route add local 0.0.0.0/0 dev lo table "$ROUTE_TABLE"

  # Socket match optimization: bypass already-established tproxy sockets
  iptables -t mangle -N CLASH_DIVERT
  iptables -t mangle -A CLASH_DIVERT -j MARK --set-mark "$FWMARK"
  iptables -t mangle -A CLASH_DIVERT -j ACCEPT

  iptables -t mangle -N CLASH_TPROXY
  # Bypass LAN / reserved / multicast / loopback / Clash's own traffic
  for net in 0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 \
             172.16.0.0/12 192.168.0.0/16 224.0.0.0/4 240.0.0.0/4 255.255.255.255/32; do
    iptables -t mangle -A CLASH_TPROXY -d "$net" -j RETURN
  done
  iptables -t mangle -A CLASH_TPROXY -m mark --mark "$ROUTING_MARK" -j RETURN

  # Redirect TCP & UDP to mihomo TPROXY port
  iptables -t mangle -A CLASH_TPROXY -p tcp -j TPROXY --on-port "$TPROXY_PORT" --tproxy-mark "$FWMARK"
  iptables -t mangle -A CLASH_TPROXY -p udp -j TPROXY --on-port "$TPROXY_PORT" --tproxy-mark "$FWMARK"

  # Insert socket-match rule before TPROXY (if xt_socket is loaded)
  if iptables -t mangle -I PREROUTING 1 -p tcp -m socket -j CLASH_DIVERT 2>/dev/null; then
    iptables -t mangle -D PREROUTING -p tcp -m socket -j CLASH_DIVERT 2>/dev/null || true
    iptables -t mangle -A PREROUTING -p tcp -m socket -j CLASH_DIVERT
    iptables -t mangle -A PREROUTING -p udp -m socket -j CLASH_DIVERT
  fi
  iptables -t mangle -A PREROUTING -j CLASH_TPROXY
}

start_clash() {
  stop_clash
  load_modules
  MODE="$(nvram get clash_mode)"
  [ -z "$MODE" ] && MODE="tproxy"

  echo "[$(date)] Starting mihomo (mode=$MODE)..." > "$LOG_FILE"
  SAFE_PATHS="/rom/etc/clash:/rom/etc/clash/ui:$CLASH_DIR" "$CLASH_BIN" -d "$CLASH_DIR" -f "$CLASH_CFG" -ext-ui "$CLASH_DIR/ui" >> "$LOG_FILE" 2>&1 &
  echo $! > "$PID_FILE"
  sleep 2

  if [ "$MODE" = "tproxy" ]; then
    setup_tproxy >> "$LOG_FILE" 2>&1
  fi
}

stop_clash() {
  clear_tproxy
  if [ -f "$PID_FILE" ]; then
    kill "$(cat "$PID_FILE")" 2>/dev/null || true
    rm -f "$PID_FILE"
  fi
  killall mihomo 2>/dev/null || true
}

update_sub() {
  SUB_URL="${1:-$(nvram get clash_sub_url)}"
  if [ -z "$SUB_URL" ]; then
    echo "ERROR: Subscription URL is empty" >> "$LOG_FILE"
    return 1
  fi
  TMP_CFG="/tmp/clash_sub.yaml"
  if curl -fsSL --connect-timeout 15 --max-time 60 "$SUB_URL" -o "$TMP_CFG"; then
    if grep -qE "^(proxies|proxy-providers):" "$TMP_CFG"; then
      cp -f "$TMP_CFG" "$CLASH_CFG"
      # Ensure TPROXY port, routing-mark, and external-controller are present
      grep -q "^tproxy-port:" "$CLASH_CFG" || sed -i '1i tproxy-port: 7893' "$CLASH_CFG"
      grep -q "^routing-mark:" "$CLASH_CFG" || sed -i '1i routing-mark: 255' "$CLASH_CFG"
      grep -q "^external-controller:" "$CLASH_CFG" || sed -i '1i external-controller: 0.0.0.0:9090' "$CLASH_CFG"
      rm -f "$TMP_CFG"
      echo "[$(date)] Subscription updated successfully." >> "$LOG_FILE"
      return 0
    fi
  fi
  rm -f "$TMP_CFG"
  echo "[$(date)] Subscription update failed." >> "$LOG_FILE"
  return 1
}

case "$1" in
  start) start_clash ;;
  stop) stop_clash ;;
  restart) start_clash ;;
  update_sub) update_sub "$2" && [ "$(nvram get clash_enable)" = "1" ] && start_clash ;;
  status)
    if pidof mihomo >/dev/null 2>&1; then
      echo "running (PID: $(pidof mihomo))"
    else
      echo "stopped"
    fi
    ;;
  *)
    echo "Usage: $0 {start|stop|restart|status|update_sub [url]}"
    exit 1
    ;;
esac
