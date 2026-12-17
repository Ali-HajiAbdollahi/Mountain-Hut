# ---- Mailpit: test mailbox (a single executable) ---
FROM axllent/mailpit:v1.34.0 AS mailpit

# ---- Stage 1: build the Flutter web app ---
FROM debian:bookworm-slim AS web
ENV FLUTTER_VERSION=3.47.7 \
    PATH=/opt/flutter/bin:$PATH
RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
    && rm -rf /var/lib/apt/lists/* \
    && git clone --depth 1 --branch "$FLUTTER_VERSION" https://github.com/flutter/flutter.git /opt/flutter \
    && flutter precache --web
WORKDIR /app/client
COPY client/ ./
RUN flutter pub get --enforce-lockfile
RUN flutter build web --release --dart-define=API_BASE_URL=/api
# ---- Stage 2: Node server that also serves the web app ---
FROM node:24-slim
ENV NODE_ENV=production \
    PORT=3001 \
    TZ=Europe/Rome \
    DB_PATH=/data/mountain_hut.db \
    WEB_DIR=/app/client/build/web \
    CLIENT_ORIGIN=http://localhost:3001 \
    START_MAILPIT=true \
    MAIL_MODE=smtp \
    SMTP_HOST=127.0.0.1 \
    SMTP_PORT=1025 \
    SMTP_SECURE=false \
    MAIL_FROM=rifugio@mountain-hut.test \
    OVERDUE_EMAIL_ENABLED=true \
    OVERDUE_WARDEN_EMAIL=warden@mountain-hut.test
COPY --from=mailpit /mailpit /usr/local/bin/mailpit
WORKDIR /app
COPY database/ ./database/
COPY server/package*.json ./server/
RUN cd server && npm ci --omit=dev --ignore-scripts
COPY server/ ./server/
COPY --from=web /app/client/build/web ./client/build/web
RUN mkdir -p /data && chown node:node /data
VOLUME /data
EXPOSE 3001 8025
WORKDIR /app/server
USER node
CMD ["node", "scripts/start-docker-server.js"]