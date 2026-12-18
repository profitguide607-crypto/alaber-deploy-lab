FROM node:24-alpine
WORKDIR /app/server
COPY server/package*.json ./
RUN npm ci --no-audit --no-fund
COPY server/ ./
RUN npm run build
RUN mkdir -p /app/data
EXPOSE 8080
ENV NODE_ENV=production HOST=0.0.0.0 PORT=8080 SQLITE_DATABASE_PATH=/app/data/alaber.sqlite
CMD ["sh", "-c", "mkdir -p /app/data && node dist/main.js"]
