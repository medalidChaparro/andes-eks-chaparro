# Etapa 1: Preparación de activos estáticos
FROM alpine:3.21 AS builder
WORKDIR /site
COPY index.html ./

# Etapa 2: Nginx sin privilegios (usuario no root UID 101, puerto 8080)
FROM nginxinc/nginx-unprivileged:1.27-alpine AS runtime
COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY --from=builder --chown=101:101 /site/index.html /usr/share/nginx/html/index.html

USER 101
EXPOSE 8080
