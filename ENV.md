# ⚙️ ENV.md — Environment Variables Reference

Complete reference of every environment variable used by OryaSecurity. Copy
[`.env.example`](.env.example) to `.env` and edit the values there — that file is the single
source of configuration for both Docker Compose and manual runs.

```bash
cp .env.example .env
```

## How configuration works

- **Docker Compose mode** (default): you set *plain* names in `.env` (e.g. `LLM_API_KEY`);
  `docker-compose.yml` maps them to the `SCANNER_`-prefixed variables that the scanner reads
  (e.g. `SCANNER_LLM_API_KEY`). You normally never write `SCANNER_*` variables by hand in
  Compose mode, except for the ALPHA-only ones listed below.
- **Manual mode** (uvicorn without Compose): `backend/app/config.py` uses Pydantic Settings
  with the env prefix `SCANNER_`. Any field of `Settings` can be overridden with
  `SCANNER_<FIELD>` in uppercase, e.g. `SCANNER_DATABASE_URL`, `SCANNER_API_KEYS='["k1"]'`,
  `SCANNER_REDIS_URL`.
- Defaults shown below are the shipped dev defaults. **Change every password, key and secret
  before running in production.**

---

## 1. Database (PostgreSQL) — required

| Variable | Default | Description |
|---|---|---|
| `POSTGRES_DB` | `scanner` | Name of the audit database created on first start. |
| `POSTGRES_USER` | `scanner` | PostgreSQL user. Compose wires it into `SCANNER_DATABASE_URL` for the scanner. |
| `POSTGRES_PASSWORD` | `scanner` | PostgreSQL password. **Must be changed for anything beyond local dev.** |

Manual-mode alternative: `SCANNER_DATABASE_URL` — full asyncpg DSN, e.g.
`postgresql+asyncpg://scanner:password@localhost:5432/scanner`.

## 2. Redis — required

| Variable | Default | Description |
|---|---|---|
| `REDIS_URL` | `redis://localhost:6379/0` | Redis connection used in manual/local mode for the decision cache and the embedding cache. In Compose mode the scanner gets `SCANNER_REDIS_URL=redis://redis:6379/0` automatically. |

Related scanner settings (manual mode): `SCANNER_CACHE_TTL_SECONDS` (see §5),
`SCANNER_EMBEDDING_CACHE_TTL_SECONDS` (`86400`), `SCANNER_EMBEDDING_CACHE_MAX_ENTRIES` (`1000000`).

## 3. LLM provider — required

The scanner forwards allowed traffic to any OpenAI-compatible provider.

| Variable | Default | Description |
|---|---|---|
| `LLM_PROVIDER_URL` | `http://host.docker.internal:8001` (`.env.example`: `https://api.z.ai/api/paas/v4`) | Base URL of the upstream LLM provider. |
| `LLM_API_PATH` | `/v1/chat/completions` (Compose default; `.env.example` uses `/chat/completions` for the Z.ai API) | Path appended to `LLM_PROVIDER_URL` for chat completions. → `SCANNER_LLM_API_PATH`. |
| `LLM_MODEL` | `glm-5.3-flash` | Default model name passed upstream (→ `SCANNER_LLM_MODEL`). |
| `LLM_API_KEY` | — | API key for the upstream LLM provider (→ `SCANNER_LLM_API_KEY`). **Keep secret.** |
| `LLM_TIMEOUT_SECONDS` | `30` | Upstream request timeout; exceeded → the proxy returns 502. |

## 4. Authentication & rate limiting — required

| Variable | Default | Description |
|---|---|---|
| `API_KEY_DEFAULT` | `dev-key-12345` | Scanner API key for clients; Compose injects it as `SCANNER_API_KEYS='["..."]'`. Used for `Authorization: Bearer` on `/scan`, `/v1/*`, `/v2/*` and exchanged for a JWT via `/api/v1/auth/login`. **Change it.** |
| `JWT_SECRET` | `dev-secret-change-me-...` | Signing secret for the 24 h JWTs issued to the Web UI. **Change it (≥ 32 random chars).** |
| `JWT_TTL_SECONDS` | `86400` | JWT lifetime (24 h). |
| `RATE_LIMIT_RPS` | `100` | Requests per second allowed per API key on proxy and ML endpoints; excess → 429. |
| `DEFAULT_TENANT_ID` | `default` | Tenant used when a request does not specify one. |

