# Asterisk Realtime Queue Platform

A Dockerized VoIP support-queue platform built with Asterisk Realtime, PJSIP, MariaDB, ODBC and Docker Compose.

The current milestone provides a working local telephony environment with two SIP extensions, direct calls, dynamic queue login and a validated queued-call flow.

The next milestone is a local Python client for the Asterisk Manager Interface (AMI). FastAPI will expose live queue operations. A separate Node.js and TypeScript service will later manage persistent Realtime configuration.

## Current status

### Implemented and validated

- Asterisk 22.10.1 built from the official source release
- MariaDB-backed Asterisk Realtime configuration
- PJSIP endpoints, authentication objects and AORs
- ODBC connectivity between Asterisk and MariaDB
- Official Asterisk database migrations through Alembic
- Realtime `support` queue
- Agent extension `1001`
- Caller extension `2001`
- Direct calls between both extensions
- Dynamic agent login and logout
- Queued calls through extension `700`
- Docker Compose orchestration
- AMI restricted to host loopback

## Planned application layer

```mermaid
flowchart TD
    Web["Future React dashboard"] --> Gateway["Future API Gateway"]
    Gateway --> Python["Python / FastAPI"]
    Gateway --> Node["Node.js / TypeScript"]
    Node -->|SQL| DB[("MariaDB Realtime")]
    Python <-->|AMI| PBX["Asterisk 22"]
    PBX -->|ODBC| DB
    Phones["Softphones 1001 and 2001"] <-->|SIP and RTP| PBX
```

Only the softphones, Asterisk and database are part of the current call flow. The first Python client will run on the Linux host and connect to `127.0.0.1:5038`. The dashboard and AWS services can follow independently.

For the complete architecture and technical decisions, see [docs/architecture.md](docs/architecture.md).

## Repository structure

```text
.
├── compose.yaml
├── .env.example
├── README.md
├── docs/
│   └── architecture.md
└── infra/
    ├── README.md
    ├── asterisk/
    │   ├── Dockerfile
    │   ├── config/
    │   └── scripts/
    └── database/
        └── seed.sql
```

Planned additions:

```text
apps/
├── telephony-service/
├── provisioning-service/
└── web/

.github/
└── workflows/
```

## Requirements

- Linux or Ubuntu
- Docker Engine
- Docker Compose v2
- Two SIP softphones

The current Asterisk container uses Docker host networking and is therefore optimized for Linux.

## Start locally

Create the environment file:

```bash
cp .env.example .env
```

Replace the development passwords and secrets in `.env`, then run:

```bash
docker compose up -d --build
```

Check the services:

```bash
docker compose ps -a
```

Expected state:

```text
db          running (healthy)
migrate     exited (0)
asterisk    running
```

The migration container is a one-shot service. `Exited (0)` means the schema and seed completed successfully.

## Validate Realtime and ODBC

```bash
docker compose exec asterisk \
  asterisk -rx "odbc show"

docker compose exec asterisk \
  asterisk -rx "pjsip show endpoints"

docker compose exec asterisk \
  asterisk -rx "pjsip show contacts"

docker compose exec asterisk \
  asterisk -rx "queue show support"
```

## Softphone accounts

Use the Docker host LAN IP as the SIP server.

```text
Port: 5060
Transport: UDP
```

| Role | Extension | Development password |
|---|---:|---|
| Support agent | `1001` | `agent1001` |
| Queue caller | `2001` | `caller2001` |

These credentials are defined in `infra/database/seed.sql` and are intended only for local development.

## Test the call flow

### Direct call

1. Register extension `1001`.
2. Register extension `2001`.
3. Call `2001` from `1001`, or call `1001` from `2001`.

### Queue call

1. From extension `1001`, dial `*45` to join the `support` queue.
2. From extension `2001`, dial `700`.
3. Asterisk places `2001` in the queue.
4. Extension `1001` rings.
5. Answer the call on extension `1001`.
6. Dial `*46` from `1001` to leave the queue.

The `*45` and `*46` routes are temporary infrastructure-test mechanisms. The planned application layer will use AMI actions such as:

- `QueueAdd`
- `QueueRemove`
- `QueuePause`
- `QueueStatus`

## Useful commands

Follow Asterisk logs:

```bash
docker compose logs -f asterisk
```

Open the Asterisk CLI:

```bash
docker compose exec asterisk asterisk -rvvv
```

Inspect registered contacts:

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show contacts"
```

Inspect queue state:

```bash
docker compose exec asterisk \
  asterisk -rx "queue show support"
```

Inspect active channels:

```bash
docker compose exec asterisk \
  asterisk -rx "core show channels verbose"
```

## Networking

Asterisk uses Docker host networking to reduce SIP and RTP issues caused by an additional Docker NAT layer.

MariaDB remains in the Compose bridge network and is published only on:

```text
127.0.0.1:3307
```

Current ports:

| Port | Protocol | Purpose |
|---:|---|---|
| `5060` | UDP | SIP signaling |
| `10000-10100` | UDP | RTP audio |
| `5038` | TCP | AMI, loopback only |
| `3307` | TCP | MariaDB host mapping, loopback only |

Do not expose AMI or MariaDB directly to the internet.

## Documentation

- [Complete system architecture](docs/architecture.md)
- [Infrastructure setup and troubleshooting](infra/README.md)

## Roadmap

- [x] Dockerized MariaDB
- [x] Dockerized Asterisk
- [x] Official Asterisk Alembic migrations
- [x] ODBC integration
- [x] Realtime PJSIP endpoints
- [x] Realtime support queue
- [x] Softphone registration
- [x] Direct extension calls
- [x] Dynamic queue login and logout
- [x] Queued-call flow
- [ ] Build a Python AMI client and query the support queue
- [ ] Test dynamic membership and pause commands
- [ ] Expose queue operations through FastAPI
- [ ] Add persistent event monitoring and reconnect handling
- [ ] Implement Node.js and TypeScript provisioning routes
- [ ] EventBridge telephony events
- [ ] Event-processing Lambda
- [ ] API Gateway HTTP API
- [ ] API Gateway WebSocket API
- [ ] React agent dashboard
- [ ] Automated tests
- [ ] AWS deployment
- [ ] GitHub Actions CI/CD

## Security notice

This repository currently contains local development credentials and configuration intended for demonstration.

Before deploying:

- Replace all SIP, database and AMI credentials.
- Keep `.env` out of version control.
- Restrict SIP and RTP access.
- Keep AMI and MariaDB private.
- Use HTTPS for public web traffic.
- Store production secrets in an appropriate secrets-management service.

## Project scope

This project is currently a technical demonstration and learning environment. It is not yet a production-ready contact-center platform.