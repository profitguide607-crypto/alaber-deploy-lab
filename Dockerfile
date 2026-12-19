FROM node:24-alpine
WORKDIR /app/server
COPY server/package*.json ./
RUN npm ci --no-audit --no-fund
COPY server/ ./
RUN npm run build
COPY proxy.js ./proxy.js
RUN mkdir -p /app/data
EXPOSE 8080
ENV NODE_ENV=production HOST=0.0.0.0 PORT=8081 SQLITE_DATABASE_PATH=/app/data/alaber.sqlite
CMD ["node", "proxy.js"]
