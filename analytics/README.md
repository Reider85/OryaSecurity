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

## 📖 Contents

- [About](#-about) — what OryaSecurity is and what problem it solves
- [Features](#-features) — what you get out of the box
- [Architecture](#️-architecture) — how it works inside
- [Running the project](#-running-the-project) — **start, stop, restart, profiles, dev mode**
- [API](#-api) — endpoints and examples
- [Configuration](#️-configuration) — environment variables → [`ENV.md`](../ENV.md)
- [Testing](#-testing) · [Monitoring](#-monitoring) · [Project structure](#-project-structure)
- [Status & Roadmap](#-status--roadmap) · [Documentation index](#-documentation-index)

---

## 📖 About

**OryaSecurity** (internal name — *LLM Security Scanner*) is a security reverse-proxy that sits
between a client AI application and an OpenAI-compatible LLM provider. The scanner inspects traffic
in both directions — incoming prompts and outgoing generations — blocking PII / secret leaks and
prompt-injection attacks, caching decisions, and writing a complete audit log.

**What this gives you in practice:**

- **Your app keeps working as-is.** Point your OpenAI client at the scanner (`base_url` change
  only) or call `POST /scan` directly — the proxy speaks the OpenAI Chat Completions format.
- **Data never leaves uncontrolled.** SSNs, RU passports, e-mails, AWS keys, JWTs and credit cards
  are caught before they reach the provider; LLM answers are checked for the same leaks on the way back.
- **Prompt injection and jailbreaks are blocked** by a three-layer defense: regex patterns, an ML
  classifier and a vector search over 10K known attacks.
- **SecOps sees everything.** Every decision is written to PostgreSQL with PII redacted, plus live
  dashboards (Grafana + Web UI), traces (Jaeger) and alerts (PagerDuty/Slack).
- **The scanner never takes your AI app down.** If Qdrant, ML or Vault are unavailable, per-upstream
  circuit breakers degrade to rules-only scanning instead of failing your traffic.

> **Design principles:** stateless scanner with external state in Redis/PostgreSQL, decision cache keyed by
> SHA256(prompt), two-tier pipeline (fast path — regex + cache, slow path — embedding + vector + ML),
> streaming-first inspection, per-upstream circuit breakers, fail-closed PII redaction.

---

## ✨ Features

| | Feature | What it means for you |
|---|---|---|
| 🔍 | **PII Detection** | US SSN, RU passports, emails, phones + Presidio NER (optional) — 24 editable YAML rules with hot-reload |
| 🔑 | **Secret Detection** | AWS Access Keys, JWT, credit cards (Visa/MC/Amex with Luhn) — 5 YAML rules |
| 🛡️ | **Prompt Injection Protection** | Regex patterns + ML classifier (DeBERTa-v3-small, 4 classes) + vector similarity over known attacks |
| 🌊 | **SSE Streaming Inspection** | Chunked inspection of N=8 tokens with cross-boundary overlap, terminate-on-block, async post-factum analysis |
| 🎯 | **Two-tier Pipeline** | Fast path < 1 ms (cache + rules + suspicion tagger), slow path p99 < 50 ms (embedding → vector → ML) |
| 🧠 | **ML Pipeline** | multilingual-e5-large embeddings (1024-d, ONNX int8) + DeBERTa classifier + SHAP explainability |
| 🗄️ | **Vector DB (Qdrant)** | 10K seed attacks, 3-node cluster, HNSW, scalar int8 quantization, snapshots to S3 |
| 🎯 | **Decision Cache** | SHA256(prompt) → verdict, TTL 5 min, fallback-to-scan when Redis is down |
| 📊 | **Audit Log** | PostgreSQL, PII-redacted, policy_version + explainability columns, indexed by tenant/verdict/hash |
| 📜 | **OPA Policy Decision Point** | Rego policies (global + 4 tenant presets), versioned cosign-signed bundles, OWASP LLM Top 10 mapping |
| 🗝️ | **Vault Redaction** | HashiCorp Vault HA (Raft) + Presidio NER, PII tokenization with detokenization, TTL 5 min |
| 🔌 | **Circuit Breakers** | Per-upstream (vector_db / ml_classifier / vault): fail-closed / fail-open / degrade |
| 🎨 | **Web Dashboard** | Next.js 16 + shadcn/ui: live metrics, audit, decisions, YAML rules editor, test page, cache, config |
| ⚡ | **Hardening** | DoS protection, ML input sanitization, log redaction layer, ML rate limits, API-key auth (bcrypt) |
| 📈 | **Observability** | OTel (OTLP, tail sampling) → Jaeger + Prometheus + Loki + Grafana + Alertmanager (PagerDuty/Slack) |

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

## 🚀 Running the project

### Prerequisites

- **Docker Desktop** (macOS/Windows) or **Docker Engine + Compose v2 plugin** (Linux) — this is all
  you need for the standard run.
- Only for manual dev mode: Python 3.12, Node.js 20+, local PostgreSQL 16 and Redis 7.

### Step 1 — configure

```bash
git clone https://github.com/reider85/OryaSecurity.git
cd OryaSecurity
cp .env.example .env
```

Edit `.env` and set at minimum:

| Variable | Why |
|---|---|
| `LLM_API_KEY` | key of your LLM provider (the proxy forwards it upstream) |
| `API_KEY_DEFAULT` | the API key **your** clients use against the scanner |
| `JWT_SECRET` | secret for the Web-UI login tokens |
| `POSTGRES_PASSWORD` | audit database password |

The complete list with descriptions and defaults lives in **[ENV.md](../ENV.md)**.

### Step 2 — start with the scripts (recommended)

Ready-made start / stop / restart scripts live in [`scripts/`](../scripts/) — bash for Linux/macOS
and PowerShell for Windows. They check prerequisites, create `.env` from the example on first run,
build and start the stack, then **wait for every service to become healthy** and print the final
URL list (with `docker compose ps` and the last 50 log lines as diagnostics if something fails).

**Start (full stack: scanner + UI + Prometheus + Grafana):**

```bash
./scripts/start.sh              # Linux / macOS
```

```powershell
.\scripts\start.ps1             # Windows PowerShell
```

Options: `--minimal` (PowerShell: `-Minimal`) — start only the core (postgres, redis, scanner)
without UI and observability.

**Stop:**

```bash
./scripts/stop.sh               # stop the stack, data volumes are preserved
./scripts/stop.sh --destroy     # stop AND remove postgres/redis/grafana volumes
```

```powershell
.\scripts\stop.ps1              # Windows
.\scripts\stop.ps1 -Destroy     # with volume removal
```

Options: `--minimal` — stop only the core services; `--destroy` (PowerShell: `-Destroy`) — also
remove data volumes (**audit data will be lost**).

**Restart:**

```bash
./scripts/restart.sh                 # stop + start
./scripts/restart.sh --minimal       # core services only
./scripts/restart.sh --destroy       # stop with volume cleanup + start
```

```powershell
.\scripts\restart.ps1                # Windows
```

What a successful start prints:

```
[start] Stack is up:
  Scanner (API): http://localhost:8000  (/health, /docs, /metrics)
  UI:            http://localhost:3000
  Prometheus:    http://localhost:9090
  Grafana:       http://localhost:3001  (admin/admin)
```

### Step 3 — verify and make the first scan

```bash
curl http://localhost:8000/health   # → {"status":"ok", ...}

API_KEY=$(grep API_KEY_DEFAULT .env | cut -d= -f2)
curl -X POST http://localhost:8000/scan \
  -H "Authorization: Bearer $API_KEY" \
  -H "Content-Type: application/json" \
  -d '{"prompt": "My SSN is 123-45-6789"}'
# → {"verdict": "block", "reason": "PII: US SSN", ...}
```

Or point your existing OpenAI client at it — nothing else changes:

```python
client = OpenAI(base_url="http://localhost:8000/v1", api_key="your-scanner-key")
```

Web dashboard → **http://localhost:3000** (login with the `API_KEY_DEFAULT` value).

### Alternative: raw docker compose

If you prefer controlling Compose directly (the scripts do the same under the hood):

```bash
# Core only (scanner + postgres + redis)
docker compose up -d

# + Web UI
docker compose --profile ui up -d

# + Prometheus + Grafana
docker compose --profile observability up -d

# Full ALPHA stack: + Triton, Qdrant (3 nodes), MinIO, OPA, Vault (3 nodes),
# OTel Collector, Jaeger, Loki, Alertmanager, Envoy
docker compose -f docker-compose.yml -f docker-compose.alpha.yml up -d

# stop everything started above
docker compose --profile ui --profile observability down
```

Service map (standard stack + ALPHA additions):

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

### Manual dev setup (backend + frontend locally)

<details>
<summary><b>🔧 Without Docker for the app services</b></summary>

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

When running outside compose, the backend reads variables with the `SCANNER_` prefix directly
(`SCANNER_DATABASE_URL`, `SCANNER_REDIS_URL`, `SCANNER_API_KEYS`, ...) — see [ENV.md](../ENV.md).

> ML detectors degrade gracefully when ONNX weights are absent (toxicity falls back to a
> heuristic check, classifier disables itself). To enable full ML inference, export the models:
> [`docs/ml-model-export.md`](../docs/ml-model-export.md) (embeddings) and
> [`docs/ml-training.md`](../docs/ml-training.md) (classifier).

</details>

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

All configuration is done through environment variables in `.env`:

- the **complete reference with descriptions and defaults lives in [`ENV.md`](../ENV.md)** —
  covering the database, LLM provider, auth, pipeline/PDP, audit, UI, observability, Qdrant,
  MinIO/S3 snapshots, Vault, Presidio, alerting, OpenTelemetry and DoS protection;
- variables consumed by `docker-compose.yml` use plain names (`API_KEY_DEFAULT`, `JWT_SECRET`,
  `LLM_API_KEY`, ...) and are mapped to `SCANNER_`-prefixed settings inside the container;
- the backend itself (`backend/app/config.py`) reads `SCANNER_`-prefixed variables directly —
  this matters when running `uvicorn` locally without Compose.

Minimal “change-before-exposing” set: `POSTGRES_PASSWORD`, `API_KEY_DEFAULT`, `JWT_SECRET`,
`LLM_API_KEY` (dev defaults are shipped in `.env.example` — do not use them outside localhost).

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
├── scripts/                      # start.sh / stop.sh / restart.sh (+ .ps1) — run the stack; record-demo.mjs
├── assets/demo.gif               # 30-second demo recording
├── ENV.md                        # full environment-variable reference
├── docker-compose.yml            # MVP stack (profiles: ui, observability)
├── docker-compose.alpha.yml      # ALPHA stack (Triton, Qdrant×3, MinIO, OPA, Vault×3, OTel, Jaeger, Loki, Envoy)
└── prometheus.yml
```

---

## 🗺️ Status & Roadmap

| Phase | Scope | Status |
|---|---|:--:|
| **MVP** | Reverse proxy, rule engine, decision cache, audit, PDP, Web UI | 🟡 ~85% |
| **ALPHA** | Streaming inspection, ML classifier, vector DB, OPA, Vault, circuit breakers, observability | 🟢 52/53 |
| **BETA** | Multi-tenancy, HA, LLM-as-judge (async post-factum), advanced policies | ⏳ planned |
| **GA** | Production hardening, performance validation (100 RPS, p99 < 10 ms), compliance | ⏳ planned |

The project is built with AI assistants; the verified prompt-by-prompt implementation tables are
kept out of this document and live in:

- [`MVP-PROMPTS.md`](MVP-PROMPTS.md) — 34 MVP prompts (29 implemented, 3 partial)
- [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md) — 53 ALPHA prompts (52 implemented)
- [`IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md) — progress log
- [`ROADMAP.md`](ROADMAP.md) / [`BACKLOG.md`](BACKLOG.md) — phases, exit criteria, backlog

### Known technical debt

- Test coverage ≈ 48% vs the 90% gate — full-suite runs need infra; coverage work in progress
- ML classifier: smoke-quality baseline only; F1 macro > 0.85 requires the rebalanced dataset ([`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md))
- ONNX weights (embeddings / classifier / toxicity) are not committed — export via `docs/ml-model-export.md` / `docs/ml-training.md`; until then detectors degrade gracefully
- Phone number and RU passport regex rules need refinement (false positives)
- Dashboard config page has no backend `GET/POST /api/v1/config` endpoint yet — settings via env vars ([ENV.md](../ENV.md))
- Playwright E2E suites (MVP + ALPHA) are authored but not wired into CI

---

## 📚 Documentation index

| Document | Description |
|---|---|
| [`../README.md`](../README.md) | Short title page (overview + quick start) |
| **[`../ENV.md`](../ENV.md)** | **All environment variables with descriptions and defaults** |
| [`ARCHITECT.md`](ARCHITECT.md) | Detailed architecture description |
| [`ADR.md`](ADR.md) | Architecture Decision Records (0001–0015 + ТРИЗ 0016–0029) |
| [`MVP-PROMPTS.md`](MVP-PROMPTS.md) | 34 AI-assistant prompts for the MVP epics |
| [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md) | 53 AI-assistant prompts for the ALPHA epics |
| [`ROADMAP.md`](ROADMAP.md) / [`BACKLOG.md`](BACKLOG.md) | Phases, exit criteria, task backlog |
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
