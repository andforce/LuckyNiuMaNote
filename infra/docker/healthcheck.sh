#!/bin/sh
set -eu
node -e 'const age = Date.now() - require("fs").statSync("runtime/realtime-data.json").mtimeMs
  if (age > 120000) process.exit(1)
  fetch("http://127.0.0.1:" + process.env.PORT + "/generated-data.json")
  .then(r => r.json()).then(data => { if (!data.SITE_CONFIG) process.exit(1) })'
pgrep -f '/bin/bash /app/trading-scripts/realtime_data_cron.sh$' >/dev/null
if [ "$ENABLE_TRADING" = true ]; then
  for script in auto_trader_nostalgia_for_infinity trader_01_boll_macd trader_04_supertrend trader_05_adx; do
    pgrep -f "(^|/)python /app/trading-scripts/scripts/$script\.py$" >/dev/null
  done
fi
