# Etapa 1: Construcción e instalación solo de dependencias de producción
FROM node:22-alpine AS builder
WORKDIR /app
COPY package.json ./
RUN npm install --omit=dev

# Etapa 2: Imagen final mínima ejecutada con usuario NO root
FROM node:22-alpine AS runtime
WORKDIR /app

ENV NODE_ENV=production

COPY --from=builder --chown=node:node /app/node_modules ./node_modules
COPY --chown=node:node package.json server.js ./

USER node
EXPOSE 3000

CMD ["node", "server.js"]
