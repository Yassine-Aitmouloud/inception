FROM debian:bookworm

RUN apt-get update && apt-get install -y \
    nginx \
    openssl

RUN mkdir -p /etc/nginx/ssl

RUN openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
    -keyout /etc/nginx/ssl/inception.key \
    -out /etc/nginx/ssl/inception.crt \
    -subj "/C=MA/ST=Marrakesh-Safi/L=Ben Guerir/O=1337/OU=Student/CN=yaaitmou.42.fr"

RUN rm -f /etc/nginx/sites-enabled/defualt /etc/nginx/conf.d/defualt.conf
COPY conf/nginx.conf /etc/nginx/conf.d/inception.conf


CMD ["nginx", "-g", "daemon off;"]
