#!/bin/sh
# Auto-start Clash on boot if enabled
[ "$(nvram get clash_enable)" = "1" ] && /usr/sbin/clash_ctl.sh start &
