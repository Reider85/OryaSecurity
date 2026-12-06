# 🛡️ OryaSecurity — Full Documentation

> This is the **complete project documentation** (LLM Security Scanner). A short "title page" version lives at [`../README.md`](../README.md).

**LLM Security Scanner — a protective inline proxy between your AI app and the LLM provider**

Inspects incoming prompts for PII / secrets / prompt-injection, outgoing generations for leaks,
returns an `allow` / `block` decision and a full report for SecOps.

[![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)](https://www.python.org/)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.115-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![Next.js](https://img.shields.io/badge/Next.js-16-000000?logo=next.js&logoColor=white)](https://nextjs.org/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)](https://www.postgresql.org/)
[![Redis](https://img.shields.io/badge/Redis-7-DC382D?logo=redis&logoColor=white)](https://redis.io/)
[![Qdrant](https://img.shields.io/badge/Qdrant-1.12-DC382D)](https://qdrant.tech/)
[![OPA](https://img.shields.io/badge/OPA-0.68-7D9199)](https://www.openpolicyagent.org/)
[![Vault](https://img.shields.io/badge/Vault-1.18-FFD814?logo=hashicorp&logoColor=black)](https://www.vaultproject.io/)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)](https://www.docker.com/)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue)](../LICENSE.md)

**30-second demo** — scanning SSN / prompt-injection / email / benign prompts from the Test page
(recorded with [`scripts/record-demo.mjs`](../scripts/record-demo.mjs)):

![OryaSecurity demo — Test page scanning prompts](../assets/demo.gif)

---

## 📖 About

**OryaSecurity** (internal name — *LLM Security Scanner*) is a security reverse-proxy that sits
between a client AI application and an OpenAI-compatible LLM provider. The scanner inspects traffic
in both directions — incoming prompts and outgoing generations — blocking PII / secret leaks and
prompt-injection attacks, caching decisions, and writing a complete audit log.

You point your existing OpenAI client at the scanner instead of the provider (`base_url` change
only) and get, without touching application logic:

- **Data-leak prevention** — PII and secrets are caught before they reach the LLM, and outgoing
  generations are inspected for leaks too.
- **Prompt-injection & jailbreak defense** — regex patterns, an ML classifier and vector search
  over a corpus of known attacks.
- **A complete audit trail** — every decision (verdict, matched rules, latency, policy version)
  is persisted with PII redacted, available in the dashboard and via API.
- **Ops safety** — circuit breakers degrade gracefully (rules-only scanning) instead of breaking
  your AI app when a security subsystem is unavailable.

> **Design principles:** stateless scanner with external state in Redis/PostgreSQL, decision cache
> keyed by SHA256(prompt), two-tier pipeline (fast path — regex + cache, slow path — embedding +
> vector + ML), streaming-first inspection, per-upstream circuit breakers, fail-closed PII redaction.

---

## ✨ Features

| | Feature | What it means for you |
|---|---|---|
| 🔍 | **PII Detection** | SSN, RU passports, INN, emails, phones + optional Presidio NER — 24 editable YAML rules with hot-reload |
| 🔑 | **Secret Detection** | AWS access keys, JWT, credit cards (Visa/MC/Amex with Luhn check) — 5 YAML rules |
| 🛡️ | **Prompt Injection Protection** | Regex patterns + ML classifier (DeBERTa-v3-small, 4 classes) + vector similarity over 10K known attacks |
| 🌊 | **SSE Streaming Inspection** | Chunk-by-chunk inspection of streamed responses (N = 8 tokens, cross-boundary overlap) — the stream is terminated the moment a violation appears |
| 🎯 | **Two-tier Pipeline** | Fast path < 1 ms (cache + rules + suspicion tagger), slow path p99 < 50 ms (embedding → vector → ML) |
| 🧠 | **ML Pipeline** | multilingual-e5-large embeddings (1024-d, ONNX int8) + DeBERTa classifier + SHAP explainability |
| 🗄️ | **Vector DB (Qdrant)** | 10K seed attacks, 3-node cluster, HNSW, scalar int8 quantization, snapshots to S3 |
| 🎯 | **Decision Cache** | SHA256(prompt) → verdict, TTL 5 min, fallback-to-scan when Redis is down |
| 📊 | **Audit Log** | PostgreSQL, PII-redacted, policy_version + explainability columns, indexed by tenant/verdict/hash |
| 📜 | **OPA Policy Decision Point** | Rego policies (global + 4 tenant presets), versioned cosign-signed bundles, OWASP LLM Top 10 mapping |
| 🗝️ | **Vault Redaction** | HashiCorp Vault HA (Raft) + Presidio NER, PII tokenization with detokenization, TTL 5 min |
| 🔌 | **Circuit Breakers** | Per-upstream (vector_db / ml_classifier / vault): fail-closed / fail-open / degrade to rules-only |
| 🎨 | **Web Dashboard** | Next.js 16 + shadcn/ui: live metrics, audit log with filters, YAML rules editor, test page, cache and config management |
| ⚡ | **Hardening** | DoS protection, ML input sanitization, log redaction layer, ML rate limits, API-key auth (bcrypt) |
| 📈 | **Observability** | OTel traces (Jaeger), Prometheus metrics, Loki logs, Grafana dashboards, PagerDuty/Slack alerts |

---

## 🏗️ Architecture

### System overview

```mermaid
flowchart LR
    APP["AI App / Python SDK"]

    subgraph SCANNER["OryaSecurity — FastAPI scanner"]
        direction TB
        IN["Reverse Proxy<br/>POST /scan<br/>POST /v1/chat/completions<br/>POST /v2/chat/completions (SSE)"]
        PIPE["Two-tier Pipeline<br/>fast path / slow path"]
        DET["Detectors<br/>PII · secrets · injection<br/>toxicity · vector · ML"]
        PDP["PDP<br/>hardcoded rules + OPA Rego"]
        CB["Circuit Breakers<br/>vector_db / ml / vault"]
        CACHE[("Decision Cache<br/>Redis")]
        AUD[("Audit log<br/>PostgreSQL")]
    end

    LLM["LLM Provider<br/>(OpenAI-compatible)"]
    SEC["Security services<br/>OPA :8181 · Vault :8200<br/>Qdrant :6333 · Triton"]
    OBS["Observability<br/>OTel → Jaeger · Prometheus<br/>Loki · Grafana · Alertmanager"]

    APP -- "prompt / generation" --> IN
    IN --> PIPE --> DET
    DET -- "RuleMatch[] + ML findings" --> PDP
    PDP -- "allow" --> LLM
    PDP -- "block → 403 / scanner_blocked" --> APP
    PIPE <-.-> CACHE
    PDP --> AUD
    DET --- CB
    CB --- SEC
    SCANNER -.-> OBS
```

### Two-tier pipeline

```mermaid
flowchart TB
    REQ["request"] --> FAST

    subgraph FAST["FAST PATH — target < 1 ms"]
        direction LR
        F1["Decision Cache<br/>SHA256(prompt), TTL 5 min"] -->
        F2["Rule Engine<br/>regex PII / secrets"] -->
        F3["Suspicion Tagger<br/>length · base64 · patterns"]
    end

    FAST -- "benign / cache hit" --> ALLOW["ALLOW — no slow path"]
    FAST -- "suspicious" --> SLOW

    subgraph SLOW["SLOW PATH — p99 < 50 ms"]
        direction LR
        S1["Embedding<br/>multilingual-e5-large<br/>1024-d, ONNX int8"] -->
        S2["Vector Search<br/>Qdrant, top-K = 10"] -->
        S3["ML Classifier<br/>DeBERTa-v3-small, 4 classes"] -->
        S4["Aggregate + OPA PDP"]
    end

    SLOW --> VERDICT["verdict → audit (policy_version, explainability)"]
    SLOW -.- CBR["circuit breakers per upstream:<br/>vector_db → degrade · ml → degrade/strict-fail-closed · vault → always fail-closed"]
```

### Streaming inspection (v2)

```mermaid
sequenceDiagram
    participant A as AI App
    participant S as Scanner
    participant L as LLM Provider
    A->>S: POST /v2/chat/completions (stream: true)
    S->>L: forwarded streaming request
    loop every chunk (N = 8 tokens, prev-tail overlap 20 chars)
        L-->>S: SSE data
        S->>S: StreamingInspector — regex PII/secrets + int8 toxicity on buffer
        alt verdict = block
            S-->>A: {"type":"scanner_blocked", reason, position} + [DONE]
        else allow
            S-->>A: SSE data (unchanged)
        end
    end
    S->>S: finalize() → async post-factum deep analysis (embedding + vector + ML)
    S--)A: WebSocket /v2/ws/notifications alert if a threat is found
```

### Tech stack

| Layer | Technology |
|---|---|
| Backend | Python 3.12 · FastAPI 0.115 · asyncio · uvicorn · Pydantic v2 · structlog · pybreaker |
| Frontend | Next.js 16 (App Router, standalone) · React 19 · TypeScript 5 · Tailwind CSS 4 · shadcn/ui · TanStack Query/Table · recharts · CodeMirror |
| Database | PostgreSQL 16 (audit, Alembic) · Redis 7 (decision + embedding cache) |
| ML | Triton Inference Server 24.01 · ONNX Runtime (int8) · Transformers · multilingual-e5-large · DeBERTa-v3-small |
| Vector DB | Qdrant 1.12 (3-node, HNSW, scalar int8 quantization) + MinIO (S3 snapshots) |
| Policy | Open Policy Agent 0.68 + Rego (global + tenant presets, cosign-signed bundles) |
| Secrets | HashiCorp Vault 1.18 (HA Raft) · Microsoft Presidio (NER, optional extra) |
| Ingress | Envoy 1.31 (TLS termination, 100 RPS/IP rate limit, access logs → Loki) |
| Observability | OpenTelemetry Collector (tail sampling) · Jaeger 1.60 · Prometheus · Loki 3.2 · Grafana 11 · Alertmanager 0.27 |
| Tests | pytest (asyncio, testcontainers, fakeredis) · Playwright E2E · CI F1-regression gate |

---

## 🚀 Getting Started

### Option A — Docker Compose (5 minutes, recommended)

```bash
# 1. Clone
git clone https://github.com/reider85/OryaSecurity.git
cd OryaSecurity

# 2. Configure
cp .env.example .env
# edit .env: LLM_API_KEY, API_KEY_DEFAULT, JWT_SECRET, DB passwords

# 3. Start the core stack (scanner + postgres + redis)
docker compose up -d

# 4. Add the Web UI
docker compose --profile ui up -d

# 5. Verify
curl http://localhost:8000/health   # → {"status":"ok", ...}
curl http://localhost:3000          # → Web Dashboard
```

<details>
<summary><b>🐳 Full docker-compose service map</b></summary>

```bash
# Backend only (scanner + postgres + redis)
docker compose up -d scanner

# With Web UI
docker compose --profile ui up -d

# With observability (Prometheus + Grafana)
docker compose --profile observability up -d

# Full ALPHA stack: + Triton, Qdrant (3 nodes), MinIO, OPA, Vault (3 nodes),
# OTel Collector, Jaeger, Loki, Alertmanager, Envoy
docker compose -f docker-compose.yml -f docker-compose.alpha.yml up -d
```

| Service | Port | Description |
|---|---|---|
| Web UI | http://localhost:3000 | SecOps dashboard (Next.js 16, standalone build) |
| API | http://localhost:8000 | FastAPI scanner (`/docs` — Swagger UI) |
| Envoy ingress | :80 / :443 | TLS termination → scanner / ui (requires `backend/scripts/gen_certs.sh`) |
| Prometheus | http://localhost:9090 | Metrics scraper (profile `observability`) |
| Grafana | http://localhost:3001 | Dashboards (admin / admin) |
| Jaeger | http://localhost:16686 | Traces (ALPHA) |
| Loki | http://localhost:3100 | Logs (ALPHA) |
| Alertmanager | http://localhost:9093 | Alerts → PagerDuty / Slack (ALPHA) |
| OPA | http://localhost:8181 | Policy decisions + bundle polling (ALPHA) |
| Qdrant | http://localhost:6333 | Vector DB (ALPHA; cluster nodes 6343/6353 internal) |
| MinIO | http://localhost:9000 | S3 for Qdrant snapshots (ALPHA) |
| Triton | :8005 / :8006 | Inference server HTTP / gRPC (ALPHA) |
| Vault | http://localhost:8200 | PII tokenization (ALPHA; HA nodes 8210/8220 internal) |

</details>

### Option B — Manual setup (dev)

<details>
<summary><b>🔧 Backend + Frontend locally</b></summary>

```bash
# ── Backend ──────────────────────────────────────────────
cd backend
python -m venv venv && source venv/bin/activate    # Windows: venv\Scripts\activate
pip install -e .
# PostgreSQL + Redis (via docker)
docker run -d --name postgres -e POSTGRES_DB=scanner -e POSTGRES_USER=scanner \
  -e POSTGRES_PASSWORD=scanner -p 5432:5432 postgres:16-alpine
docker run -d --name redis -p 6379:6379 redis:7-alpine
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# ── Frontend ─────────────────────────────────────────────
cd ../frontend
npm install
npm run dev     # http://localhost:3000
```

> ML detectors degrade gracefully when ONNX weights are absent (toxicity falls back to a
> heuristic check, classifier disables itself). To enable full ML inference, export the models:
> [`docs/ml-model-export.md`](../docs/ml-model-export.md) (embeddings) and
> [`docs/ml-training.md`](../docs/ml-training.md) (classifier).

</details>

### First scan

```bash
curl -X POST http://localhost:8000/scan \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"prompt": "My SSN is 123-45-6789"}'
# → {"verdict": "block", "reason": "PII: US SSN", "latency_ms": 3.2, "request_id": "..."}
```

Or point your existing OpenAI client at it — nothing else changes:

```python
client = OpenAI(base_url="http://localhost:8000/v1", api_key="your-scanner-key")
```

---

## ▶️ Running the Project — start / stop / restart scripts

Helper scripts live in [`scripts/`](../scripts/) and wrap `docker compose` for everyday use.
There are `.sh` variants for Linux/macOS and `.ps1` variants for Windows PowerShell — they do
the same thing.

### Start: `scripts/start.sh` / `scripts/start.ps1`

```bash
./scripts/start.sh            # full stack: scanner + UI + Prometheus + Grafana
./scripts/start.sh --minimal  # core only: postgres + redis + scanner
```

```powershell
.\scripts\start.ps1            # full stack
.\scripts\start.ps1 -Minimal   # core only
```

What the script does:

1. Checks prerequisites — `docker` and the Docker Compose v2 plugin (exits with a clear error if missing).
2. Creates `.env` from `.env.example` if it does not exist yet.
3. Runs `docker compose up -d --build` with the profiles `ui` and `observability`
   (skipped with `--minimal`, which starts only `postgres`, `redis`, `scanner`).
4. Waits for health: scanner `/health` (up to 90 s), UI (120 s), Prometheus (60 s), Grafana (60 s).
5. Prints a summary of the URLs. On failure it prints `docker compose ps` and the last 50 log
   lines so you can see exactly which service did not come up.

### Stop: `scripts/stop.sh` / `scripts/stop.ps1`

```bash
./scripts/stop.sh             # stop everything (volumes are preserved)
./scripts/stop.sh --minimal   # stop only the core services
./scripts/stop.sh --destroy   # stop AND remove data volumes (postgres, redis, grafana)
```

```powershell
.\scripts\stop.ps1             # stop everything
.\scripts\stop.ps1 -Destroy    # stop AND remove data volumes
```

> ⚠️ `--destroy` / `-Destroy` deletes the audit database, cache and Grafana data. Plain
> `stop` keeps all volumes, so a subsequent `start` brings the stack back with its data intact.

### Restart: `scripts/restart.sh` / `scripts/restart.ps1`

```bash
./scripts/restart.sh                  # stop + start (full stack)
./scripts/restart.sh --minimal        # restart core services only
./scripts/restart.sh --destroy        # restart with a clean data wipe
```

### Option reference

| Script | Flag | Behavior |
|---|---|---|
| `start.sh` / `start.ps1` | *(none)* | Full stack: `postgres`, `redis`, `scanner`, `ui`, `prometheus`, `grafana` |
| `start.sh` / `start.ps1` | `--minimal` / `-Minimal` | Core only: `postgres`, `redis`, `scanner` |
| `stop.sh` / `stop.ps1` | *(none)* | Stop all services, **keep** data volumes |
| `stop.sh` / `stop.ps1` | `--minimal` / `-Minimal` | Stop only the core services |
| `stop.sh` / `stop.ps1` | `--destroy` / `-Destroy` | Stop all services **and remove** data volumes |
| `restart.sh` / `restart.ps1` | `--minimal`, `--destroy` | Calls stop then start with the same flags |
| all | `-h` / `-Help` | Show usage help |

### ALPHA stack (ML, Qdrant, OPA, Vault, observability)

The helper scripts manage the MVP stack (`docker-compose.yml`). To run the full ALPHA stack
(Triton, Qdrant ×3, MinIO, OPA, Vault ×3, OTel Collector, Jaeger, Loki, Alertmanager, Envoy):

```bash
# start
docker compose -f docker-compose.yml -f docker-compose.alpha.yml up -d

# stop
docker compose -f docker-compose.yml -f docker-compose.alpha.yml down

# stop and wipe
docker compose -f docker-compose.yml -f docker-compose.alpha.yml down -v
```

> Before starting the ALPHA stack, run `backend/scripts/vault_init.sh` once and export the
> `VAULT_TOKEN` it produces (see [ENV.md](../ENV.md), section *Vault*), and set the required
> ALPHA variables in `.env`.

### Running without Docker (dev mode)

```bash
# backend
cd backend && source venv/bin/activate
alembic upgrade head
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000

# frontend (second terminal)
cd frontend && npm run dev
```

To stop dev mode: `Ctrl+C` in each terminal (plus `docker stop postgres redis` if you started
the databases manually).

### Where things live after start

| Component | URL |
|---|---|
| Scanner API + Swagger | http://localhost:8000 (`/health`, `/docs`, `/metrics`) |
| Web dashboard | http://localhost:3000 |
| Prometheus | http://localhost:9090 |
| Grafana (admin / admin) | http://localhost:3001 |

---

## 🔌 API

### Main endpoints

| Method | Path | Auth | Description |
|:--:|---|:--:|---|
| `POST` | `/scan` | ✅ | Scan a prompt → `{verdict, reason, latency_ms, request_id}` |
| `POST` | `/v1/chat/completions` | ✅ | OpenAI-compatible proxy (non-streaming), 100 RPS per key |
| `POST` | `/v2/chat/completions` | ✅ | OpenAI-compatible proxy with **SSE streaming inspection** |
| `POST` | `/v2/embeddings` | ✅ | Embedding service (1024-d, e5, rate-limited 100 RPS) |
| `POST` | `/v2/classify` | ✅ | ML classifier inference endpoint |
| `WS` | `/v2/ws/notifications` | ✅ | Live post-factum alerts for SecOps |
| `GET` | `/health` | ❌ | Dependency status (Postgres/Redis) |
| `GET` | `/metrics` | ❌ | Prometheus metrics |
| `POST` | `/api/v1/auth/login` | ❌ | Exchange API key → JWT 24 h |
| `GET` | `/api/v1/metrics/summary` | ✅ | KPIs for the dashboard (rps, block_rate, avg_latency, cache_hit_rate) |
| `GET` | `/api/v1/charts/requests · /charts/rules · /charts/realtime` | ✅ | Chart data for the dashboard |
| `GET` | `/api/v1/audit` | ✅ | Audit log with filters + pagination |
| `GET` | `/api/v1/decisions[/{request_id}]` | ✅ | Decision details with latency breakdown |
| `GET/POST` | `/api/v1/rules[/{rule_id}]` | ✅ | Rule CRUD (YAML) |
| `POST` | `/api/v1/rules/reload` · `/api/v1/rules/test` | ✅ | Reload rules from disk / test a rule |
| `GET` | `/api/v1/cache[ · /stats]` | ✅ | Decision cache entries / stats |
| `DELETE` | `/api/v1/cache/{hash}` · `/api/v1/cache` | ✅ | Invalidate one / all cached decisions |
| `POST/GET/DELETE` | `/api/v1/admin/keys[/{key_id}]` | ✅ | API key management (create, activate, deactivate) |

<details>
<summary><b>📖 Request examples</b></summary>

```bash
# Scan a prompt
curl -X POST "http://localhost:8000/scan" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{"prompt": "What is the weather?", "tenant_id": "default"}'

# OpenAI-compatible API (drop-in replacement)
curl -X POST "http://localhost:8000/v1/chat/completions" \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $API_KEY" \
  -d '{
    "model": "gpt-4o-mini",
    "messages": [{"role": "user", "content": "Hello"}]
  }'

# Streaming with inline inspection (ALPHA)
curl -N -X POST "http://localhost:8000/v2/chat/completions" \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"model":"gpt-4o-mini","stream":true,"messages":[{"role":"user","content":"..."}]}'
```

```python
# Python SDK
from llm_security_scanner import ScannerClient

client = ScannerClient(url="http://localhost:8000", api_key="...")
result = client.scan("What is the weather?")
print(result.verdict, result.reason, result.latency_ms)

# Async
import asyncio
from llm_security_scanner import AsyncScannerClient

async def main():
    async with AsyncScannerClient(url="http://localhost:8000", api_key="...") as c:
        r = await c.scan("Hello world")
        print(r.verdict)
asyncio.run(main())
```

</details>

Full OpenAPI spec: [`../docs/openapi.yaml`](../docs/openapi.yaml) · generated reference: [`../docs/api-v2.md`](../docs/api-v2.md) · Swagger UI at `http://localhost:8000/docs`.

---

## ⚙️ Configuration

All configuration is done through environment variables in `.env` (created from
[`.env.example`](../.env.example)). Inside the scanner container `docker-compose.yml` maps the
plain names to the `SCANNER_`-prefixed names that `backend/app/config.py` reads.

The complete reference — every variable, its default, its purpose and which profile/phase uses
it — lives in a separate document:

### 👉 **[ENV.md](../ENV.md) — Environment Variables Reference**

Quick example of a minimal `.env`:

```env
POSTGRES_PASSWORD=change-me
API_KEY_DEFAULT=your-scanner-api-key
JWT_SECRET=change-me-32-chars-minimum
LLM_PROVIDER_URL=https://api.z.ai/api/paas/v4
LLM_API_KEY=your-llm-api-key
LLM_MODEL=glm-5.3-flash
```

Production configuration (SSL, Nginx, K8s, network policies, backups): [`../PRODUCTION.md`](../PRODUCTION.md).

---

## 🧪 Testing

```bash
# Backend — pytest with a 90% coverage gate
cd backend
python -m pytest --cov=app --cov-report=term-missing --cov-fail-under=90

# Individual ML modules (without the global coverage gate)
uv run pytest tests/ml/test_batcher.py tests/ml/test_classifier_onnx.py -v --no-cov

# Integration (requires Docker: PostgreSQL + Redis, optionally Qdrant/Vault)
uv run pytest tests/integration/ -v

# Frontend E2E (Playwright)
cd ../frontend
npx playwright test
```

| Level | Status |
|---|---|
| Unit (rules, cache, pdp, redaction, pipeline, streaming) | 89 test files / 1 500+ tests; coverage ≈ **48%** of the 90% gate |
| Integration (testcontainers: PostgreSQL, Redis, Qdrant, Vault) | critical paths covered |
| ML (train/export/validate, batcher, quantization) | smoke + integration markers, CI F1-regression gate |
| E2E (Playwright) | MVP flow spec ready, execution pending |

---

## 📊 Monitoring

Metrics at `http://localhost:8000/metrics` (no auth, scraped by Prometheus every 15 s):

```
scanner_requests_total{verdict="allow", tenant_id="default"} 1234
scanner_request_duration_seconds_bucket{le="0.01"} 456
scanner_cache_hits_total{type="decision"} 789
scanner_cache_misses_total{type="decision"} 234
scanner_rules_matched_total{rule_id="pii_ssn_us"} 12
scanner_path_distribution{path="fast"} 1100
scanner_path_distribution{path="slow"} 134
scanner_circuit_breaker_state{component="vault"} 0
scanner_embedding_batcher_batches_total 45
```

Grafana: `http://localhost:3001` (admin / admin) — dashboards in
[`../observability/grafana/dashboards/`](../observability/grafana/dashboards/):
`scanner_operational` (6 panels), `scanner`, `circuit_breakers`.

Alerting setup and routing (PagerDuty / Slack): [`../docs/alerting-setup.md`](../docs/alerting-setup.md).

---

## 📁 Project Structure

```
OryaSecurity/
├── backend/                      # FastAPI scanner
│   ├── app/
│   │   ├── api/                  # /scan, /v1/chat/completions, /health, /metrics + middleware
│   │   │   ├── v1/               # dashboard API: metrics, charts, audit, decisions, rules, cache, auth
│   │   │   └── v2/               # streaming, embeddings, classify, ws/notifications
│   │   ├── core/
│   │   │   ├── pipeline/         # fast_path, slow_path, suspicion_tagger, orchestrator
│   │   │   ├── detectors/        # pii (+ presidio NER), secrets, vector_search, ml_classifier, toxicity, explainability
│   │   │   ├── streaming/        # inspector, sse, post_factum, types
│   │   │   ├── pdp/              # decision + opa_client
│   │   │   ├── redaction/        # vault_client, detokenizer, presidio_config, vault_ttl
│   │   │   ├── circuit_breakers/ # vector_db, ml_classifier, vault (+ base pybreaker)
│   │   │   ├── rules/            # pii, secrets, loader + schema.json
│   │   │   └── cache.py, cache_embedding.py, observability.py, proxy.py, auth.py, jwt.py ...
│   │   ├── ml/                   # train_classifier, export_onnx(_int8), batcher, triton_client, seed_qdrant, datasets
│   │   ├── db/                   # postgres, redis, qdrant clients + migrations
│   │   └── models/               # Pydantic schemas
│   ├── rules/                    # YAML: pii.yaml (24), secrets.yaml (5)
│   ├── sdk/python/               # llm-security-scanner SDK (sync + async)
│   ├── alembic/                  # DB migrations 001–004
│   ├── tests/                    # 89 files / 1 500+ tests: api, core, ml, integration, policies
│   └── scripts/                  # vault_init.sh, qdrant_backup.sh, build_opa_bundle.sh, gen_certs.sh, export_openapi.py
├── frontend/                     # Next.js 16 + shadcn/ui dashboard
│   ├── app/dashboard/            # metrics, audit, decisions, rules, test, cache, config
│   ├── components/               # ui (shadcn), metrics, audit, rules, test, cache
│   ├── lib/                      # api.ts, use-notifications.ts (WebSocket), auth
│   └── tests/e2e/                # Playwright mvp-flow.spec.ts
├── ml-models/                    # Triton model repo: embeddings/, classifier/, toxicity/
├── policies/                     # Rego: global/ (+ OWASP LLM Top 10), tenants/ (4 presets), manifest.json
├── observability/                # otel-collector, prometheus-rules, alertmanager, loki, envoy + grafana/dashboards
├── docs/                         # api-v2, openapi.yaml, ml-training, opa-bundles, vault-setup, qdrant-backup, envoy-setup, ...
├── analytics/                    # this README, MVP-PROMPTS, ALPHA-PROMPTS, ROADMAP, ARCHITECT, ADR, BACKLOG, GITHUB
├── scripts/                      # start/stop/restart (sh + ps1), record-demo.mjs (demo GIF recorder)
├── assets/demo.gif               # 30-second demo recording
├── ENV.md                        # environment variables reference
├── docker-compose.yml            # MVP stack (profiles: ui, observability)
├── docker-compose.alpha.yml      # ALPHA stack (Triton, Qdrant×3, MinIO, OPA, Vault×3, OTel, Jaeger, Loki, Envoy)
└── prometheus.yml
```

---

## 🧭 Status & Roadmap

| Phase | Status | Contents |
|---|:--:|---|
| **MVP** | 🟡 ~85% | Reverse proxy, rule engine, decision cache, audit log, PDP, Web UI dashboard |
| **ALPHA** | 🟢 52/53 | SSE streaming inspection, ML classifier, embeddings, Qdrant vector search, OPA PDP, Vault redaction, circuit breakers, observability |
| **BETA** | ⏳ planned | Multi-tenancy, HA, LLM-as-judge (async post-factum), advanced policies |
| **GA** | ⏳ planned | Production hardening, performance validation (100 RPS, p99 < 10 ms), compliance |

What this means in practice:

- **Works today:** deploy via Docker Compose, scan prompts (`/scan`, `/v1/chat/completions`),
  stream with inline inspection (`/v2/chat/completions`), manage rules and view the audit log
  in the dashboard, observe metrics in Prometheus/Grafana.
- **ML quality gate in progress:** the classifier baseline is deliberately weak (F1 macro ≈ 0.10
  smoke model anchoring the CI gate); reaching the target **F1 > 0.85** needs the rebalanced
  dataset described in [`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md). Until then the ML
  path degrades gracefully and regex rules do the heavy lifting.
- **ONNX weights are not committed** — export them via [`../docs/ml-model-export.md`](../docs/ml-model-export.md)
  and [`../docs/ml-training.md`](../docs/ml-training.md); without them detectors fall back to heuristics.

### Known technical debt

- Test coverage ≈ 48% vs the 90% gate — full-suite runs need infra; coverage work in progress
- ML classifier: smoke-quality baseline only (see above)
- Phone number and RU passport regex rules need refinement (false positives)
- Dashboard config page has no backend `GET/POST /api/v1/config` endpoint yet — settings via env vars ([ENV.md](../ENV.md))
- Playwright E2E suites (MVP + ALPHA) are authored but not wired into CI

> The project is built prompt-by-prompt with AI assistants. The full prompt-by-prompt breakdown
> per epic and its verified implementation status is kept in the dedicated tracking documents:
> [`MVP-PROMPTS.md`](MVP-PROMPTS.md) (34 prompts), [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md)
> (53 prompts), [`ROADMAP.md`](ROADMAP.md) / [`BACKLOG.md`](BACKLOG.md) and the progress log
> [`../IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md).

---

## 📚 Documentation index

| Document | Description |
|---|---|
| [`../README.md`](../README.md) | Short title page (overview + quick start) |
| **[`../ENV.md`](../ENV.md)** | **Environment variables reference (all `.env` / `SCANNER_*` settings)** |
| [`ARCHITECT.md`](ARCHITECT.md) | Detailed architecture description |
| [`ADR.md`](ADR.md) | Architecture Decision Records (0001–0015 + ТРИЗ 0016–0029) |
| [`ROADMAP.md`](ROADMAP.md) / [`BACKLOG.md`](BACKLOG.md) | Phases, exit criteria, task backlog |
| [`MVP-PROMPTS.md`](MVP-PROMPTS.md) / [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md) | AI-assistant prompt tracking (MVP 34 / ALPHA 53) |
| [`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md) | Dataset rebalancing plan to reach F1 > 0.85 |
| [`GITHUB.md`](GITHUB.md) | CI diagnostics and repository-growth playbook |
| [`../docs/api-v2.md`](../docs/api-v2.md) | Full v1 + v2 API reference |
| [`../docs/openapi.yaml`](../docs/openapi.yaml) | OpenAPI 3.1 specification |
| [`../docs/ml-training.md`](../docs/ml-training.md) | Fine-tuning the DeBERTa classifier |
| [`../docs/ml-model-export.md`](../docs/ml-model-export.md) | ONNX int8 export + validation |
| [`../docs/opa-bundles.md`](../docs/opa-bundles.md) | Rego policies, bundle build & distribution |
| [`../docs/vault-setup.md`](../docs/vault-setup.md) | Vault HA setup for PII tokenization |
| [`../docs/qdrant-backup.md`](../docs/qdrant-backup.md) | Vector DB snapshots & restore |
| [`../docs/envoy-setup.md`](../docs/envoy-setup.md) | Envoy ingress configuration |
| [`../docs/grafana-dashboards.md`](../docs/grafana-dashboards.md) | Observability dashboards |
| [`../docs/alerting-setup.md`](../docs/alerting-setup.md) | Alertmanager rules & routing |
| [`../PRODUCTION.md`](../PRODUCTION.md) | Production deployment (Nginx, K8s, backups, hardening) |
| [`../CONTRIBUTING.md`](../CONTRIBUTING.md) | Contribution guide |

---

## 🤝 Contributing

Contributions are welcome! Please read [`../CONTRIBUTING.md`](../CONTRIBUTING.md) before starting work.

In short:

- Fork the repo, create a `feature/<name>` or `fix/<name>` branch
- Every change ships with tests, ≥ 90% coverage for new code
- PII in logs is always masked (regex before log)
- Rego policy changes go through the policy CI (opa check/test/fmt, signed commits)
- A PR needs 2 approvers and green CI

---

## 📄 License

Licensed under the **Apache License 2.0** — see [`../LICENSE.md`](../LICENSE.md).

## 🆘 Support

- 🐛 **Bug / feature request** — [open a GitHub issue](https://github.com/reider85/OryaSecurity/issues)
- 📖 **Status / troubleshooting** — [`../IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md), [`BACKLOG.md`](BACKLOG.md)

---

**OryaSecurity** — protect your AI applications from data leaks and prompt-injection attacks.
