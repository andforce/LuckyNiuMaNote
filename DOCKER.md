# 小牛马 Docker 迁移

当前服务器使用 Linux amd64。一个镜像通过 Supervisor 管理 Express、每 30 秒刷新一次的实时数据任务，以及可选的 NFI、BOLL+MACD、SuperTrend 和 ADX 四个策略。容器内无需运行 systemd 或 PM2。Web 和实时数据进程以 `www-data` 运行，交易进程使用独立用户 `trader`（UID 10001）。

镜像包含编译好的 React 页面和站点内容。钱包文件、历史日志、交易冷却状态、Nginx 和 TLS 证书需单独迁移。站点仍展示项目原有的公开钱包地址。

## 1. 离线导入与试运行

在安装了 Docker Engine 和 Compose 插件的 Linux amd64 机器上，进入包含镜像归档和两个 Compose 文件的目录。

```bash
sha256sum -c SHA256SUMS
docker load -i luckyniuma-20261223-linux-amd64.tar.gz
docker compose up -d --no-build --pull never
docker compose ps
curl -fsS http://127.0.0.1:3000/
curl -fsS http://127.0.0.1:3000/api/traders-status
curl -fsS http://127.0.0.1:3000/realtime-data.json
```

默认只绑定宿主机 `127.0.0.1:3000`。如端口被占用，可在该目录的 `.env` 设置 `SITE_PORT=13000`，并相应调整访问地址。换域名时可设置 `SITE_PUBLIC_URL` 以更新启动日志，另行调整站点内容、DNS、宿主机 Nginx 和证书。

首次刷新可能要等几十秒。确认实时数据返回 JSON 且时间戳持续更新，网络能访问 Hyperliquid。默认模式下 `/api/traders-status` 的四个策略均应为 `offline`。可用 `docker compose logs --tail=100 backend` 查看错误。

## 2. 迁移实盘（可选）

**先停止旧机的四个交易进程并禁用其自动恢复，确认没有其他实例在下单。** 核对交易所现有持仓、委托和最近成交时间。重启会丢失只存在进程内的状态，尤其是 NFI 的冷却时间。

1. 从旧机 `/root/LuckyNiuMaNote/` 安全传输 `memory/trading/` 和需要保留的 `logs/`，保持相对目录结构。将 `trading-scripts/config/.hl_config` 单独安全传输到新机的私有目录，切勿加入镜像或代码仓库。
2. 在新机停止试运行容器。以下命令假定旧数据已放在 `/root/restore/` 下，使用 root 执行。先核对来源，仅向空卷恢复一次。旧日志可以单独归档，避免状态接口每次读取过大的文件。

```bash
docker compose down
install -d -m 700 secrets
install -o 10001 -m 600 /root/restore/trading-scripts/config/.hl_config secrets/.hl_config
tar -C /root/restore -cf - memory/trading logs | docker compose run --rm -T --no-deps backend sh -ec '
  tar -xf - -C /app
  chown -R trader:trader /app/memory/trading /app/logs
  chmod -R a+rX /app/logs
'
```

3. 确认钱包配置含 `MAIN_WALLET`、`API_WALLET` 和 `API_PRIVATE_KEY`，每行使用 `KEY=value` 格式。核对恢复的状态后，以下命令会启动**真实交易**。

```bash
docker compose -f compose.yaml -f compose.trading.yaml up -d --no-build --pull never
docker compose ps
docker compose logs --tail=100 backend
curl -fsS http://127.0.0.1:3000/api/traders-status
```

检查四个进程和日志，确认没有配置、鉴权和网络错误。进程运行状态不能证明下单成功。后续更新实盘时应同时指定这两个 Compose 文件。宿主机 Nginx 反代到上述端口，并单独配置域名和 HTTPS。

## 3. 持久化与回退

- Compose 卷 `luckyniuma_logs` 和 `luckyniuma_trading-state` 分别保存 `/app/logs` 和 `/app/memory/trading`。实时 JSON 可再生成。不要用 `docker compose down -v` 清理生产环境。
- 备份时先停止交易，再运行 `docker compose run --rm -T --no-deps backend tar -czf - logs memory/trading > state.tar.gz`。将归档和单独保管的钱包文件放在安全位置。
- 回退到只读展示时，运行 `docker compose up -d --no-build --pull never --force-recreate`。回退至旧机前，先确认新机交易进程已停止，将最新状态同步回旧机并核对持仓，最后恢复旧进程和流量。

## 4. 从源码重新打包

在仓库根目录执行。构建其他版本时同步更新镜像标签、Compose 和归档文件名。ARM64 主机可去掉 `--platform linux/amd64` 构建本机架构的镜像，并相应修改归档名。

```bash
docker build --platform linux/amd64 -t luckyniuma:20261223 .
docker save luckyniuma:20261223 | gzip > luckyniuma-20261223-linux-amd64.tar.gz
sha256sum luckyniuma-20261223-linux-amd64.tar.gz compose.yaml compose.trading.yaml > SHA256SUMS
```

将归档、`SHA256SUMS`、`compose.yaml`、`compose.trading.yaml` 和本指南一起带到目标机即可。macOS 上可使用 `shasum -a 256` 替代 `sha256sum`。
