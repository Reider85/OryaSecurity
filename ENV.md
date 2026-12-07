# ⚙️ Environment Variables (ENV.md)

This is the **single reference for every environment variable** used by OryaSecurity.

All configuration is done through a `.env` file in the repository root:

```bash
cp .env.example .env
```

## How variables reach the scanner

There are **two naming levels**, and it helps to know which one you are looking at:

| Level | Example | Who reads it | Where documented |
|---|---|---|---|
| **Compose-level (plain names)** | `API_KEY_DEFAULT`, `LLM_API_KEY`, `POSTGRES_PASSWORD` | `docker-compose.yml` — substitutes them into service env, ports and healthchecks | This file, groups 1–8 |
| **Scanner-level (`SCANNER_` prefix)** | `SCANNER_QDRANT_URL`, `SCANNER_VAULT_TOKEN`, `SCANNER_TENANT_POLICIES` | `backend/app/config.py` (pydantic-settings, `env_prefix = "SCANNER_"`) directly, without any mapping | This file, groups 9–12 |

`docker-compose.yml` maps the plain names to `SCANNER_` variables, e.g.:

```yaml
SCANNER_API_KEYS: '["${API_KEY_DEFAULT:-dev-key-12345}]"]'
SCANNER_JWT_SECRET: ${JWT_SECRET}
SCANNER_LOG_LEVEL: ${LOG_LEVEL}
```

So in day-to-day use you only edit the **plain names** in `.env`. Use the `SCANNER_`-prefixed
variables when running the backend locally (`uvicorn app.main:app`) or when tuning ALPHA
components (Qdrant, Vault, OPA, Triton, Presidio, ML pipeline).

---

## 1. Required — set these first

Defaults from `.env.example` are **development-only**. Before exposing the stack anywhere
beyond `localhost`, change all four:

| Variable | Default (dev) | Description |
|---|---|---|
| `POSTGRES_PASSWORD` | `scanner` | Password of the PostgreSQL audit user. Composed into `SCANNER_DATABASE_URL` by docker-compose. |
| `API_KEY_DEFAULT` | `dev-key-12345` | API key for the scanner: `Authorization: Bearer <key>` on `/scan`, `/v1/chat/completions`, `/v2/*` and the dashboard login. Becomes `SCANNER_API_KEYS`. |
| `JWT_SECRET` | `dev-secret-change-me-...` | HMAC secret for the UI JWT tokens (API-key → JWT exchange). Rotate in production. |
| `LLM_API_KEY` | `your-zai-api-key` | Key forwarded to the upstream LLM provider. Never sent anywhere except the provider. |

## 2. Database & Redis

| Variable | Default | Description |
|---|---|---|
| `POSTGRES_DB` | `scanner` | Audit database name. |
| `POSTGRES_USER` | `scanner` | Audit database user. |
| `POSTGRES_PASSWORD` | `scanner` | Audit database password (see above). |
| `SCANNER_DATABASE_URL` | built by compose | Full async SQLAlchemy URL (`postgresql+asyncpg://...`). Override only when pointing the scanner at an external PostgreSQL. |
| `SCANNER_REDIS_URL` | built by compose | Redis URL (`redis://redis:6379/0`) for the decision cache and the embedding cache. |

## 3. LLM provider (upstream)

| Variable | Default | Description |
|---|---|---|
| `LLM_PROVIDER_URL` | `https://api.z.ai/api/paas/v4` | Base URL of the OpenAI-compatible provider the proxy forwards to. |
| `SCANNER_LLM_API_PATH` / `LLM_API_PATH` | `/chat/completions` (`.env.example`) | Path appended to the provider URL. Use `/chat/completions` for the Z.ai API, `/v1/chat/completions` for OpenAI-style endpoints. |
| `SCANNER_LLM_MODEL` / `LLM_MODEL` | `glm-5.3-flash` | Model name passed through to the provider when the client does not set one. |
| `LLM_API_KEY` | — | Bearer key for the provider (see group 1). |
| `LLM_TIMEOUT_SECONDS` / `SCANNER_LLM_TIMEOUT_SECONDS` | `30` | Upstream request timeout. After it expires the proxy returns `502`. |

## 4. Authentication & tenancy

| Variable | Default | Description |
|---|---|---|
| `API_KEY_DEFAULT` | `dev-key-12345` | The API key(s) accepted by the scanner (see group 1). |
| `JWT_SECRET` | dev value | Secret used to sign the 24-hour UI JWTs. |
| `JWT_TTL_SECONDS` | `86400` | JWT lifetime for the dashboard login. |
| `DEFAULT_TENANT_ID` | `default` | Tenant used when a request carries no `tenant_id`. |
| `SCANNER_TENANT_POLICIES` | `{}` (empty) | JSON map of tenant → ML circuit-breaker policy. `"default"` degrades to rules-only when the classifier is unavailable; `"strict"` fails closed (`BLOCK` + audit `ml_unavailable`). Example: `{"acme": "strict"}`. |

