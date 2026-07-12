# System Architecture

## 1. Overview

This project is a Dockerized VoIP support-queue platform built around Asterisk Realtime.

The current infrastructure provides:

- Asterisk 22 with PJSIP
- MariaDB-backed Asterisk Realtime configuration
- ODBC connectivity between Asterisk and MariaDB
- Two test SIP extensions:
  - `1001`: support agent
  - `2001`: queue caller
- One support queue:
  - Queue name: `support`
  - Dial number: `700`
- Temporary agent login and logout dial codes:
  - `*45`: join the queue
  - `*46`: leave the queue
- Asterisk Manager Interface (AMI) configuration for the future Node.js API
- Docker Compose orchestration
- Official Asterisk database migrations through Alembic

The planned application layer will add:

- A Node.js and TypeScript API
- AMI-based queue control and event processing
- A React dashboard
- WebSocket updates for live queue information
- AWS deployment
- CI/CD with GitHub Actions

---

## 2. Goals

The project demonstrates an end-to-end VoIP queue workflow:

1. SIP extensions are stored in MariaDB.
2. Asterisk loads their configuration through Realtime and ODBC.
3. Softphones register with Asterisk using PJSIP.
4. An employee logs extension `1001` into the support queue.
5. Extension `2001` calls queue number `700`.
6. Asterisk places the caller in the `support` queue.
7. Asterisk rings the available agent.
8. The agent answers the queued call.
9. The future API receives queue events through AMI.
10. The future React application displays live queue state.

This project is intended as a technical demonstration. It is not yet a production-ready contact-center platform.

---

## 3. High-level architecture

```mermaid
flowchart LR
    Agent["Zoiper Agent<br/>Extension 1001"]
    Caller["Zoiper Caller<br/>Extension 2001"]

    subgraph Host["Docker Host / AWS EC2"]
        Asterisk["Asterisk 22<br/>PJSIP + app_queue + AMI"]
        Database[("MariaDB<br/>Asterisk Realtime")]
        Migration["Migration Container<br/>Alembic + seed.sql"]

        API["Node.js API<br/>(planned)"]
        Web["React Dashboard<br/>(planned)"]
    end

    Agent <-->|"SIP 5060 / RTP 10000-10100"| Asterisk
    Caller <-->|"SIP 5060 / RTP 10000-10100"| Asterisk

    Asterisk <-->|"ODBC"| Database
    Migration -->|"Create schema and seed data"| Database

    API <-->|"AMI 5038"| Asterisk
    API <-->|"SQL"| Database
    Web <-->|"REST + WebSocket"| API
```

---

## 4. Current repository structure

```text
.
├── .env.example
├── compose.yaml
├── README.md
├── docs/
│   └── architecture.md
└── infra/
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

The planned monorepo structure will add:

```text
apps/
├── api/
└── web/

.github/
└── workflows/
```

---

## 5. Docker Compose services

The root [`compose.yaml`](../compose.yaml) defines three services:

| Service | Responsibility | Lifecycle |
|---|---|---|
| `db` | Runs MariaDB and stores Asterisk Realtime configuration | Long-running |
| `migrate` | Creates the Asterisk schema and inserts development data | One-shot |
| `asterisk` | Runs SIP, RTP, queues, dialplan, ODBC and AMI | Long-running |

### 5.1 Database service

The `db` service uses MariaDB 11.4.

```yaml
db:
  image: mariadb:11.4
```

It creates the database and application user from environment variables:

```text
MARIADB_ROOT_PASSWORD
MARIADB_DATABASE
MARIADB_USER
MARIADB_PASSWORD
```

Database files are stored in the `mariadb-data` named volume:

```yaml
volumes:
  - mariadb-data:/var/lib/mysql
```

The data therefore survives:

```bash
docker compose down
```

It is deleted by:

```bash
docker compose down -v
```

MariaDB listens on port `3306` inside its container. It is published only on the host loopback interface:

```yaml
ports:
  - "127.0.0.1:3307:3306"
