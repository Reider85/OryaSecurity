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
[![Phase](https://img.shields.io/badge/phase-MVP%20%2B%20ALPHA-orange)](ROADMAP.md)

**30-second demo** — scanning SSN / prompt-injection / email / benign prompts from the Test page
(recorded with [`scripts/record-demo.mjs`](../scripts/record-demo.mjs)):

![OryaSecurity demo — Test page scanning prompts](../assets/demo.gif)

---

## 📖 About

**OryaSecurity** (internal name — *LLM Security Scanner*) is a security reverse-proxy that sits
between a client AI application and an OpenAI-compatible LLM provider. The scanner inspects traffic
in both directions — incoming prompts and outgoing generations — blocking PII / secret leaks and
prompt-injection attacks, caching decisions, and writing a complete audit log.

> **Principles:** stateless scanner with external state in Redis/PostgreSQL, decision cache keyed by
> SHA256(prompt), two-tier pipeline (fast path — regex + cache, slow path — embedding + vector + ML),
> streaming-first inspection, per-upstream circuit breakers, fail-closed PII redaction.

Development is staged against ready-made AI-assistant prompts — every epic in
[`MVP-PROMPTS.md`](MVP-PROMPTS.md) (34 prompts) and [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md) (53 prompts)
was implemented prompt-by-prompt, and the status tables below are verified against the actual code:

- **MVP** — regex engine, decision cache, audit, Web UI: **~85% complete** (29/34 prompts, 3 partial)
- **ALPHA** — streaming, ML classifier, vector DB, OPA PDP, Vault, observability: implemented module by module (52/53 prompts, ML quality gate in progress)

---

## ✨ Features

| | Feature | Description |
|---|---|---|
| 🔍 | **PII Detection** | US SSN, RU passports, emails, phones + Presidio NER (optional) — 24 YAML rules |
| 🔑 | **Secret Detection** | AWS Access Keys, JWT, credit cards (Visa/MC/Amex with Luhn) — 5 YAML rules |
| 🛡️ | **Prompt Injection Protection** | Regex patterns + ML classifier (DeBERTa-v3-small, 4 classes) + vector similarity |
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

## 🚀 Quick Start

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

---

## 📦 MVP Phase — prompt-by-prompt status

> **Scope:** EP-01..06 + EP-43 (Web UI Dashboard) — 34 prompts.
> Source: [`MVP-PROMPTS.md`](MVP-PROMPTS.md) · progress log: [`../IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md).

### ✅ EP-01 — Reverse Proxy Core (prompts 1–6, 6/6)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 1 | HTTP endpoint `/scan` | ✅ | `POST /scan` → `{verdict, reason, latency_ms, request_id}`, `X-Scanner-Verdict` header, `prompt_hash = SHA256(prompt)`, structured JSON logs |
| 2 | Bidirectional inspection proxy | ✅ | `core/proxy.py` (`proxy_chat` + `proxy_chat_stream`) — prompt + generation inspection, OpenAI Chat Completions format, timeout 30 s → 502 |
| 3 | `/health` endpoint | ✅ | `api/health.py` + `core/deps.py` — Postgres/Redis checks, ok/degraded/down, HTTP 200/503, no auth |
| 4 | OpenAI-compatible API | ✅ | `POST /v1/chat/completions` — drop-in `base_url` replacement, rate limit 100 RPS per API key → 429 |
| 5 | Python SDK | ✅ | `backend/sdk/python/` — `ScannerClient` (sync) + `AsyncScannerClient` (async), typed models, tests |
| 6 | API-key auth | ✅ | bcrypt hashes in PostgreSQL, `Authorization: Bearer`, 401/403, admin key management endpoints, JWT 24 h for the UI |

### ✅ EP-02 — Rule Engine (prompts 7–10, 4/4)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 7 | Regex: SSN, RU passport, email | ✅ | `core/rules/pii.py` — `Rule` / `RuleMatch`, YAML config (`backend/rules/pii.yaml`, 24 rules incl. phones, INN, passports) |
| 8 | Regex: AWS keys, JWT, credit cards | ✅ | `core/rules/secrets.py` + `validate_luhn()` for Visa/MC/Amex (`backend/rules/secrets.yaml`, 5 rules) |
| 9 | YAML rule format + hot-reload | ✅ | `core/rules/loader.py` — jsonschema validation (`schema.json`), versioning, reload-from-disk without restart |
| 10 | Unit tests for rules | ✅ | Parametrized tests + JSON fixtures (`pii_positive/negative`, `secrets_positive/negative`), edge cases per rule |

<details>
<summary><b>Example rule (YAML)</b></summary>

```yaml
# backend/rules/pii.yaml
rules:
  - id: pii_ssn_us
    name: "US Social Security Number"
    type: regex
    pattern: '\b\d{3}-\d{2}-\d{4}\b'
    severity: high
    action: block
    version: "1.0.0"
```

</details>

### ✅ EP-03 — Decision Cache (prompts 11–12, 2/2)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 11 | Redis decision cache | ✅ | `core/cache.py` — key = SHA256(prompt), TTL 5 min (configurable), fallback-to-scan on Redis failure, `X-Scanner-Cache: HIT/MISS` |
| 12 | Cache hit-rate metrics | ✅ | `scanner_cache_hits_total`, `scanner_cache_misses_total`, `scanner_cache_size`, latency histogram — exposed via `/metrics` |

### ✅ EP-04 — Basic Audit (prompts 13–14, 2/2)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 13 | PostgreSQL audit table | ✅ | `audit_events` (request_id, tenant_id, prompt_hash, prompt_text_redacted, verdict, rules_matched JSONB, policy_version, explainability, latency_ms), Alembic migrations 001–004, indexes on (tenant_id, ts DESC) / hash / verdict |
| 14 | PII redaction in audit | ✅ | `core/redactor.py` — SSN/email/AWS-key replaced with `<TYPE:HASH8>` before persisting; logs keep only hash + position |

### ✅ EP-05 — Hardcoded PDP (prompts 15–16, 2/2)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 15 | Hardcoded PDP | ✅ | `PDP_CONFIG = {"default_action": "allow", "block_on_severity": ["high", "critical"]}` — any `block` match → BLOCK, `log_only` → ALLOW + log |
| 16 | `X-Scanner-*` headers | ✅ | `core/headers.py` middleware — `Verdict`, `Reason`, `Latency-Ms`, `Request-Id`, `Cache` on every response |

### ✅ EP-06 — MVP Deployment (prompts 17–19, 3/3)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 17 | docker-compose.yml | ✅ | postgres 16-alpine, redis 7-alpine (256 mb LRU), scanner, ui, prometheus, grafana; profiles `ui` / `observability`; healthchecks |
| 18 | Dockerfile for scanner | ✅ | Multi-stage (python:3.12-slim + uv), non-root `scanner:scanner`, `/health` healthcheck every 30 s, image < 200 MB, `entrypoint.sh` runs migrations |
| 19 | `/metrics` endpoint | ✅ | `scanner_requests_total{verdict, tenant_id}`, `scanner_request_duration_seconds`, `scanner_rules_matched_total{rule_id}`, `scanner_uptime_seconds` — no auth |

### 🟡 EP-43 — Web UI Dashboard (prompts 20–29, 9/10)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 20 | Next.js app + layout | ✅ | App Router, Tailwind 4, shadcn/ui components, TanStack Query/Table, next-themes, Lucide icons, route protection (`proxy.ts`, Next 16) |
| 21 | Home page: live metrics | ✅ | 4 KPI cards (5 s refresh), line chart 24 h + bar chart top-5 rules via real endpoints `GET /api/v1/charts/*`, recent activity (10 s refresh) |
| 22 | Audit Log with filters | ✅ | Filters (verdict, date range, hash), 50/page pagination, sortable rows, expandable details, CSV export |
| 23 | Rules Editor (YAML) | ✅ | CodeMirror editor + YAML mode, live schema validation, "Test" modal, reload-from-disk |
| 24 | Test page (scan → verdict) | ✅ | Textarea + Ctrl+Enter, verdict badge, match highlighting — the same page recorded in the demo GIF above |
| 25 | Cache Management | ✅ | Stats, last 50 entries, flush all / delete entry, search by hash |
| 26 | Config page | 🟡 | UI page implemented (LLM provider, auth, cache, scanner limits); backend `GET/POST /api/v1/config` endpoint not yet extracted — settings are managed via env vars (see [Configuration](#-configuration)) |
| 27 | Authentication for UI | ✅ | `/login` → `POST /api/v1/auth/login` → JWT 24 h in httpOnly cookie, protected routes, logout |
| 28 | Decisions page | ✅ | `GET /api/v1/decisions/{request_id}` — latency breakdown (fast/slow/pdp/audit), filters, detail view |
| 29 | UI Dockerfile + v1 endpoints | ✅ | node:20-alpine standalone build, non-root; backend `api/v1/` — metrics, audit, rules, cache, charts, decisions, auth |

### 🟡 Cross-cutting (prompts 30–34)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 30 | Test coverage gate 90% | 🟡 | Gate configured (`--cov-fail-under=90`, asyncio auto mode, fakeredis + testcontainers); actual coverage ≈ 48% — 89 test files / 1 500+ tests exist, full-suite runs need infra (see [Testing](#-testing)) |
| 31 | Integration scenarios | ✅ | `tests/integration/` — pipeline (clean→ALLOW, SSN/AWS→BLOCK, cache hit/TTL, openai_compat, timeout→502, audit written, PII redacted, metrics), testcontainers Postgres/Redis/Qdrant/Vault |
| 32 | README | ✅ | This documentation + short title README at [`../README.md`](../README.md) |
| 33 | OpenAPI + API reference | ✅ | Swagger `/docs` + `/redoc`, exported [`../docs/openapi.yaml`](../docs/openapi.yaml) (OpenAPI 3.1, `{tenant}` server variable) + generated [`../docs/api-v2.md`](../docs/api-v2.md) + Postman collection |
| 34 | Playwright E2E (MVP flow) | 🟡 | `frontend/tests/e2e/mvp-flow.spec.ts` + fixtures + setup scripts ready; full run not yet wired into CI |

**MVP total: 29/34 prompts fully implemented (85%), 3 partial — config endpoint, coverage gate, E2E run.**

---

## 🧪 ALPHA Phase — prompt-by-prompt status

> **Scope:** EP-07..15 + EP-35 (Ingress), EP-37.3 (toxicity), EP-40.x (security), EP-41.6 (OpenAPI) — 53 prompts.
> Source: [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md). Orchestration: [`../docker-compose.alpha.yml`](../docker-compose.alpha.yml). Per-module docs in [`../docs/`](../docs/).

### ✅ EP-07 — Streaming Inspector (prompts 1–6, 6/6)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 1 | SSE streaming from LLM | ✅ | `api/v2/openai_stream.py` — `POST /v2/chat/completions` (stream: true), OpenAI SSE format, `[DONE]` terminator → [`../docs/api-v2.md`](../docs/api-v2.md) |
| 2 | Chunked inspection, N = 8 tokens | ✅ | `core/streaming/inspector.py` — `StreamingInspector`, token buffering, per-chunk regex + lightweight ML |
| 3 | Terminate stream on BLOCK | ✅ | Blocking handled in `openai_stream.py` + `streaming/sse.py` — cancel upstream, `scanner_blocked` event + `[DONE]`, audit write |
| 4 | Regex on chunks (cross-boundary) | ✅ | `core/detectors/streaming_rules.py` — buffer + prev-tail overlap (last 20 chars) catches PII split across chunks |
| 5 | Lightweight toxicity classifier | ✅ | `core/detectors/toxicity.py` — int8 ONNX (< 2 ms/chunk budget), threshold 0.7 → BLOCK, heuristic fallback when weights absent |
| 6 | Async post-factum analysis | ✅ | `core/streaming/post_factum.py` — embedding + vector + ML in background, 5 s timeout, WebSocket notify UI |

### ✅ EP-08 — Embedding Service (prompts 7–10, 4/4)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 7 | Triton + multilingual-e5 | ✅ | `ml-models/embeddings/` (config.pbtxt, dynamic batching 8/16/32, queue 5 ms), gRPC client `app/ml/triton_client.py` |
| 8 | ONNX int8 CPU fallback | ✅ | `app/ml/export_onnx_int8.py` + `validate_onnx*.py` + `benchmark_quantization.py` — cosine similarity > 0.95 vs FP32 → [`../docs/ml-model-export.md`](../docs/ml-model-export.md) |
| 9 | Embedding cache in Redis | ✅ | `core/cache_embedding.py` — SHA256(text) → 4096 B FP32, TTL 24 h, LRU up to 1M entries (~4 GB) |
| 10 | Batching | ✅ | `app/ml/batcher.py` — `EmbeddingBatcher`, flush at 32 requests or 5 ms, futures, metrics, graceful drain |

> ℹ️ ONNX weights are intentionally not committed — export them with the scripts above; the scanner degrades gracefully without them.

### ✅ EP-09 — Vector DB (Qdrant) (prompts 11–15, 5/5)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 11 | Qdrant deployment | ✅ | `docker-compose.alpha.yml` — 3-node cluster (RF = 2) + single-node dev profile |
| 12 | 10K seed attack vectors | ✅ | `app/ml/seed_qdrant.py` — AdvBench + JailbreakBench corpus, payload `{type, severity, source, text_hash}` (no raw text — privacy) |
| 13 | Search with HNSW | ✅ | `core/detectors/vector_search.py` — top-K = 10, ef_search 64, p99 < 30 ms target |
| 14 | Scalar int8 quantization | ✅ | `app/db/qdrant_setup.py` — collection `prompt_attacks` (1024-d, Cosine), quantile 0.99, `always_ram: true`, recall@10 > 95% target |
| 15 | Snapshots / restore | ✅ | `scripts/qdrant_backup.sh` + `qdrant_restore.sh` — every 6 h to S3/MinIO, retention 7 → [`../docs/qdrant-backup.md`](../docs/qdrant-backup.md) |

### 🟡 EP-10 — ML Classifier (prompts 16–20, 4/5)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 16 | Fine-tune DeBERTa-v3-small | 🟡 | Full pipeline ready (`app/ml/train_classifier.py` — 4 classes, AdamW lr 2e-5, fp16, early stopping, class weights); datasets v1 + expanded v2 committed; **F1 gate not yet met** — see [ML quality status](#ml-quality-status) and [`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md) |
| 17 | ONNX int8 export | ✅ | `app/ml/export_classifier_onnx.py` — F1 degradation gate < 2% vs FP32 |
| 18 | Inference service | ✅ | `core/detectors/ml_classifier.py` — `PromptClassifier`, onnxruntime CPU (< 15 ms batch=1 target), graceful degradation |
| 19 | SHAP explainability | ✅ | `core/detectors/classifier_explainability.py` — top-5 tokens with SHAP values → `audit_events.explainability`, cached per (model_version, text_hash) |
| 20 | Hold-out evaluation + CI gate | ✅ | `app/ml/evaluate.py` + `evaluate_report.py` + `build_test_set.py` — F1 per class, confusion matrix, ROC AUC; CI workflow [ml-evaluation.yml](../.github/workflows/ml-evaluation.yml) blocks F1 regressions > 5% |

### ✅ EP-11 — Two-tier Pipeline (prompts 21–24, 4/4)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 21 | Fast path | ✅ | `core/pipeline/fast_path.py` — cache → rules → suspicion tagger, target < 1 ms |
| 22 | Suspicion tagger | ✅ | `core/pipeline/suspicion_tagger.py` — length > 200 tokens, regex matches, "ignore previous instructions", base64 > 200 chars |
| 23 | Slow path | ✅ | `core/pipeline/slow_path.py` + `orchestrator.py` — embed → vector → ML → aggregate, latency breakdown, circuit breakers |
| 24 | Path distribution metric | ✅ | `scanner_path_distribution{path="fast"\|"slow"\|"cache_hit"}` + Grafana panel |

### ✅ EP-12 — OPA Policy Decision Point (prompts 25–30, 6/6)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 25 | OPA deployment | ✅ | `docker-compose.alpha.yml` — OPA 0.68 + bundle-service (nginx :8081), 30 s polling, checksum verification → [`../docs/opa-bundles.md`](../docs/opa-bundles.md) |
| 26 | Rego policies | ✅ | [`../policies/`](../policies/) — `global/default_actions.rego` (block high/critical, confidence > 0.85), `global/owasp_top10.rego` (LLM01–LLM10 mapping), tenant presets: `default`, `bank_tier1`, `healthcare_hipaa`, `startup_lenient` |
| 27 | Policy repo process | ✅ | CODEOWNERS, pre-commit `opa check`/`opa fmt`, signed-commit verification, CI [`policies-ci.yml`](../.github/workflows/policies-ci.yml) (opa check --strict / test / fmt) |
| 28 | Versioned signed bundles | ✅ | `policies/manifest.json` (sha256, git_commit), `build_opa_bundle.sh`, cosign sign on tags `policies-v*`, atomic switch |
| 29 | policy_version in audit | ✅ | Alembic migration 004 + `OPAClient.get_active_policy_version()` — every decision carries the active bundle version |
| 30 | Rego unit tests | ✅ | `*_test.rego` for every policy + `backend/tests/policies/test_rego.py` |

### ✅ EP-13 — Vault PII Redaction (prompts 31–35, 5/5)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 31 | Vault deployment | ✅ | Vault 1.18 HA Raft (3 nodes, Shamir 5/3) + `scripts/vault_init.sh` → [`../docs/vault-setup.md`](../docs/vault-setup.md) |
| 32 | Vault client | ✅ | `core/redaction/vault_client.py` — engine `auto`: tokenization (Enterprise) / transit+convergent (OSS), deterministic tokens |
| 33 | Redact + detokenize roundtrip | ✅ | `redaction/redactor.py` (`PIIRedactor`) + `redaction/detokenizer.py` — restore PII in LLM responses that echo tokens |
| 34 | TTL 5 min + auto-cleanup | ✅ | `redaction/vault_ttl.py` + `vault_cleanup.py` sidecar (`--loop`, key rotation every 300 s) |
| 35 | Presidio NER | ✅ | `core/detectors/pii_ner.py` + `redaction/presidio_config.py` — custom recognizers (RU passport, INN, medical), optional `ner` extra; regex wins deterministically on overlap |

### ✅ EP-14 — Circuit Breakers (prompts 36–39, 4/4)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 36 | Base circuit breaker | ✅ | `core/circuit_breaker.py` — `AsyncCircuitBreaker` on pybreaker: Open after 5 errors / 10 s, half-open after 30 s, `Log`/`Metrics` listeners |
| 37 | Vector DB breaker | ✅ | `core/circuit_breakers/vector_db.py` — fallback = degrade to rules-only scanning |
| 38 | ML classifier breaker | ✅ | `core/circuit_breakers/ml_classifier.py` — degrade normally; tenant policy `strict` (e.g. `SCANNER_TENANT_POLICIES={"acme":"strict"}`) → fail-closed BLOCK + audit `ml_unavailable` |
| 39 | Vault breaker + alerting | ✅ | `core/circuit_breakers/vault.py` — always fail-closed (`vault_unavailable_cannot_redact`); metric `scanner_circuit_breaker_state`, alert `CircuitBreakerOpen`, dashboard [`circuit_breakers.json`](../observability/grafana/dashboards/circuit_breakers.json) |

### ✅ EP-15 — Observability (prompts 40–45, 6/6)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 40 | OTel setup | ✅ | `core/observability.py` — OTLP exporter, `service.name="scanner"` / `service.version="0.2.0"`, auto-instrumentation (fastapi/httpx/asyncpg/redis), custom spans fast_path / slow_path / vector_search / ml_classify / pdp_decision, W3C traceparent |
| 41 | Jaeger + tail sampling | ✅ | Jaeger 1.60 + OTel Collector 0.110 — 100% errors/blocked, 10% normal ([`otel-collector.yml`](../observability/otel-collector.yml)) |
| 42 | Loki logs | ✅ | Loki 3.2 + promtail; `core/logging.py` — structlog JSON with trace_id/span_id/tenant_id, redaction layer on |
| 43 | Grafana dashboards | ✅ | [`scanner_operational.json`](../observability/grafana/dashboards/scanner_operational.json) — 6 panels (RPS, latency p50/95/99, error rate, cache hit ratio, CB states, top alerts) → [`../docs/grafana-dashboards.md`](../docs/grafana-dashboards.md) |
| 44 | Alertmanager + 5 alerts | ✅ | HighLatency (p99 > 100 ms / 5 min), CircuitBreakerOpen, AuditWriteFailure, VectorDBDown, MLClassifierDown ([`prometheus-rules.yml`](../observability/prometheus-rules.yml), [`alertmanager.yml`](../observability/alertmanager.yml)) |
| 45 | Routing PagerDuty / Slack | ✅ | Critical → PagerDuty, Warning → Slack, inhibition rules → [`../docs/alerting-setup.md`](../docs/alerting-setup.md) |

### ✅ Cross-cutting — EP-35 / EP-37.3 / EP-40 / EP-41.6 (prompts 46–52, 7/7)

| Prompt | Epic | Status | What was done |
|:--:|---|:--:|---|
| 46 | EP-35 Envoy ingress | ✅ | TLS termination :443, 80 → redirect, routes → scanner/ui, local rate limit 100 RPS/IP, JSON access logs → Loki → [`../docs/envoy-setup.md`](../docs/envoy-setup.md); dev certs: `backend/scripts/gen_certs.sh` |
| 47 | EP-37.3 toxicity | ✅ | `core/detectors/toxicity.py` — streaming chunk classifier + generation analyzer, threshold 0.7 → BLOCK |
| 48 | EP-40.1 DoS protection | ✅ | `core/dos_protection.py` + `middleware/dos.py` — max prompt 32K chars (~8K tokens), complexity score → 413 + audit event |
| 49 | EP-40.2 ML input sanitization | ✅ | `core/security/ml_input_sanitizer.py` — zero-width/control chars removal, NFKC normalize, injection-pattern stripping before embedding/classifier |
| 50 | EP-40.7 Log redaction | ✅ | `SCANNER_LOG_REDACTION_ENABLED` — structlog processor masks PII/secrets before emission (`SSN → <SSN_REDACTED>`) |
| 51 | EP-40.8 ML rate limit | ✅ | 100 RPS per API key on `/v2/embeddings` + `/v2/classify`, 429 + `Retry-After`, Redis sliding window |
| 52 | EP-41.6 OpenAPI v2 | ✅ | OpenAPI 3.1 (tags streaming/ml/opa/vault, `{tenant}` server variable) → [`../docs/openapi.yaml`](../docs/openapi.yaml), [`../docs/api-v2.md`](../docs/api-v2.md), Postman collection |

### 🟡 Final integration (prompt 53)

| Prompt | Task | Status | What was done |
|:--:|---|:--:|---|
| 53 | E2E ALPHA flow + load test | 🟡 | MVP E2E spec ready; ALPHA E2E (injection → BLOCK with ML confidence, Jaeger span check, WebSocket post-factum alert) and the 500 RPS × 5 min load test are the remaining exit items |

**ALPHA total: 52/53 prompts implemented, ML quality gate (prompt 16) and ALPHA E2E in progress.**

#### ML quality status

The full training pipeline, datasets and CI regression gate are in place; the committed
baseline (`backend/ml-models/classifier/v1/evaluation_baseline.json`) reflects a deliberately
weak smoke model (F1 macro ≈ 0.10) and exists only to anchor the CI gate. Reaching the
target **F1 macro > 0.85** requires the rebalanced 25K dataset described in
[`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md) (benign 8000 / injection 7000 /
jailbreak 5000 / suspicious 5000, new data sources instead of template augmentation).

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

The scanner reads `SCANNER_`-prefixed variables (see `backend/app/config.py`); `docker-compose.yml`
maps them to the plain names below from `.env`.

<details>
<summary><b>🔧 Environment variables (.env)</b></summary>

```env
# ── Database ───────────────────────────────────────────
POSTGRES_DB=scanner
POSTGRES_USER=scanner
POSTGRES_PASSWORD=your_secure_password

# ── Redis ──────────────────────────────────────────────
REDIS_URL=redis://localhost:6379/0

# ── LLM Provider ──────────────────────────────────────
LLM_PROVIDER_URL=http://host.docker.internal:8001
SCANNER_LLM_API_PATH=/v1/chat/completions
LLM_MODEL=glm-5.3-flash
LLM_API_KEY=your_llm_api_key_here
LLM_TIMEOUT_SECONDS=30

# ── Security ──────────────────────────────────────────
API_KEY_DEFAULT=your_api_key_here          # → SCANNER_API_KEYS
JWT_SECRET=your_jwt_secret_here
JWT_TTL_SECONDS=86400

# ── Cache / PDP / Audit ───────────────────────────────
CACHE_TTL_SECONDS=300
PDP_DEFAULT_ACTION=allow
PDP_BLOCK_ON_SEVERITY=["high", "critical"]
AUDIT_ENABLED=true
REDACT_AUDIT_PROMPT=true
POLICY_VERSION=mvp-1.0
RATE_LIMIT_RPS=100
LOG_LEVEL=INFO
LOG_REDACTION_ENABLED=true

# ── ALPHA stack ───────────────────────────────────────
SCANNER_TRITON_URL=                        # empty → local ONNX inference
QDRANT_URLS=                               # S3 endpoints for snapshots
SNAPSHOT_KEEP=7
VAULT_TOKEN=                               # or VAULT_DEV_ROOT_TOKEN for dev
VAULT_TOKEN_TTL_SECONDS=300
SCANNER_PDP_OPA_ENABLED=true               # set by docker-compose.alpha.yml
SCANNER_TENANT_POLICIES={"acme":"strict"}  # strict tenants → ML fail-closed
PAGERDUTY_SERVICE_KEY=                     # Alertmanager routing
SLACK_WEBHOOK_URL=
OTEL_TRACING_ENABLED=true
```

</details>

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
├── scripts/                      # start/stop/restart (sh + ps1), record-demo.mjs (demo GIF recorder)
├── assets/demo.gif               # 30-second demo recording
├── docker-compose.yml            # MVP stack (profiles: ui, observability)
├── docker-compose.alpha.yml      # ALPHA stack (Triton, Qdrant×3, MinIO, OPA, Vault×3, OTel, Jaeger, Loki, Envoy)
└── prometheus.yml
```

---

## 🗺️ Roadmap

| Phase | Status | Contents |
|---|:--:|---|
| **MVP** (EP-01..06, EP-43) | 🟡 ~85% | Reverse proxy, rule engine, cache, audit, PDP, Web UI |
| **ALPHA** (EP-07..15, EP-35/37.3/40/41.6) | 🟢 52/53 | Streaming, ML, Qdrant, OPA, Vault, circuit breakers, observability |
| **BETA** | ⏳ planned | Multi-tenancy, HA, LLM-as-judge (async post-factum), advanced policies |
| **GA** | ⏳ planned | Production hardening, performance validation (100 RPS, p99 < 10 ms), compliance |

In detail: [`ROADMAP.md`](ROADMAP.md) · [`BACKLOG.md`](BACKLOG.md) · progress log: [`../IMPLEMENTATION_STATUS.md`](../IMPLEMENTATION_STATUS.md).

### Known technical debt

- Test coverage ≈ 48% vs the 90% gate — full-suite runs need infra; coverage work in progress
- ML classifier: smoke-quality baseline only; F1 macro > 0.85 requires the rebalanced dataset ([`ML-BALANCING-STRATEGY.md`](ML-BALANCING-STRATEGY.md))
- ONNX weights (embeddings / classifier / toxicity) are not committed — export via `docs/ml-model-export.md` / `docs/ml-training.md`; until then detectors degrade gracefully
- Phone number and RU passport regex rules need refinement (false positives)
- Dashboard config page has no backend `GET/POST /api/v1/config` endpoint yet — settings via env vars
- Playwright E2E suites (MVP + ALPHA) are authored but not wired into CI

---

## 📚 Documentation index

| Document | Description |
|---|---|
| [`../README.md`](../README.md) | Short title page (overview + quick start) |
| [`MVP-PROMPTS.md`](MVP-PROMPTS.md) | 34 AI-assistant prompts for the MVP epics |
| [`ALPHA-PROMPTS.md`](ALPHA-PROMPTS.md) | 53 AI-assistant prompts for the ALPHA epics |
| [`ARCHITECT.md`](ARCHITECT.md) | Detailed architecture description |
| [`ADR.md`](ADR.md) | Architecture Decision Records (0001–0015 + ТРИЗ 0016–0029) |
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
