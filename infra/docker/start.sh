#!/bin/sh
set -eu
case "$ENABLE_TRADING" in
  false) ;;
  true)
    key=trading-scripts/config/.hl_config
    if [ ! -f "$key" ] || [ "$(stat -c '%u:%a' "$key")" != 10001:600 ]; then
      echo "实盘需要只读挂载 .hl_config，属主 UID 10001，权限 600" >&2
      exit 1
    fi
    for name in MAIN_WALLET API_WALLET API_PRIVATE_KEY; do
      grep -Eq "^${name}=[^[:space:]]+$" "$key" || { echo "交易配置缺少 $name" >&2; exit 1; }
    done
    ;;
  *) echo "ENABLE_TRADING 只接受 true 或 false" >&2; exit 1 ;;
esac
exec supervisord -c /app/docker/supervisord.conf
