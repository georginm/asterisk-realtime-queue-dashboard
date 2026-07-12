#!/usr/bin/env bash
set -euo pipefail

: "${DB_HOST:?DB_HOST is required}"
: "${DB_PORT:?DB_PORT is required}"
: "${MARIADB_DATABASE:?MARIADB_DATABASE is required}"
: "${MARIADB_USER:?MARIADB_USER is required}"
: "${MARIADB_PASSWORD:?MARIADB_PASSWORD is required}"

cd /usr/src/asterisk/contrib/ast-db-manage
cp config.ini.sample /tmp/asterisk-config.ini

DATABASE_URL="mysql+pymysql://${MARIADB_USER}:${MARIADB_PASSWORD}@${DB_HOST}:${DB_PORT}/${MARIADB_DATABASE}"
sed -i "s#^sqlalchemy.url =.*#sqlalchemy.url = ${DATABASE_URL}#" /tmp/asterisk-config.ini

alembic -c /tmp/asterisk-config.ini upgrade head

mariadb \
  --host="${DB_HOST}" \
  --port="${DB_PORT}" \
  --user="${MARIADB_USER}" \
  --password="${MARIADB_PASSWORD}" \
  "${MARIADB_DATABASE}" \
  < /opt/asterisk/database/seed.sql
