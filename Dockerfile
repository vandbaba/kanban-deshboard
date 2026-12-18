FROM node:22-alpine AS build
WORKDIR /app
COPY package*.json ./
RUN npm ci
COPY . .
RUN npm run build
FROM nginx:1.27-alpine-slim
RUN addgroup -g 1001 -S devops && \
    adduser -u 1001 -S pritam -G devops
RUN printf 'worker_processes auto;\n\
pid /tmp/nginx.pid;\n\
error_log /dev/stderr warn;\n\
events {\n\
    worker_connections 1024;\n\
}\n\
http {\n\
    include /etc/nginx/mime.types;\n\
    default_type application/octet-stream;\n\
    access_log /dev/stdout;\n\
    client_body_temp_path /tmp/client_temp;\n\
    proxy_temp_path /tmp/proxy_temp;\n\
    fastcgi_temp_path /tmp/fastcgi_temp;\n\
    uwsgi_temp_path /tmp/uwsgi_temp;\n\
    scgi_temp_path /tmp/scgi_temp;\n\
    sendfile on;\n\
    keepalive_timeout 65;\n\
    include /etc/nginx/conf.d/*.conf;\n\
}\n' > /etc/nginx/nginx.conf
RUN rm -rf /etc/nginx/conf.d/default.conf /usr/share/nginx/html/* && \
    printf 'server {\n\
    listen 8080;\n\
    server_name _;\n\
    root /usr/share/nginx/html;\n\
    index index.html;\n\
    location / {\n\
        try_files $uri $uri/ /index.html;\n\
    }\n\
}\n' > /etc/nginx/conf.d/default.conf && \
    chown -R pritam:devops /usr/share/nginx/html /var/cache/nginx /var/log/nginx /etc/nginx/conf.d
COPY --from=0 --chown=pritam:devops /app/dist /usr/share/nginx/html
EXPOSE 8080
USER pritam
HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
    CMD wget -q --spider http://127.0.0:8080 || exit 1

CMD ["nginx", "-g", "daemon off;"]