```

This mapping allows the host-networked Asterisk container to access MariaDB through:

```text
127.0.0.1:3307
```

It does not expose MariaDB to other devices on the LAN.

### 5.2 Migration service

The `migrate` service uses the Asterisk image but replaces its normal entrypoint:

```yaml
entrypoint: ["/opt/asterisk/bin/migrate.sh"]
```

Its responsibilities are:

1. Wait for MariaDB to become healthy.
2. Run the official Asterisk Alembic migrations.
3. Create tables such as:
   - `ps_endpoints`
   - `ps_auths`
   - `ps_aors`
   - `queues`
   - `queue_members`
4. Execute [`infra/database/seed.sql`](../infra/database/seed.sql).
5. Exit with status code `0`.

A successful migration container is expected to stop:

```text
migrate  Exited (0)
```

This is normal because it is a one-shot initialization task.

Inside the default Compose network, the migration service reaches MariaDB through:

```text
db:3306
```

### 5.3 Asterisk service

The `asterisk` service uses host networking:

```yaml
network_mode: host
```

This allows Asterisk to bind directly to the host network interfaces. For example, if the host address is `10.0.0.180`, the SIP server is available at:

```text
10.0.0.180:5060/UDP
```

Host networking reduces SIP and RTP problems caused by an extra Docker NAT layer.

Because Asterisk uses the host network, it accesses MariaDB through the published host port:

```text
127.0.0.1:3307
```

The distinction is:

| Process | Database address |
|---|---|
| Migration container | `db:3306` |
| Asterisk with host networking | `127.0.0.1:3307` |

Asterisk starts only after:

1. MariaDB is healthy.
2. The migration service has completed successfully.

---

## 6. Startup sequence

```mermaid
sequenceDiagram
    participant Docker as Docker Compose
    participant DB as MariaDB
    participant Migration as Migration Container
    participant Asterisk as Asterisk

    Docker->>DB: Start database
    DB-->>Docker: Health check succeeds

    Docker->>Migration: Start one-shot migration
    Migration->>DB: Run Alembic upgrade
    Migration->>DB: Execute seed.sql
    Migration-->>Docker: Exit code 0

    Docker->>Asterisk: Start Asterisk
    Asterisk->>DB: Open ODBC connection
    DB-->>Asterisk: Connection available
    Asterisk->>Asterisk: Load PJSIP, queue and dialplan modules
```

---

## 7. Asterisk image

[`infra/asterisk/Dockerfile`](../infra/asterisk/Dockerfile) builds Asterisk from source on Debian Bookworm.

### 7.1 Main build components

The image includes:

- Asterisk 22
- Bundled PJProject
- MariaDB client
- MariaDB ODBC driver
- UnixODBC
- Alembic
- SQLAlchemy
- PyMySQL
- Compilation dependencies

The Dockerfile enables the modules required by the project:

```text
app_queue
chan_pjsip
res_odbc
res_config_odbc
```

### 7.2 Module responsibilities

| Module | Responsibility |
|---|---|
| `chan_pjsip` | SIP endpoint registration and call handling |
| `app_queue` | Queue applications and agent distribution |
| `res_odbc` | ODBC connection management |
| `res_config_odbc` | Realtime configuration retrieval through ODBC |

### 7.3 Entrypoint

The default image entrypoint is:

```text
/opt/asterisk/bin/docker-entrypoint.sh
```

The migration service overrides it with:

```text
/opt/asterisk/bin/migrate.sh
```

---

## 8. Database migration and seed process

### 8.1 Official Asterisk schema

[`infra/asterisk/scripts/migrate.sh`](../infra/asterisk/scripts/migrate.sh) uses the migration files included in the Asterisk source tree:

```text
/usr/src/asterisk/contrib/ast-db-manage
```

Alembic upgrades the database to the latest schema revision:

```bash
alembic -c /tmp/asterisk-config.ini upgrade head
```

The migration image must include the `alembic` command-line package in addition to the Python libraries.

### 8.2 Development seed

After the schema is created, the script runs:

```text
infra/database/seed.sql
```

The seed creates or updates:

- AOR `1001`
- Authentication object `1001`
- Endpoint `1001`
- AOR `2001`
- Authentication object `2001`
- Endpoint `2001`
- Queue `support`

The statements use `ON DUPLICATE KEY UPDATE`, allowing the seed to be executed more than once without creating duplicate objects.

### 8.3 Credentials

Current local development credentials are:

| Purpose | Extension | Password |
|---|---:|---|
| Support agent | `1001` | `agent1001` |
| Queue caller | `2001` | `caller2001` |

These are demonstration credentials and must not be reused in production.

---

## 9. Asterisk Realtime model

Asterisk Realtime allows configuration objects to be loaded from an external data source instead of being declared entirely in static configuration files.

In this project:

- Static files define global infrastructure.
- MariaDB stores extension and queue objects.
- ODBC connects Asterisk to MariaDB.
- Realtime maps Asterisk configuration families to database tables.
- Sorcery tells PJSIP to load endpoint objects from those Realtime families.

### 9.1 Static configuration

The following remain file-based:

- PJSIP UDP transport
- Dialplan routes
- ODBC connection definition
- Realtime table mappings
- AMI user
- RTP port range
- Module loading
- Logging

### 9.2 Database-backed configuration

The following are loaded from MariaDB:

- PJSIP endpoints
- PJSIP authentication objects
- PJSIP AORs
- Queue definitions
- Persistent Realtime queue-member records

### 9.3 Runtime state

Asterisk Realtime configuration must not be confused with current operational state.

The database defines configuration, while Asterisk maintains live state such as:

- Registered SIP contacts
- Active channels
- Current calls
- Waiting callers
- Agent status
- Dynamic queue memberships
- Queue statistics

The future Node.js API will retrieve live state and events through AMI.

---

## 10. ODBC configuration chain

The ODBC connection has several layers:

```mermaid
flowchart TD
    PJSIP["PJSIP / Queue Module"]
    Sorcery["sorcery.conf"]
    Realtime["Realtime Family"]
    ExtConfig["extconfig.conf"]
    ResODBC["res_odbc.conf"]
    DSN["odbc.ini DSN"]
    Driver["MariaDB ODBC Driver"]
    DB[("MariaDB")]

    PJSIP --> Sorcery
    Sorcery --> Realtime
    Realtime --> ExtConfig
    ExtConfig --> ResODBC
    ResODBC --> DSN
    DSN --> Driver
    Driver --> DB
