# syntax=docker/dockerfile:1
# Two images from one build:
#   code - the checksum-pinned upstream Grocy release, FROM scratch. Mount it
#          read-only (Compose "type: image", Docker Engine 28+) at
#          /var/www/grocy in both nginx and PHP-FPM.
#   php  - the Docker Official PHP-FPM image (Debian trixie) plus the two
#          extensions Grocy needs. Holds no Grocy code.
# nginx runs the stock Docker Official image.

# To upgrade Grocy, change these two lines only: the release version and the
# sha256 of grocy_<version>.zip from its GitHub release. Grocy database
# migrations are one-way: never go back a version.
ARG GROCY_VERSION=4.8.1
ARG GROCY_SHA256=5fa8724ae2441f327c319c9b21ff2e583f09d9458f77f44cc78ff980d6e938e0

# The PHP base is written out in both FROM lines (not as an ARG) so that
# Dependabot can see and bump it; keep the two lines the same.
FROM docker.io/library/php:8.5-fpm-trixie AS source
ARG GROCY_VERSION
ARG GROCY_SHA256
RUN set -eux; \
    curl -fsSL -o /tmp/grocy.zip \
      "https://github.com/grocy/grocy/releases/download/v${GROCY_VERSION}/grocy_${GROCY_VERSION}.zip"; \
    echo "${GROCY_SHA256}  /tmp/grocy.zip" | sha256sum -c -; \
    apt-get update; \
    apt-get install -y --no-install-recommends unzip; \
    mkdir /grocy; \
    unzip -q /tmp/grocy.zip -d /grocy; \
    rm /tmp/grocy.zip; \
    mv /grocy/data /grocy/data-dist; \
    mkdir /grocy/data
# The image is mounted read-only: upstream's data/ ships as data-dist (copied
# in on first run) and the empty data/ is the mount point for the data volume.

FROM scratch AS code
ARG GROCY_VERSION
LABEL org.opencontainers.image.source="https://github.com/iphoting/grocy-docker" \
      org.opencontainers.image.title="grocy-code" \
      org.opencontainers.image.description="Grocy release files, to mount read-only at /var/www/grocy" \
      org.opencontainers.image.version="${GROCY_VERSION}" \
      org.opencontainers.image.licenses="MIT"
COPY --from=source /grocy/ /

FROM docker.io/library/php:8.5-fpm-trixie AS php
LABEL org.opencontainers.image.source="https://github.com/iphoting/grocy-docker" \
      org.opencontainers.image.title="grocy-php" \
      org.opencontainers.image.description="PHP-FPM runtime for Grocy (gd, intl); mount grocy-code at /var/www/grocy"
# gd and intl are the only required extensions not compiled into the
# official image (fileinfo, pdo_sqlite, ctype, zlib, mbstring are built in).
RUN set -eux; \
    apt-get update; \
    apt-get install -y --no-install-recommends \
      libfreetype-dev libjpeg62-turbo-dev libpng-dev libwebp-dev libicu-dev; \
    docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp; \
    docker-php-ext-install -j"$(nproc)" gd intl; \
    rm -rf /var/lib/apt/lists/*; \
    mv "$PHP_INI_DIR/php.ini-production" "$PHP_INI_DIR/php.ini"
COPY php/php-grocy.ini "$PHP_INI_DIR/conf.d/zz-grocy.ini"
COPY php/php-fpm-grocy.conf /usr/local/etc/php-fpm.d/zz-grocy.conf
COPY --chmod=0755 php/entrypoint.sh /usr/local/bin/grocy-entrypoint
ENV TZ=UTC
WORKDIR /var/www/grocy
EXPOSE 9000
ENTRYPOINT ["grocy-entrypoint"]
CMD ["php-fpm"]
