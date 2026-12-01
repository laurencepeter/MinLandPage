# Systems Hub: Flutter web app + Node.js API in one container.

# ---- 1. Build the Flutter web app ----
FROM debian:bookworm-slim AS web
ARG FLUTTER_VERSION=3.47.9
ARG FLUTTER_SHA256=25ed8c3c29d51a7353f2a944310b478af8214920639524b19c50a19e6c044c5a
RUN apt-get update \
 && apt-get install -y --no-install-recommends ca-certificates curl git unzip xz-utils \
 && rm -rf /var/lib/apt/lists/*
RUN useradd -m builder
USER builder
WORKDIR /home/builder
# Download the SDK and verify its checksum before use (supply-chain check).
RUN curl -fsSL -o flutter.tar.xz "https://storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_${FLUTTER_VERSION}-stable.tar.xz" \
 && echo "${FLUTTER_SHA256}  flutter.tar.xz" | sha256sum -c - \
 && tar xJf flutter.tar.xz && rm flutter.tar.xz
ENV PATH="/home/builder/flutter/bin:${PATH}"
RUN flutter config --no-analytics --enable-web --no-enable-android >/dev/null && flutter precache --web
WORKDIR /home/builder/app
COPY --chown=builder:builder app/pubspec.yaml app/pubspec.lock ./
RUN flutter pub get --enforce-lockfile
COPY --chown=builder:builder app/ ./
RUN flutter build web --release --csp --no-web-resources-cdn --no-source-maps --no-wasm-dry-run

# ---- 2. Install production Node modules ----
FROM node:22-bookworm-slim AS deps
WORKDIR /app
RUN apt-get update && apt-get install -y --no-install-recommends python3 make g++ && rm -rf /var/lib/apt/lists/*
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# ---- 3. Runtime: no compilers, no SDKs, non-root ----
FROM node:22-bookworm-slim
ENV NODE_ENV=production \
    PORT=3000 \
    DATA_DIR=/data \
    WEB_DIR=/app/web
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY package.json ./
COPY server ./server
COPY --from=web /home/builder/app/build/web ./web
RUN mkdir -p /data && chown node:node /data
USER node

EXPOSE 3000
VOLUME ["/data"]
# Checks only that the hub itself is up (never depends on Authentik or the linked services).
# Follows PORT, so overriding PORT in Coolify doesn't break the health check.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||3000)+'/healthz').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "server/index.js"]