```

### 10.1 `odbc.ini.template`

[`infra/asterisk/config/odbc.ini.template`](../infra/asterisk/config/odbc.ini.template) defines the UnixODBC Data Source Name:

```ini
[asterisk]
Driver = MariaDB Unicode
Server = ${DB_HOST}
Port = ${DB_PORT}
Database = ${MARIADB_DATABASE}
User = ${MARIADB_USER}
Password = ${MARIADB_PASSWORD}
```

The DSN is named `asterisk`.

### 10.2 `res_odbc.conf.template`

[`infra/asterisk/config/res_odbc.conf.template`](../infra/asterisk/config/res_odbc.conf.template) creates an Asterisk ODBC connection class:

```ini
[asterisk]
enabled => yes
dsn => asterisk
pre-connect => yes
sanitysql => select 1
max_connections => 5
```

`pre-connect => yes` establishes the connection during startup.

`sanitysql => select 1` provides a simple connection check.

### 10.3 `extconfig.conf`

[`infra/asterisk/config/extconfig.conf`](../infra/asterisk/config/extconfig.conf) maps Asterisk Realtime families to MariaDB tables:

```ini
ps_endpoints => odbc,asterisk,ps_endpoints
ps_auths => odbc,asterisk,ps_auths
ps_aors => odbc,asterisk,ps_aors
queues => odbc,asterisk,queues
queue_members => odbc,asterisk,queue_members
```

The format is:

```text
family => driver,connection,table
```

For example:

```text
ps_endpoints
→ ODBC driver
→ Asterisk ODBC connection "asterisk"
→ MariaDB table "ps_endpoints"
```

### 10.4 `sorcery.conf`

[`infra/asterisk/config/sorcery.conf`](../infra/asterisk/config/sorcery.conf) tells PJSIP to use the mapped Realtime families:

```ini
[res_pjsip]
endpoint=realtime,ps_endpoints
auth=realtime,ps_auths
aor=realtime,ps_aors
```

The complete endpoint lookup path is:

```text
PJSIP
→ Sorcery endpoint object
→ Realtime family ps_endpoints
→ ODBC mapping
→ MariaDB ps_endpoints table
```

---

## 11. PJSIP architecture

### 11.1 Static transport

[`infra/asterisk/config/pjsip.conf`](../infra/asterisk/config/pjsip.conf) defines only global behavior and the UDP transport:

```ini
[transport-udp]
type=transport
protocol=udp
bind=0.0.0.0:5060
```

The SIP extensions are not declared in this file. They are loaded from MariaDB.

### 11.2 Endpoint object

A PJSIP endpoint defines call behavior.

Relevant fields include:

| Field | Purpose |
|---|---|
| `id` | Endpoint identifier |
| `transport` | SIP transport |
| `aors` | Associated AOR |
| `auth` | Associated authentication object |
| `context` | Dialplan context for originated calls |
| `allow` | Allowed codecs |
| `direct_media` | Whether media may bypass Asterisk |
| `dtmf_mode` | DTMF transport method |
| `force_rport` | NAT compatibility |
| `rewrite_contact` | NAT contact rewriting |
| `rtp_symmetric` | Symmetric RTP handling |
| `callerid` | Displayed caller identity |

Both test endpoints use:

```text
context = internal
direct_media = no
dtmf_mode = rfc4733
allow = ulaw,alaw
```

`direct_media = no` keeps Asterisk in the audio path, which is useful for queues, recording, monitoring and NAT handling.

### 11.3 Authentication object

The `ps_auths` table stores SIP authentication data.

For extension `1001`:

```text
auth_type = userpass
username = 1001
password = agent1001
```

### 11.4 AOR object

AOR means Address of Record.

The `ps_aors` record controls registration contacts.

Current settings include:

```text
max_contacts = 1
remove_existing = yes
qualify_frequency = 30
```

This means:

- One active softphone contact is allowed per extension.
- A new registration replaces the previous contact.
- Asterisk periodically checks whether the contact is reachable.

---

## 12. SIP registration flow

```mermaid
sequenceDiagram
    participant Zoiper
    participant Asterisk
    participant Realtime as Realtime/ODBC
    participant DB as MariaDB

    Zoiper->>Asterisk: SIP REGISTER for 1001
    Asterisk->>Realtime: Load endpoint 1001
    Realtime->>DB: Query ps_endpoints
    DB-->>Realtime: Endpoint configuration

    Asterisk->>Realtime: Load auth 1001
    Realtime->>DB: Query ps_auths
    DB-->>Realtime: Authentication data

    Asterisk->>Realtime: Load AOR 1001
    Realtime->>DB: Query ps_aors
    DB-->>Realtime: AOR configuration

    Asterisk->>Zoiper: Authentication challenge
    Zoiper->>Asterisk: Authenticated REGISTER
    Asterisk-->>Zoiper: 200 OK
