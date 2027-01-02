#!/bin/sh
# SWRT softcenter-wan.sh hook for Clash (mihomo)
ACTION="${1:-start}"
case "$ACTION" in
  start|restart|start_nat)
    [ "$(nvram get clash_enable)" = "1" ] && /usr/sbin/clash_ctl.sh restart &
    ;;
  stop|kill)
    /usr/sbin/clash_ctl.sh stop
    ;;
esac
