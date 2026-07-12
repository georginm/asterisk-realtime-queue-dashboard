# Infrastructure

This directory contains the Docker, Asterisk, MariaDB, Realtime, ODBC and database initialization configuration used by the project.

For the complete system design and call flows, see:

- [System architecture](../docs/architecture.md)
- [Project overview](../README.md)

## Components

The infrastructure currently provides:

- Asterisk 22
- PJSIP
- Asterisk Realtime
- MariaDB 11.4
- ODBC connectivity
- Official Asterisk Alembic migrations
- Realtime SIP extensions
- Realtime support queue
- AMI configuration
- Docker Compose orchestration

## Directory structure

```text
infra/
├── README.md
├── asterisk/
│   ├── Dockerfile
│   ├── config/
│   │   ├── extensions.conf
│   │   ├── extconfig.conf
│   │   ├── logger.conf
│   │   ├── manager.conf.template
│   │   ├── modules.conf
│   │   ├── odbc.ini.template
│   │   ├── pjsip.conf
│   │   ├── queues.conf
│   │   ├── res_odbc.conf.template
│   │   ├── rtp.conf
│   │   └── sorcery.conf
│   └── scripts/
│       ├── docker-entrypoint.sh
│       └── migrate.sh
└── database/
    └── seed.sql
```

## Docker services

The root `compose.yaml` defines three services:

| Service | Description |
|---|---|
| `db` | Runs MariaDB and stores Asterisk Realtime configuration |
| `migrate` | Creates the official Asterisk database schema and applies seed data |
| `asterisk` | Runs PJSIP, queues, dialplan, ODBC and AMI |

The migration container is a one-shot service. A successful result is:

```text
migrate  Exited (0)
```

## Requirements

- Linux host
- Docker Engine
- Docker Compose plugin
- Two SIP softphones for the complete call test
- Phone and computer connected to the same local network

The current Asterisk container uses host networking, so this setup is optimized for Linux.

## Environment variables

Create the local environment file:

```bash
cp .env.example .env
```

Required variables:

```dotenv
MARIADB_ROOT_PASSWORD=change-root-password
MARIADB_DATABASE=asterisk
MARIADB_USER=asterisk
MARIADB_PASSWORD=change-asterisk-password

AMI_USERNAME=voip_api
AMI_SECRET=change-ami-secret
```

Do not commit `.env`.

Only `.env.example` should be stored in Git.

For the current migration script, prefer alphanumeric database passwords during local development.

## Start the infrastructure

From the repository root:

```bash
docker compose up -d --build
```

Check all services:

```bash
docker compose ps -a
```

Expected state:

```text
db          running (healthy)
migrate     exited (0)
asterisk    running
```

## Stop the infrastructure

```bash
docker compose down
```

This preserves the MariaDB volume.

To remove the database and recreate the entire environment:

```bash
docker compose down -v
```

This command is destructive.

## Networking

Asterisk uses:

```yaml
network_mode: host
```

It therefore binds directly to the host network interface.

If the Docker host IP is:

```text
10.0.0.180
```

the SIP server is:

```text
10.0.0.180:5060/UDP
```

MariaDB runs in the default Compose network and exposes its port only on the host loopback interface:

```text
127.0.0.1:3307
```

Database connection paths:

| Component | Database address |
|---|---|
| Migration service | `db:3306` |
| Asterisk service | `127.0.0.1:3307` |

## Ports

| Port | Protocol | Purpose |
|---:|---|---|
| `5060` | UDP | SIP signaling |
| `10000-10100` | UDP | RTP audio |
| `5038` | TCP | AMI, loopback only |
| `3307` | TCP | MariaDB host mapping, loopback only |
| `3306` | TCP | MariaDB internal container port |

If Ubuntu Firewall is enabled:

```bash
sudo ufw allow 5060/udp
sudo ufw allow 10000:10100/udp
```

AMI and MariaDB should not be exposed publicly.

## Current development extensions

### Agent

```text
Extension: 1001
Password: agent1001
```

### Caller

```text
Extension: 2001
Password: caller2001
```

Softphone configuration:

