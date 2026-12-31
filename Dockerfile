FROM php:8.5-apache

# 可选 Debian APT 镜像源（国内本地构建可传 --build-arg APT_MIRROR=mirrors.aliyun.com）
ARG APT_MIRROR=""
RUN if [ -n "$APT_MIRROR" ]; then \
        sed -i "s|http://deb.debian.org|http://${APT_MIRROR}|g; s|https://deb.debian.org|https://${APT_MIRROR}|g" /etc/apt/sources.list.d/debian.sources; \
    fi

# Install core PHP extensions natively (no external installer script needed; compatible with PHP 8.5/8.6+)
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libfreetype6-dev \
        libjpeg62-turbo-dev \
        libpng-dev \
        libwebp-dev \
        libpq-dev \
    && docker-php-ext-configure gd --with-freetype --with-jpeg --with-webp \
    && docker-php-ext-install -j"$(nproc)" gd pdo_mysql pdo_pgsql pgsql \
    && php -r 'foreach (["gd", "iconv", "pdo", "pdo_mysql", "pdo_pgsql", "pgsql"] as $e) { if (!extension_loaded($e)) { fwrite(STDERR, "Missing PHP extension: $e\n"); exit(1); } }' \
    && rm -f /usr/src/php.tar.xz /usr/src/php.tar.xz.asc \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/* /var/tmp/*

# Prepare files and folders
RUN mkdir -p /speedtest/

# Copy sources
COPY backend/ /speedtest/backend
COPY frontend/ /speedtest/frontend

COPY results/*.php /speedtest/results/
COPY results/*.ttf /speedtest/results/

COPY *.js /speedtest/
COPY index.html /speedtest/
COPY index-classic.html /speedtest/
COPY index-modern.html /speedtest/
COPY config.json /speedtest/
COPY favicon.ico /speedtest/

COPY docker/*.php /speedtest/
COPY site-config.php /speedtest/
# 镜像内置的通用站点配置模板（无任何学校定制内容；部署时用 docker/site/ 挂载覆盖）
COPY docker/default-site/ /speedtest/docker-site/
COPY docker/entrypoint.sh /

# Prepare default environment variables
ENV TITLE=LibreSpeed
ENV MODE=standalone
ENV PASSWORD=password
ENV TELEMETRY=false
ENV ENABLE_ID_OBFUSCATION=false
ENV REDACT_IP_ADDRESSES=false
ENV MASK_RECENT_IPS=false
ENV WEBPORT=8080
ENV USE_NEW_DESIGN=false
# Optional one-line notice under the speedtest UI (see entrypoint.sh FOOTER_NOTICE)
ENV FOOTER_NOTICE=
# Optional bilingual strings for classic UI (see entrypoint.sh): *_ZH / *_EN override *_NOTICE / TITLE per language
ENV TITLE_EN=
ENV TITLE_ZH=
ENV FOOTER_NOTICE_EN=
ENV FOOTER_NOTICE_ZH=
# 统计页开关：默认禁用 results/stats.php（测速记录查看页）；启用时登录密码为 PASSWORD
ENV ENABLE_STATS=false

# https://httpd.apache.org/docs/2.4/stopping.html#gracefulstop
STOPSIGNAL SIGWINCH

# Add labels for better metadata
LABEL org.opencontainers.image.title="LibreSpeed (Campus Custom Edition)"
LABEL org.opencontainers.image.description="LibreSpeed with site-config.json branding, campus IP segment labels, and multi-node support"
LABEL org.opencontainers.image.vendor="fangyuan2357"
LABEL org.opencontainers.image.url="https://github.com/fangyuan2357/speedtest"
LABEL org.opencontainers.image.source="https://github.com/fangyuan2357/speedtest"
LABEL org.opencontainers.image.documentation="https://github.com/fangyuan2357/speedtest/blob/master/README.md"
LABEL org.opencontainers.image.licenses="LGPL-3.0-or-later"

# Add health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost:${WEBPORT}/ || exit 1

# Final touches
EXPOSE ${WEBPORT}
CMD ["bash", "/entrypoint.sh"]