## 5. Scanner pipeline, PDP & audit

| Variable | Default | Description |
|---|---|---|
| `CACHE_TTL_SECONDS` / `SCANNER_CACHE_TTL_SECONDS` | `300` | TTL of the decision cache (`SHA256(prompt) → verdict`). |
| `PDP_DEFAULT_ACTION` | `allow` | Verdict when no rule matched and OPA gives no explicit decision. |
| `PDP_BLOCK_ON_SEVERITY` | `["high","critical"]` | Rule severities that force a `block` verdict. |
| `AUDIT_ENABLED` | `true` | Write every decision to PostgreSQL (`audit_events`). |
| `REDACT_AUDIT_PROMPT` | `true` | Mask PII/secrets (`<TYPE:HASH8>`) before persisting the prompt text. |
| `POLICY_VERSION` | `mvp-1.0` | Version stamp written to audit records. With OPA enabled the active bundle version is used automatically. |
| `RATE_LIMIT_RPS` | `100` | Requests per second per API key (sliding window in Redis) → `429` when exceeded. |
| `RULES_DIR` | `rules` (mounted to `/app/rules` in the container) | Directory with `pii.yaml` / `secrets.yaml`, hot-reloaded without restart. |
| `SCANNER_PDP_OPA_ENABLED` | `false` (set `true` by `docker-compose.alpha.yml`) | Route PDP decisions through OPA Rego policies. |
| `SCANNER_LOG_REDACTION_ENABLED` | `true` | Mask PII/secrets in structlog output before emission. |
| `LOG_LEVEL` / `SCANNER_LOG_LEVEL` | `INFO` | Log verbosity (`DEBUG`, `INFO`, `WARNING`, ...). |

## 6. Web UI (profile `ui`)

| Variable | Default | Description |
|---|---|---|
| `NEXT_PUBLIC_API_URL` | `http://localhost:8000` | Scanner API URL baked into the Next.js build at image-build time — change it **before** building the UI image if the API is not on `localhost:8000`. |

## 7. Observability stack (profile `observability`)

