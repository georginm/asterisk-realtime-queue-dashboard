FROM debian:bookworm-slim

ARG ASTERISK_VERSION=22.10.1
ENV DEBIAN_FRONTEND=noninteractive

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
      build-essential \
      ca-certificates \
      curl \
      gettext-base \
      libcurl4-openssl-dev \
      libedit-dev \
      libjansson-dev \
      libncurses-dev \
      libnewt-dev \
      libsqlite3-dev \
      libssl-dev \
      liburiparser-dev \
      libxml2-dev \
      mariadb-client \
      odbc-mariadb \
      pkg-config \
      alembic \
      python3-alembic \
      python3-pymysql \
      python3-sqlalchemy \
      unixodbc \
      unixodbc-dev \
      uuid-dev \
      wget \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /usr/src

RUN wget -nv "https://downloads.asterisk.org/pub/telephony/asterisk/releases/asterisk-${ASTERISK_VERSION}.tar.gz" \
    && tar -xzf "asterisk-${ASTERISK_VERSION}.tar.gz" \
    && rm "asterisk-${ASTERISK_VERSION}.tar.gz" \
    && mv "asterisk-${ASTERISK_VERSION}" asterisk

WORKDIR /usr/src/asterisk

RUN ./configure --with-pjproject-bundled \
    && make menuselect.makeopts \
    && menuselect/menuselect \
      --enable app_queue \
      --enable chan_pjsip \
      --enable res_config_odbc \
      --enable res_odbc \
      menuselect.makeopts \
    && make -j"$(nproc)" \
    && make install \
    && make samples

COPY scripts/docker-entrypoint.sh /opt/asterisk/bin/docker-entrypoint.sh
COPY scripts/migrate.sh /opt/asterisk/bin/migrate.sh

RUN chmod +x /opt/asterisk/bin/docker-entrypoint.sh /opt/asterisk/bin/migrate.sh \
    && mkdir -p /opt/asterisk/config /opt/asterisk/database

ENTRYPOINT ["/opt/asterisk/bin/docker-entrypoint.sh"]
