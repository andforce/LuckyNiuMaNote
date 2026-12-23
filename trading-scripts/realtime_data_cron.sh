#!/bin/bash
# 实时数据更新定时任务
# 每30秒更新一次网站实时数据

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

while true; do
    cd "$SCRIPT_DIR" && "${PYTHON_BIN:-.venv/bin/python}" generate_realtime_data.py > /dev/null
    sleep 30
done