| Variable | Default | Description |
|---|---|---|
| `GRAFANA_USER` | `admin` | Grafana admin login (http://localhost:3001). |
| `GRAFANA_PASSWORD` | `admin` | Grafana admin password. |

## 8. Alerting (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `PAGERDUTY_SERVICE_KEY` | empty | PagerDuty *Events API V2* integration key — critical alerts (HighLatency, CircuitBreakerOpen, AuditWriteFailure, VectorDBDown, MLClassifierDown). See [docs/alerting-setup.md](docs/alerting-setup.md). |
| `SLACK_WEBHOOK_URL` | empty | Slack *Incoming Webhook* URL for warning-level alerts. |

## 9. OpenTelemetry tracing (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `SCANNER_OTEL_TRACING_ENABLED` | `true` | Emit OTel spans (fast_path / slow_path / vector_search / ml_classify / pdp_decision). |
| `SCANNER_OTEL_EXPORTER_OTLP_ENDPOINT` | `http://localhost:4317` | OTLP gRPC endpoint (OTel Collector → Jaeger). |
| `SCANNER_OTEL_SERVICE_VERSION` | `0.2.0` | `service.version` resource attribute. |
| `SCANNER_OTEL_SAMPLING_RATIO` | `1.0` | Head sampling ratio (the collector additionally tail-samples: 100% errors/blocked, 10% normal). |

## 10. ML inference: Triton, embeddings, classifier, streaming (ALPHA)

All of these are read directly with the `SCANNER_` prefix (no compose mapping). ONNX weights are
not committed; detectors degrade gracefully without them — see
[docs/ml-model-export.md](docs/ml-model-export.md) and [docs/ml-training.md](docs/ml-training.md).

| Variable | Default | Description |
|---|---|---|
| `SCANNER_TRITON_URL` | empty | gRPC endpoint of Triton Inference Server (`host:8001`). Empty → local ONNX int8 inference. |
| `SCANNER_TRITON_MODEL_NAME` | `multilingual_e5` | Triton model name for the embedding service. |
| `SCANNER_TRITON_TIMEOUT_MS` | `2000` | Triton call timeout. |
| `SCANNER_STREAMING_CHUNK_SIZE` | `8` | Tokens per inspected SSE chunk (with 20-char tail overlap across chunk boundaries). |
| `SCANNER_TOXICITY_THRESHOLD` | `0.7` | Toxicity probability that blocks a streaming chunk. |
| `SCANNER_CLASSIFIER_FLAG_THRESHOLD` | `0.85` | Classifier confidence that feeds a block decision. |
| `SCANNER_CLASSIFIER_MODEL_PATH` | `ml-models/classifier/v1/model_int8.onnx` | Classifier ONNX weights path. |
| `SCANNER_EMBEDDING_MODEL_PATH` | `ml-models/embeddings/1/model_int8.onnx` | Embedding ONNX weights path. |
| `SCANNER_EMBEDDING_CACHE_TTL_SECONDS` | `86400` | TTL of the embedding cache in Redis (24 h). |
| `SCANNER_EMBEDDING_CACHE_MAX_ENTRIES` | `1000000` | LRU cap of the embedding cache (~4 GB). |
| `SCANNER_POST_FACTUM_ENABLED` | `true` | Async deep analysis (embedding → vector → ML) after a streaming response ends. |
| `SCANNER_POST_FACTUM_TIMEOUT_SECONDS` | `5.0` | Timeout of the post-factum analysis task. |
| `SCANNER_WS_NOTIFICATIONS_ENABLED` | `true` | Push post-factum alerts over WebSocket `/v2/ws/notifications`. |
| `SCANNER_EXPLAINABILITY_ENABLED` | `true` | Compute SHAP top-token explanations for ML blocks. |

## 11. Vector search: Qdrant + snapshots (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `SCANNER_QDRANT_URL` | `http://localhost:6333` | Endpoint of the (first) Qdrant node used for vector similarity search. |
| `SCANNER_QDRANT_COLLECTION` | `prompt_attacks` | Collection with seeded attack vectors (10K, AdvBench + JailbreakBench). |
| `SCANNER_QDRANT_TOP_K` | `10` | Neighbours fetched per search. |
| `SCANNER_QDRANT_EF_SEARCH` | `64` | HNSW search breadth. |
| `SCANNER_VECTOR_MATCH_THRESHOLD` | `0.90` | Cosine similarity above which a prompt is treated as a known attack. |
| `QDRANT_URLS` | `http://localhost:6333,...6343,...6353` | Comma-separated list of Qdrant nodes to snapshot (backup script). |
| `S3_ENDPOINT` | `http://localhost:9000` | MinIO/S3 endpoint for snapshots. |
| `S3_BUCKET` / `S3_PREFIX` | `qdrant-backups` / `qdrant/snapshots` | Snapshot destination. |
| `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` | `minioadmin` | Credentials for the S3-compatible endpoint (dev defaults = MinIO root). |
| `MINIO_ROOT_USER` / `MINIO_ROOT_PASSWORD` | `minioadmin` | MinIO server credentials in the ALPHA stack. |
| `SNAPSHOT_KEEP` | `7` | Backup runs kept in S3 (a run every 6 h → ~42 h of history). |

## 12. Vault PII redaction + Presidio NER (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `VAULT_TOKEN` | empty | Root/app token for Vault (printed by `backend/scripts/vault_init.sh`). Empty → Vault integration off. |
| `VAULT_DEV_ROOT_TOKEN` | `dev-token` | Dev-mode root token when starting Vault in dev mode. |
| `VAULT_MOUNT` | `tokenization` | Secrets-engine mount path (`tokenization` on Vault Enterprise, `transit` convergent fallback on OSS). |
| `VAULT_TOKEN_TTL_SECONDS` | `300` | Key rotation interval of the cleanup sidecar: minted PII tokens die after (TTL, 2·TTL]. |
| `VAULT_TOKEN_TTL_GRACE_VERSIONS` | `1` | Previous key versions kept decryptable during rotation. |
| `SCANNER_VAULT_URL` / `SCANNER_VAULT_TOKEN` | set by `docker-compose.alpha.yml` | Vault endpoint and token inside the scanner container. |
| `SCANNER_PRESIDIO_ENABLED` | `false` | Enable Microsoft Presidio NER for non-standard PII (needs `pip install -e "backend[ner]"`). |
| `SCANNER_PRESIDIO_LANGUAGE` | `ru` | NER language. |
| `SCANNER_PRESIDIO_MIN_SCORE` | `0.4` | Confidence below which NER hits are dropped. |

## 13. DoS protection (ALPHA)

| Variable | Default | Description |
|---|---|---|
| `SCANNER_DOS_ENABLED` | `true` | Prompt size/complexity screening. |
| `SCANNER_DOS_MAX_PROMPT_CHARS` | `32768` | Max prompt length in characters (~8K tokens) → `413` + audit event. |
| `SCANNER_DOS_MAX_PROMPT_TOKENS` | `8192` | Max prompt length in tokens. |
| `SCANNER_DOS_COMPLEXITY_THRESHOLD` | `40000` | Complexity score that triggers rejection (long base64 blobs, repetition, etc.). |

---

### Production notes

- Change every credential in group 1; `JWT_SECRET` should be ≥ 32 random bytes.
- `NEXT_PUBLIC_API_URL` is a **build-time** argument — set it before the first `up --build`.
- SSL, Nginx, K8s manifests, network policies and backup strategy: [PRODUCTION.md](PRODUCTION.md).
- Vault bootstrap and HA: [docs/vault-setup.md](docs/vault-setup.md).
