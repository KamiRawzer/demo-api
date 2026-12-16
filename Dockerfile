# syntax=docker/dockerfile:1

# ---- Étape 1 : dépendances de production uniquement (D1, D2) ----
FROM node:22-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci --omit=dev && npm cache clean --force

# ---- Étape 2 : image finale minimale (D1, D3) ----
FROM node:22-alpine
WORKDIR /app
# D4
ENV NODE_ENV=production
# D3 : seulement node_modules (depuis deps), src/ et package.json
COPY --from=deps --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json ./
COPY --chown=node:node src/ ./src/
# Surface d'attaque : npm/npx/corepack ne servent pas à l'exécution
# (Trivy y signalait une CVE CRITICAL sur cross-spawn, dépendance embarquée de npm)
RUN rm -rf /usr/local/lib/node_modules/npm /usr/local/lib/node_modules/corepack \
           /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack
# D5 : utilisateur non-root fourni par l'image
USER node
# D6 : port documenté + healthcheck toutes les 30 s, timeout 3 s
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD wget -qO- http://127.0.0.1:3000/health || exit 1
# D7 : forme exec
CMD ["node", "src/server.js"]