```

The current working registrations can be inspected with:

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show contacts"
```

---

## 13. Dialplan

[`infra/asterisk/config/extensions.conf`](../infra/asterisk/config/extensions.conf) defines the `internal` dialplan context.

Both Realtime endpoints are assigned to this context.

### 13.1 Direct extension calls

```ini
exten => _XXXX,1,NoOp(Calling Realtime PJSIP extension ${EXTEN})
 same => n,Dial(PJSIP/${EXTEN},30)
 same => n,Hangup()
```

`_XXXX` matches any four-digit number.

For example, when `1001` calls `2001`:

```text
Dial(PJSIP/2001,30)
```

Asterisk loads endpoint `2001`, locates its current registered contact and rings it for up to 30 seconds.

### 13.2 Queue entry point

```ini
exten => 700,1,NoOp(Entering support queue)
 same => n,Answer()
 same => n,Queue(support,r,,,60)
 same => n,Hangup()
```

When extension `2001` calls `700`:

1. Asterisk answers.
2. The caller enters queue `support`.
3. The `r` option provides ringback.
4. The queue application runs for up to 60 seconds.
5. Asterisk hangs up after the queue application ends.

### 13.3 Temporary agent login

```ini
exten => *45,1,NoOp(Queue login for ${CALLERID(num)})
 same => n,AddQueueMember(
   support,
   PJSIP/${CALLERID(num)},
   0,
   ,
   PJSIP/${CALLERID(num)}
 )
 same => n,Hangup()
```

When extension `1001` dials `*45`, Asterisk adds:

```text
PJSIP/1001
```

as a dynamic member of queue `support`.

The state interface is also `PJSIP/1001`, allowing the queue to track whether the endpoint is available or in use.

### 13.4 Temporary agent logout

```ini
exten => *46,1,NoOp(Queue logout for ${CALLERID(num)})
 same => n,RemoveQueueMember(
   support,
   PJSIP/${CALLERID(num)}
 )
 same => n,Hangup()
```

These dial codes are intended only for infrastructure validation.

The planned API will replace them with AMI actions:

- `QueueAdd`
- `QueueRemove`
- `QueuePause`

---

## 14. Queue configuration

