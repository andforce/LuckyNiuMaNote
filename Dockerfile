FROM node:22-bookworm-slim AS node
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --no-audit --no-fund

FROM node AS frontend
COPY frontend/package*.json ./frontend/
RUN npm --prefix frontend ci --no-audit --no-fund
COPY build.js ./
COPY content/ ./content/
COPY frontend/ ./frontend/
RUN mkdir -p src && npm run build && test -s frontend/dist/generated-data.json

FROM python:3.12-slim-bookworm AS python-deps
COPY trading-scripts/requirements.txt infra/docker/requirements.lock /tmp/
RUN pip install --no-cache-dir --only-binary=:all: --prefix=/deps \
    -r /tmp/requirements.txt -r /tmp/requirements.lock

FROM python:3.12-slim-bookworm
ENV NODE_ENV=production LISTEN_HOST=0.0.0.0 PORT=3000 \
    PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 ENABLE_TRADING=false
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends libstdc++6 procps \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin trader \
    && install -d -o trader -m 755 logs memory/trading \
    && install -d -o trader -m 700 trading-scripts/config \
    && install -d -o www-data runtime
COPY --from=python-deps /deps/ /usr/local/
RUN pip check
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /app/node_modules ./node_modules
COPY --from=frontend /app/frontend/dist ./frontend/dist
COPY public/ ./public/
COPY server.js ./
COPY trading-scripts/generate_realtime_data.py trading-scripts/realtime_data_cron.sh ./trading-scripts/
COPY trading-scripts/scripts/ ./trading-scripts/scripts/
COPY infra/docker/supervisord.conf infra/docker/start.sh infra/docker/healthcheck.sh ./docker/
RUN ln -s /app/runtime/realtime-data.json frontend/dist/realtime-data.json \
    && node -e "require('express')" && python -c "import hyperliquid.exchange, eth_account, requests"
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=8s --start-period=30s --retries=3 CMD ["sh", "docker/healthcheck.sh"]
CMD ["sh", "docker/start.sh"]
