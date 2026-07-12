# Infrastructure

This directory contains the Docker, Asterisk, MariaDB, ODBC and
database-initialization configuration.

For usage instructions, see the [project README](../README.md).

For the complete design, see
[System Architecture](../docs/architecture.md).

## Directory structure

## Docker services

### db
### migrate
### asterisk

## Networking model

- Asterisk uses host networking.
- MariaDB remains in the Compose bridge network.
- Migration connects through `db:3306`.
- Asterisk connects through `127.0.0.1:3307`.

## Database initialization

- Official Asterisk Alembic migrations
- Development seed
- Migration container lifecycle

## Asterisk configuration map

| File | Responsibility |
|---|---|
| `pjsip.conf` | UDP SIP transport |
| `extensions.conf` | Dialplan and queue test routes |
| `extconfig.conf` | Realtime table mappings |
| `sorcery.conf` | PJSIP Realtime object mappings |
| `res_odbc.conf.template` | Asterisk ODBC connection |
| `odbc.ini.template` | MariaDB ODBC DSN |
| `manager.conf.template` | AMI configuration |
| `rtp.conf` | RTP media range |

## Troubleshooting

### Migration failure
### ODBC connection failure
### Softphone registration failure
### Missing audio
### Stale Docker Desktop configuration