The `support` queue is stored in the `queues` Realtime table.

### 14.1 Current queue behavior

| Field | Value | Meaning |
|---|---:|---|
| `name` | `support` | Queue identifier |
| `strategy` | `ringall` | Ring all available agents |
| `timeout` | `15` | Ring each attempt for 15 seconds |
| `retry` | `3` | Wait 3 seconds before retrying |
| `wrapuptime` | `5` | Wait 5 seconds after an agent call |
| `ringinuse` | `no` | Do not call an agent already in use |
| `autofill` | `yes` | Distribute multiple waiting calls efficiently |
| `maxlen` | `0` | No configured queue-length limit |
| `servicelevel` | `60` | Service-level target of 60 seconds |
| `joinempty` | `yes` | Allow callers to enter without agents |
| `leavewhenempty` | `no` | Keep callers waiting if no agents are available |
| `reportholdtime` | `yes` | Report hold time |
| `timeoutrestart` | `yes` | Restart timeout when member state changes |

### 14.2 Global queue configuration

[`infra/asterisk/config/queues.conf`](../infra/asterisk/config/queues.conf) contains:

```ini
[general]
persistentmembers=yes
autofill=yes
shared_lastcall=no
```

`persistentmembers=yes` allows dynamic queue memberships to survive an Asterisk restart through Asterisk's internal database.

This is distinct from the MariaDB `queue_members` Realtime table.

The current `*45` flow creates a dynamic runtime member. It does not directly insert a row into `queue_members`.

---

## 15. Queue-call flow

```mermaid
sequenceDiagram
    participant Agent as Zoiper 1001
    participant Caller as Zoiper 2001
    participant Asterisk
    participant DB as MariaDB Realtime

    Agent->>Asterisk: Dial *45
    Asterisk->>Asterisk: Add PJSIP/1001 to support

    Caller->>Asterisk: Dial 700
    Asterisk->>DB: Load queue support
    DB-->>Asterisk: Queue configuration

    Asterisk->>Asterisk: Add caller to waiting queue
    Asterisk->>Agent: Ring PJSIP/1001
    Agent->>Asterisk: Answer
    Asterisk->>Caller: Bridge audio
    Asterisk->>Agent: Bridge audio
```

The current validated scenario is:

```text
1001 joins support
→ 2001 calls 700
→ 2001 waits in support
→ Asterisk rings 1001
→ 1001 answers
```

---

## 16. RTP and media

[`infra/asterisk/config/rtp.conf`](../infra/asterisk/config/rtp.conf) defines:

```ini
rtpstart=10000
rtpend=10100
strictrtp=yes
icesupport=no
```

SIP signaling uses:

```text
UDP 5060
```

Voice media uses:

```text
UDP 10000-10100
```

`strictrtp=yes` helps Asterisk learn and validate the media source.

ICE is disabled because the current environment uses standard SIP softphones on the local network rather than browser-based WebRTC.

---

## 17. Module loading

[`infra/asterisk/config/modules.conf`](../infra/asterisk/config/modules.conf) uses automatic module loading:

```ini
autoload=yes
```

The ODBC modules are preloaded:

```ini
preload => res_odbc.so
preload => res_config_odbc.so
```

This ensures database connectivity and Realtime mapping are available before dependent modules request database-backed objects.

---

## 18. Logging

[`infra/asterisk/config/logger.conf`](../infra/asterisk/config/logger.conf) defines:

- Console logs
- Debug logs
- General message logs

The console includes:

```text
notice
warning
error
verbose
```

Asterisk runs in the foreground with verbose output:

```bash
asterisk -f -vvv
```

Docker therefore captures the Asterisk console output.

Useful commands include:

```bash
docker compose logs -f asterisk
```

and:

```bash
docker compose exec asterisk asterisk -rvvv
```

---

## 19. Asterisk Manager Interface

[`infra/asterisk/config/manager.conf.template`](../infra/asterisk/config/manager.conf.template) configures AMI.

AMI will be the primary integration interface between Asterisk and the Node.js API.

### 19.1 Current AMI listener

```ini
enabled=yes
port=5038
bindaddr=127.0.0.1
```

AMI is bound only to loopback and is not publicly exposed.

Access is restricted to:

```text
127.0.0.1
```

### 19.2 Credentials

AMI credentials come from environment variables:

```text
AMI_USERNAME
AMI_SECRET
```

The Docker entrypoint renders the final `manager.conf` with `envsubst`.