```text
Domain / SIP server: Docker host LAN IP
Port: 5060
Transport: UDP
Authentication username: same as extension
```

These credentials are for local development only.

## Queue test

Current queue:

```text
Name: support
Number: 700
```

Agent login:

```text
*45
```

Agent logout:

```text
*46
```

Test flow:

1. Register extension `1001`.
2. Register extension `2001`.
3. Dial `*45` from `1001`.
4. Dial `700` from `2001`.
5. Answer the queued call on `1001`.
6. Dial `*46` from `1001` when finished.

## Validation commands

### Check database connectivity

```bash
docker compose exec asterisk \
  asterisk -rx "odbc show"
```

### Check Realtime endpoints

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show endpoints"
```

### Check registered softphones

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show contacts"
```

### Check the queue

```bash
docker compose exec asterisk \
  asterisk -rx "queue show support"
```

### Check active channels

```bash
docker compose exec asterisk \
  asterisk -rx "core show channels verbose"
```

### Open the interactive Asterisk console

```bash
docker compose exec asterisk asterisk -rvvv
```

### Follow Asterisk logs

```bash
docker compose logs -f asterisk
```

### Check migration logs

```bash
docker compose logs --no-color migrate
```

## Asterisk configuration summary

| File | Responsibility |
|---|---|
| `pjsip.conf` | Defines the UDP transport |
| `extensions.conf` | Defines direct calls, queue number and test agent codes |
| `extconfig.conf` | Maps Realtime families to database tables |
| `sorcery.conf` | Tells PJSIP to use Realtime endpoint objects |
| `res_odbc.conf.template` | Defines the Asterisk ODBC connection |
| `odbc.ini.template` | Defines the UnixODBC MariaDB data source |
| `queues.conf` | Defines global queue behavior |
| `manager.conf.template` | Defines AMI access for the future API |
| `rtp.conf` | Defines the RTP media port range |
| `modules.conf` | Loads and preloads required modules |
| `logger.conf` | Defines Asterisk logging |

Detailed explanations are available in [docs/architecture.md](../docs/architecture.md).

## Database initialization

The migration service executes the official Asterisk Alembic migrations from the Asterisk source tree.

After creating the schema, it executes:

```text
infra/database/seed.sql
```

The seed creates:

- Endpoint `1001`
- Authentication object `1001`
- AOR `1001`
- Endpoint `2001`
- Authentication object `2001`
- AOR `2001`
- Queue `support`

## Common problems

### Docker uses a Docker Desktop credential helper

Error:

```text
docker-credential-desktop: executable file not found
```

Check:

```bash
cat ~/.docker/config.json
```

Remove stale Docker Desktop settings such as:

```json
"credsStore": "desktop"
```

Then use:

```bash
docker context use default
```

### Migration container cannot find Alembic

Error:

```text
alembic: command not found
```

Ensure the Asterisk Dockerfile installs:

```text
alembic
```

Then rebuild:

```bash
docker compose build --no-cache migrate
```

### Old migration logs still show a previous failure

Remove and recreate the migration container:

```bash
docker compose rm -sf migrate
docker compose up --no-deps --force-recreate migrate
```

### Docker Compose cannot find the configuration file

Error:

```text
no configuration file provided: not found
```

Run commands from the repository root, where `compose.yaml` is located.

### Softphone cannot register

Check:

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show endpoints"
```

Then open the Asterisk CLI:

```bash
docker compose exec asterisk asterisk -rvvv
```

Retry the registration and inspect the SIP error.

Confirm that the softphone uses the host LAN IP, not a Docker bridge IP such as `172.17.0.1`.

### Registration works but there is no audio

Verify that UDP ports `10000-10100` are allowed by the firewall.

Also confirm that the endpoint has:

```text
direct_media = no
rtp_symmetric = yes
rewrite_contact = yes
force_rport = yes
```

## Current limitations

The current infrastructure is intended for development and demonstration.

It does not yet provide:

- SIP TLS
- SRTP
- Production secrets management
- Application authentication
- Historical call reporting
- High availability
- Automated backups
- Multiple environments
- Infrastructure as code
- Production monitoring

See [docs/architecture.md](../docs/architecture.md) for the planned production evolution.
