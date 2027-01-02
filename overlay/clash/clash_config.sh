#!/bin/sh
# SWRT Softcenter backend script for Module_clash.asp
eval "$(dbus export clash_ 2>/dev/null || true)"

ACTION="${1:-apply}"
[ -n "$clash_enable" ] && nvram set clash_enable="$clash_enable"
[ -n "$clash_mode" ] && nvram set clash_mode="$clash_mode"
[ -n "$clash_sub_url" ] && nvram set clash_sub_url="$clash_sub_url"
nvram commit

case "$ACTION" in
  update)
    /usr/sbin/clash_ctl.sh update_sub "$(nvram get clash_sub_url)"
    ;;
  *)
    if [ "$(nvram get clash_enable)" = "1" ]; then
      /usr/sbin/clash_ctl.sh restart
    else
      /usr/sbin/clash_ctl.sh stop
    fi
    ;;
esac