### 19.3 Planned API actions

The Node.js API will use actions such as:

- `QueueStatus`
- `QueueAdd`
- `QueueRemove`
- `QueuePause`

### 19.4 Planned AMI events

The API will process events such as:

- `QueueCallerJoin`
- `QueueCallerLeave`
- `QueueMemberAdded`
- `QueueMemberRemoved`
- `QueueMemberPause`
- `QueueMemberStatus`
- `AgentCalled`
- `AgentConnect`
- `AgentComplete`
- `AgentRingNoAnswer`

### 19.5 Planned runtime model

```mermaid
flowchart LR
    AMI["Asterisk AMI Events"]
    Service["Node.js Queue State Service"]
    State["Normalized In-memory State"]
    WS["WebSocket Gateway"]
    React["React Dashboard"]

    AMI --> Service
    Service --> State
    State --> WS
    WS --> React
```

The API should normalize AMI data rather than exposing raw AMI messages directly to the frontend.

---

## 20. Planned API architecture

The API will be added under:

```text
apps/api
```

Recommended technology:

- Node.js
- TypeScript
- Express or Fastify
- AMI client
- WebSocket server
- MariaDB client
- Runtime validation
- Structured logging

### 20.1 Responsibilities

The API will:

1. Create and manage Realtime extensions.
2. Validate employee and extension data.
3. Log agents into queues.
4. Log agents out of queues.
5. Pause and resume agents.
6. Request queue snapshots.
7. Process AMI events.
8. Normalize queue state.
9. Broadcast updates to React.

### 20.2 Proposed endpoints

```text
GET    /api/health
GET    /api/extensions
POST   /api/extensions

GET    /api/queues
GET    /api/queues/:queue/status

POST   /api/queues/:queue/members/login
DELETE /api/queues/:queue/members/:extension

POST   /api/queues/:queue/members/:extension/pause
POST   /api/queues/:queue/members/:extension/resume

WS     /ws/queues
```

### 20.3 Extension provisioning transaction

Creating an extension requires coordinated inserts into:

```text
ps_aors
ps_auths
ps_endpoints
```

The API should execute these inserts in a database transaction. If any insert fails, all changes should be rolled back.

---

## 21. Planned frontend architecture

The React application will be added under:

```text
apps/web
```

The first dashboard will display:

### Agent information

- Employee name
- Extension
- Registration status
- Queue membership
- Current state
- Pause state
- Calls answered
- Login duration

### Queue information

- Queue name
- Strategy
- Waiting callers
- Available agents
- Busy agents
- Paused agents
- Longest waiting time

### Waiting caller information

- Caller ID
- Queue position
- Waiting duration
- Current status

### Actions

- Log in
- Log out
- Pause
- Resume

The frontend will use:

- REST for initial state and commands
- WebSocket for live state updates

---

## 22. Networking and ports

| Port | Protocol | Component | Purpose |
|---:|---|---|---|
| `5060` | UDP | Asterisk | SIP signaling |
| `10000-10100` | UDP | Asterisk | RTP audio |
| `5038` | TCP | Asterisk | AMI, loopback only |
| `3307` | TCP | MariaDB mapping | Host-only database access |
| `3306` | TCP | MariaDB container | Internal database port |

For local testing, the phone and computer must be on the same local network.

For AWS deployment:

- SIP and RTP should be restricted wherever possible.
- AMI must remain private.
- MariaDB must remain private.
- SSH must be restricted to trusted IP addresses.
- Public web traffic should be served through HTTPS.

---

## 23. Environment rendering

The entrypoint script copies static configuration files into `/etc/asterisk`.

It renders templates using `envsubst`:

```text
manager.conf.template
odbc.ini.template
res_odbc.conf.template
```

This keeps environment-specific credentials out of the committed final configuration files.

The real `.env` file must not be committed.

Only `.env.example` should be public.

---

## 24. Architectural decisions

### 24.1 Monorepo

The project uses a monorepo because the API, frontend, Asterisk configuration, database initialization and deployment pipeline are parts of one deployable product.

Benefits include:

- One repository for recruiters and contributors
- One local setup command
- Shared documentation
- Coordinated releases
- Simpler CI/CD
- Easier end-to-end testing

### 24.2 Asterisk host networking

Host networking was selected because SIP and RTP are sensitive to NAT and port rewriting.

Benefits:

