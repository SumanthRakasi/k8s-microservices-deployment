FROM nginx:1.27-alpine

COPY public /usr/share/nginx/html
COPY nginx.conf.template /etc/nginx/templates/default.conf.template

ENV API_UPSTREAM=api:3000

EXPOSE 80
