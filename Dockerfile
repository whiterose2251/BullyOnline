FROM node:22-bookworm-slim

RUN apt-get update && \
    apt-get install -y --no-install-recommends libc6-i386 ca-certificates && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /server

COPY package.json package-lock.json* ./
RUN npm install --omit=dev

COPY derpy_script_server ./
RUN chmod +x derpy_script_server

COPY sample.dslconfig.ini ./dslconfig.ini
COPY eula.txt ./
COPY credits.html ./
COPY news.txt ./
COPY scripts/ ./scripts/
COPY src/ ./src/

EXPOSE 17017/tcp 3000/tcp

HEALTHCHECK --interval=30s --timeout=5s --start-period=20s --retries=3 \
    CMD node -e "fetch('http://127.0.0.1:3000/health').then(r => process.exit(r.ok ? 0 : 1)).catch(() => process.exit(1))"

CMD ["node", "src/index.js"]