Manual-mode alternative: `SCANNER_API_KEYS` — JSON array of keys, e.g. `' ["key1","key2"]'`.

## 5. Scanner behavior

| Variable | Default | Description |
|---|---|---|
| `CACHE_TTL_SECONDS` | `300` | TTL (seconds) of the decision cache: SHA256(prompt) → verdict in Redis. `X-Scanner-Cache: HIT/MISS` shows whether a decision was cached. |
| `PDP_DEFAULT_ACTION` | `allow` | Verdict when no rule matched. → `SCANNER_PDP_DEFAULT_ACTION`. |
| `PDP_BLOCK_ON_SEVERITY` | `["high","critical"]` | JSON list of rule severities that force a BLOCK verdict. |
| `AUDIT_ENABLED` | `true` | Persist every decision to PostgreSQL (`audit_events`). |
| `REDACT_AUDIT_PROMPT` | `true` | Mask PII/secrets (`<TYPE:HASH8>`) before persisting prompt text. |
| `POLICY_VERSION` | `mvp-1.0` | Policy version stamped into audit records (with OPA enabled, the active bundle version is used instead). |
| `RULES_DIR` | `rules` | Directory with YAML detection rules. In Compose, `./backend/rules` is mounted read/write at `/app/rules` and this is overridden accordingly. |
| `LOG_LEVEL` | `INFO` | Structured-log level (`DEBUG` / `INFO` / `WARNING` / `ERROR`). |
| `LOG_REDACTION_ENABLED` | `true` | Mask PII/secrets in every log line before emission (`SSN → <SSN_REDACTED>`). |

## 6. Frontend (profile `ui`)

| Variable | Default | Description |
|---|---|---|
| `NEXT_PUBLIC_API_URL` | `http://localhost:8000` | Base URL of the scanner API as seen from the **browser**. Baked into the UI image at build time — change it if the API is not on `localhost:8000`. |

## 7. Observability profile (`--profile observability`)

