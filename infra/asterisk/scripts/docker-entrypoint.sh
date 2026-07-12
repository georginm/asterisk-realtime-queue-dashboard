#!/usr/bin/env bash
set -euo pipefail

: "${DB_HOST:?DB_HOST is required}"
: "${DB_PORT:?DB_PORT is required}"
: "${MARIADB_DATABASE:?MARIADB_DATABASE is required}"
: "${MARIADB_USER:?MARIADB_USER is required}"
: "${MARIADB_PASSWORD:?MARIADB_PASSWORD is required}"
: "${AMI_USERNAME:?AMI_USERNAME is required}"
: "${AMI_SECRET:?AMI_SECRET is required}"

install -d /etc/asterisk /var/log/asterisk /var/run/asterisk /var/spool/asterisk

for file in \
  extensions.conf \
  extconfig.conf \
  logger.conf \
  modules.conf \
  pjsip.conf \
  queues.conf \
  rtp.conf \
  sorcery.conf; do
  cp "/opt/asterisk/config/${file}" "/etc/asterisk/${file}"
done

envsubst < /opt/asterisk/config/manager.conf.template > /etc/asterisk/manager.conf
envsubst < /opt/asterisk/config/odbc.ini.template > /etc/odbc.ini
envsubst < /opt/asterisk/config/res_odbc.conf.template > /etc/asterisk/res_odbc.conf

exec /usr/sbin/asterisk -f -vvv
