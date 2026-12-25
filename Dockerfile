FROM privatebin/nginx-fpm-alpine:2.1.1@sha256:a5be065b001c7c1c17d3fbc1dda69f4eb2563068f6ac58196f1d1115d442e0e2

# Refresh Alpine within the base image's stable branch. Changing the PHP
# package pin invalidates the build cache even for a same-tag release.
USER root
RUN apk --no-cache add --upgrade php85=8.5.14-r0 \
    && apk --no-cache upgrade

LABEL org.opencontainers.image.title="Pursuit Secrets" \
      org.opencontainers.image.description="Pursuit-themed PrivateBin deployment" \
      org.opencontainers.image.source="https://github.com/Pursuit-Org/pursuit-secrets" \
      org.opencontainers.image.version="2.1.1-pursuit.1"

COPY --chown=65534:82 cfg/conf.php /srv/cfg/conf.php
COPY --chown=65534:82 tpl/bootstrap5.php /srv/tpl/bootstrap5.php
COPY --chown=65534:82 css/pursuit.css /var/www/css/pursuit.css
COPY --chown=65534:82 js/pursuit.js /var/www/js/pursuit.js
COPY --chown=65534:82 img/pursuit-mark.svg /var/www/img/pursuit-mark.svg
COPY --chown=65534:82 img/pursuit-profile-purple.png /var/www/img/pursuit-profile-purple.png
COPY --chown=65534:82 fonts /var/www/fonts
COPY --chown=65534:82 deploy/nginx/hsts.conf /etc/nginx/location.d/hsts.conf
COPY deploy/nginx/uploads.conf /etc/nginx/server.d/uploads.conf
COPY deploy/php/uploads.ini /etc/php/conf.d/99-uploads.ini

USER 65534:82

# Fail the build if a future base-image change loses the PHP security floor.
RUN php -r 'exit(version_compare(PHP_VERSION, "8.5.14", ">=") && (!extension_loaded("session") || in_array(ini_get("session.upload_progress.enabled"), ["0", ""], true)) ? 0 : 1);' \
    && php -l /srv/lib/Request.php \
    && php -l /srv/lib/Controller.php \
    && php -l /srv/lib/FormatV2.php \
    && php -l /srv/tpl/bootstrap5.php \
    && php-fpm85 --test