| Variable | Default | Description |
|---|---|---|
| `GRAFANA_USER` | `admin` | Grafana admin login (http://localhost:3001). |
| `GRAFANA_PASSWORD` | `admin` | Grafana admin password. **Change it.** |

## 8. Triton Inference Server (optional, ALPHA)

Overrides local ONNX inference for embeddings when set.

| Variable | Default | Description |
|---|---|---|
| `SCANNER_TRITON_URL` | *(empty)* | gRPC endpoint, e.g. `http://localhost:8001`. Empty → local ONNX Runtime inference. |
| `SCANNER_TRITON_MODEL_NAME` | `multilingual_e5` | Model name in the Triton repo (`ml-models/embeddings/`). |
| `SCANNER_TRITON_TIMEOUT_MS` | `2000` | Per-request Triton timeout in milliseconds. |

## 9. Qdrant vector DB (optional, ALPHA)

Used by the slow path for similarity search over known attacks.

| Variable | Default | Description |
|---|---|---|
| `SCANNER_QDRANT_URL` | `http://localhost:6333` | Qdrant endpoint (single node or the cluster load balancer). |
| `SCANNER_QDRANT_COLLECTION` | `prompt_attacks` | Collection with 1024-d attack vectors. |
| `SCANNER_QDRANT_TOP_K` | `10` | Number of nearest neighbors returned per search. |
| `SCANNER_QDRANT_EF_SEARCH` | `64` | HNSW search breadth (recall/latency trade-off). Advanced. |
| `SCANNER_VECTOR_MATCH_THRESHOLD` | `0.90` | Cosine similarity above which a prompt is flagged as a known attack. Advanced. |
| `SCANNER_TEST_QDRANT_URL` | `http://127.0.0.1:6333` | Qdrant endpoint used by integration tests. |

Seeding: `backend/app/ml/seed_qdrant.py` loads the 10K attack corpus (AdvBench + JailbreakBench).

## 10. Qdrant snapshots — MinIO / S3 (optional, ALPHA)

Used by `backend/scripts/qdrant_backup.sh` / `qdrant_restore.sh` (snapshot every 6 h, see
[`docs/qdrant-backup.md`](docs/qdrant-backup.md)).

| Variable | Default | Description |
|---|---|---|
| `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` | `minioadmin` / `minioadmin` | MinIO root credentials (S3-compatible storage for snapshots). **Change in production.** |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | `minioadmin` / `minioadmin` | Credentials used by the `aws` CLI for backup/restore (dev defaults = MinIO root user). |
| `S3_ENDPOINT` | `http://localhost:9000` | S3 endpoint (MinIO). |
| `S3_BUCKET` | `qdrant-backups` | Bucket where snapshots are stored. |
| `S3_PREFIX` | `qdrant/snapshots` | Key prefix inside the bucket. |
| `QDRANT_URLS` | `http://localhost:6333,http://localhost:6343,http://localhost:6353` | Comma-separated list of Qdrant nodes to snapshot (the 3-node ALPHA cluster). |
| `SNAPSHOT_KEEP` | `7` | How many recent backup runs to keep in S3 (one run per 6 h ⇒ ~42 h of history). |

## 11. HashiCorp Vault — PII tokenization (optional, ALPHA)

See [`docs/vault-setup.md`](docs/vault-setup.md) and `backend/scripts/vault_init.sh`.

| Variable | Default | Description |
|---|---|---|
| `VAULT_DEV_ROOT_TOKEN` | `dev-token` | Root token for Vault **dev mode only** (`docker compose --profile dev up vault`). |
| `VAULT_TOKEN` | — | Real Vault token (root/app) produced by `vault_init.sh`; it writes it to `backend/scripts/.vault-secrets/vault.env`. Export it before starting the ALPHA stack. |
| `VAULT_MOUNT` | `tokenization` | Secrets-engine mount path (tokenization on Vault Enterprise; transit+convergent fallback on OSS). |
| `VAULT_TOKEN_TTL_SECONDS` | `300` | The cleanup sidecar rotates the encode key every N seconds and keeps the previous key version decryptable, so minted PII tokens die after `(ttl, 2×ttl]` — 5–10 min with the default. |
| `VAULT_TOKEN_TTL_GRACE_VERSIONS` | `1` | How many previous key versions stay decryptable after rotation. |
| `SCANNER_VAULT_URL` | *(empty)* | Vault endpoint for the scanner, e.g. `http://localhost:8200`. Empty → Vault integration off. Set automatically by `docker-compose.alpha.yml`. |
| `SCANNER_VAULT_TOKEN` | — | Token the scanner uses to talk to Vault. |

Advanced (manual mode only): `SCANNER_VAULT_ENGINE` (`auto`/`tokenization`/`transit`),
`SCANNER_VAULT_TIMEOUT_MS` (`200`), `SCANNER_VAULT_BREAKER_FAIL_MAX` (`5`),
`SCANNER_VAULT_BREAKER_RESET_TIMEOUT` (`30`). The Vault circuit breaker is always fail-closed:
if Vault is unreachable, requests that need tokenization are blocked with
`vault_unavailable_cannot_redact`.

## 12. Presidio NER (optional, ALPHA)

Non-regex PII recognition (RU passports, INN, medical terms). Requires the extra:
`pip install -e "backend[ner]"`.

| Variable | Default | Description |
|---|---|---|
| `SCANNER_PRESIDIO_ENABLED` | `false` | Enable Presidio NER detection. When off (ALPHA default) detection stays regex-only. |
| `SCANNER_PRESIDIO_LANGUAGE` | `ru` | NER language. |
| `SCANNER_PRESIDIO_MIN_SCORE` | `0.4` | Minimum NER confidence; lower-scoring hits are dropped. Regex wins deterministically on overlap. |

## 13. OPA Policy Decision Point (optional, ALPHA)

See [`docs/opa-bundles.md`](docs/opa-bundles.md) and [`policies/`](policies/).

| Variable | Default | Description |
|---|---|---|
| `SCANNER_PDP_OPA_ENABLED` | `false` (set `true` by `docker-compose.alpha.yml`) | Route verdicts through OPA Rego policies instead of hardcoded PDP rules only. |
| `SCANNER_OPA_URL` | *(empty)* | OPA endpoint, e.g. `http://localhost:8181`. |
| `SCANNER_BUNDLE_SERVICE_URL` | *(empty)* | Bundle service URL (serves `/bundles/manifest.json`), e.g. `http://localhost:8081`. |
| `SCANNER_PDP_OPA_FAIL_OPEN` | `true` | If OPA is unreachable → fall back to the local rules engine (degrade). Set `false` for fail-closed. |
| `SCANNER_OPA_TIMEOUT_MS` | `200` | OPA decision timeout. |
| `SCANNER_OPA_POLICY_PACKAGE` | `tenant_default` | Rego package used for allow/deny evaluation. |

## 14. Per-tenant circuit-breaker policies

| Variable | Default | Description |
|---|---|---|
| `SCANNER_TENANT_POLICIES` | `{}` | JSON map of tenant → fallback policy for the ML classifier breaker: `"default"` → degrade to rules-only scanning, `"strict"` → fail-closed (BLOCK + audit event `ml_unavailable`). Example: `SCANNER_TENANT_POLICIES='{"acme":"strict"}'`. |

## 15. Streaming & ML tuning

| Variable | Default | Description |
|---|---|---|
| `SCANNER_STREAMING_CHUNK_SIZE` | `8` | Tokens buffered per SSE chunk during streaming inspection (with a 20-char overlap to catch PII split across chunks). |
| `SCANNER_TOXICITY_THRESHOLD` | `0.7` | Toxicity score above which a streamed chunk is blocked. |
| `SCANNER_CLASSIFIER_FLAG_THRESHOLD` | `0.85` | ML classifier confidence above which a prompt is flagged. |
| `SCANNER_POST_FACTUM_ENABLED` | `true` | Async deep analysis (embedding + vector + ML) of allowed streamed content after the stream ends. |
| `SCANNER_POST_FACTUM_TIMEOUT_SECONDS` | `5.0` | Timeout of the post-factum analysis; results arrive via WebSocket `/v2/ws/notifications`. |

## 16. DoS protection

| Variable | Default | Description |
|---|---|---|
| `SCANNER_DOS_ENABLED` | `true` | Enable prompt size/complexity limits. |
| `SCANNER_DOS_MAX_PROMPT_CHARS` | `32768` | Maximum prompt length in characters (~8K tokens); excess → 413 + audit event. |
| `SCANNER_DOS_MAX_PROMPT_TOKENS` | `8192` | Maximum prompt length in tokens. |
| `SCANNER_DOS_COMPLEXITY_THRESHOLD` | `40000` | Complexity score limit (pathological inputs → 413). |

## 17. Alerting (ALPHA, Alertmanager)

See [`docs/alerting-setup.md`](docs/alerting-setup.md).

| Variable | Default | Description |
|---|---|---|
| `PAGERDUTY_SERVICE_KEY` | *(empty)* | PagerDuty *Events API V2* integration key. Critical alerts (HighLatency, CircuitBreakerOpen, AuditWriteFailure, VectorDBDown, MLClassifierDown) are routed here. |
| `SLACK_WEBHOOK_URL` | *(empty)* | Slack *Incoming Webhook* URL (e.g. for `#scanner-alerts`); warning-level alerts go here. |

## 18. OpenTelemetry tracing (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `SCANNER_OTEL_TRACING_ENABLED` | `true` | Enable OTel tracing (spans for fast_path / slow_path / vector_search / ml_classify / pdp_decision). |
| `SCANNER_OTEL_EXPORTER_OTLP_ENDPOINT` | `http://localhost:4317` | OTLP gRPC endpoint of the OTel Collector → Jaeger. |
| `SCANNER_OTEL_SERVICE_VERSION` | `0.2.0` | Service version reported in the OTel Resource. |
| `SCANNER_OTEL_SAMPLING_RATIO` | `1.0` | Head sampling ratio (the Collector additionally applies tail sampling: 100% errors/blocked, 10% normal). |

---

## Minimal `.env` for a working MVP stack

```env
POSTGRES_DB=scanner
POSTGRES_USER=scanner
POSTGRES_PASSWORD=<strong-password>
API_KEY_DEFAULT=<scanner-api-key-for-your-apps>
JWT_SECRET=<32+ random chars>
LLM_PROVIDER_URL=https://api.z.ai/api/paas/v4
LLM_API_KEY=<your-llm-api-key>
LLM_MODEL=glm-5.3-flash
```

Everything else can stay at its default until you enable an ALPHA profile.

## Related documents

- [`analytics/README.md`](analytics/README.md) — full project documentation (start/stop scripts, architecture, API)
- [`PRODUCTION.md`](PRODUCTION.md) — production hardening and deployment
- [`backend/app/config.py`](backend/app/config.py) — the authoritative list of `SCANNER_*` settings and defaults