- Direct binding to host port `5060`
- Simpler RTP range handling
- Easier local softphone registration
- Fewer Docker NAT issues

Trade-off:

- Reduced network isolation
- Linux-specific behavior
- Potential host-port conflicts

### 24.3 MariaDB in a bridge network

MariaDB remains isolated in the Compose network and is published only on loopback.

Benefits:

- Database is not exposed to the LAN
- Persistent Docker volume
- Easy access for host-networked Asterisk
- Easy access for the migration service

### 24.4 Realtime configuration with static routing

PJSIP endpoints and the queue are database-backed, while the dialplan remains static.

This balances:

- Dynamic provisioning
- Simpler routing
- Lower implementation risk
- Faster demonstration delivery

A fully database-backed dialplan is not required for the current use case.

### 24.5 AMI for application control

AMI is planned for:

- Queue membership management
- Queue status
- Agent state
- Queue events

ARI is not currently required because the project does not need low-level media, bridge or playback control.

---

## 25. Current limitations

The current version has the following limitations:

- No Node.js API yet
- No React dashboard yet
- No application authentication
- No authorization model
- No historical call reporting
- No CDR application database
- No TLS for SIP
- No SRTP media encryption
- Demo SIP credentials are stored in `seed.sql`
- AMI permissions are broad for development
- The generic `_XXXX` dialplan pattern accepts any four-digit destination
- Any registered extension can use `*45` and `*46`
- Queue login is currently controlled from the softphone
- The migration connection URL requires careful handling of special characters
- Asterisk is compiled from source, making clean image builds slower
- The setup is optimized for Linux because of host networking

---

## 26. Production evolution

A production version should consider:

- RDS or a dedicated private MariaDB instance
- Secrets Manager or Parameter Store
- SIP TLS
- SRTP
- Strong generated SIP credentials
- Restricted AMI permissions
- Private networking for AMI and database traffic
- HTTPS reverse proxy
- JWT or session-based authentication
- Role-based authorization
- Audit logs
- CDR and queue event persistence
- Monitoring and alerting
- Backup and disaster recovery
- Rate limiting
- Input validation
- Multiple queues and agents
- Infrastructure as code
- Automated deployment rollback

---

## 27. Operational commands

### Start the environment

```bash
docker compose up -d --build
```

### View service status

```bash
docker compose ps -a
```

### Follow Asterisk logs

```bash
docker compose logs -f asterisk
```

### Open the Asterisk CLI

```bash
docker compose exec asterisk asterisk -rvvv
```

### Check ODBC

```bash
docker compose exec asterisk \
  asterisk -rx "odbc show"
```

### Check PJSIP endpoints

```bash
docker compose exec asterisk \
  asterisk -rx "pjsip show endpoints"
```

### Check registered contacts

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

### Stop the environment

```bash
docker compose down
```

### Delete all local database data

```bash
docker compose down -v
```

The last command is destructive and requires the migration and seed process to run again on the next startup.

---

## 28. Validated behavior

The following behavior has been manually validated:

- Docker Compose starts MariaDB, migration and Asterisk services.
- The official Asterisk schema migrations complete successfully.
- Asterisk connects to MariaDB through ODBC.
- Realtime PJSIP endpoints `1001` and `2001` are loaded.
- Zoiper registers both extensions.
- A direct call between `1001` and `2001` works.
- Extension `1001` can join queue `support` by dialing `*45`.
- Extension `2001` can call queue number `700`.
- Asterisk rings extension `1001`.
- The agent can answer the queued call.
- Extension `1001` can leave the queue by dialing `*46`.

---

## 29. Roadmap

- [x] Dockerized MariaDB
- [x] Dockerized Asterisk
- [x] Official Asterisk Alembic migrations
- [x] ODBC connection
- [x] Realtime PJSIP endpoints
- [x] Realtime support queue
- [x] Softphone registration
- [x] Direct extension calls
- [x] Dynamic queue login and logout
- [x] Queued call flow
- [ ] Node.js and TypeScript API
- [ ] AMI connection service
- [ ] Queue status endpoint
- [ ] Agent login and logout endpoints
- [ ] Agent pause and resume endpoints
- [ ] AMI event normalization
- [ ] WebSocket event delivery
- [ ] React agent dashboard
- [ ] Automated tests
- [ ] AWS EC2 deployment
- [ ] GitHub Actions CI
- [ ] GitHub Actions deployment workflow
