# 🛡️ OryaSecurity

### The security layer for your LLM traffic — drop-in, open-source, self-hosted

**LLM Security Scanner** — an inline security proxy between your AI app and any
OpenAI-compatible LLM provider. Inspects prompts **and** generations in both directions,
blocks PII leaks, secrets and prompt-injection attacks, and gives SecOps a full audit trail.

<p align="center">
  <img src="assets/demo.gif" alt="OryaSecurity — 30-second demo: scanning prompts for SSN, prompt injection, email and benign traffic" width="720">
</p>

<p align="center">
  <a href="https://reider85.github.io/OryaSecurity/">Website</a> ·
  <a href="#-quick-start">Quick Start</a> ·
  <a href="#-why-oryasecurity">Why OryaSecurity</a> ·
  <a href="analytics/README.md">Full Documentation</a> ·
  <a href="analytics/ROADMAP.md">Roadmap</a> ·
  <a href="CONTRIBUTING.md">Contributing</a>
</p>

[![Python](https://img.shields.io/badge/Python-3.12-3776AB?logo=python&logoColor=white)](https://www.python.org/)
[![FastAPI](https://img.shields.io/badge/FastAPI-0.115-009688?logo=fastapi&logoColor=white)](https://fastapi.tiangolo.com/)
[![Next.js](https://img.shields.io/badge/Next.js-16-000000?logo=next.js&logoColor=white)](https://nextjs.org/)
[![PostgreSQL](https://img.shields.io/badge/PostgreSQL-16-4169E1?logo=postgresql&logoColor=white)](https://www.postgresql.org/)
[![Redis](https://img.shields.io/badge/Redis-7-DC382D?logo=redis&logoColor=white)](https://redis.io/)
[![Docker](https://img.shields.io/badge/Docker-Compose-2496ED?logo=docker&logoColor=white)](https://www.docker.com/)
[![License](https://img.shields.io/badge/License-Apache--2.0-blue)](LICENSE.md)
[![Phase](https://img.shields.io/badge/phase-MVP%20%2B%20ALPHA-orange)](analytics/ROADMAP.md)
[![Stars](https://img.shields.io/github/stars/reider85/OryaSecurity?style=social)](https://github.com/reider85/OryaSecurity/stargazers)

---

## 🚀 Quick Start

```bash
git clone https://github.com/reider85/OryaSecurity.git
cd OryaSecurity
cp .env.example .env          # set LLM_API_KEY, API_KEY_DEFAULT, JWT_SECRET
docker compose --profile ui up -d
```

Ready. Web dashboard → **http://localhost:3000** · API → **http://localhost:8000/docs**

Scan your first prompt:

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

## ✨ Why OryaSecurity

| | |
|---|---|
| 🔍 | **PII & secrets** — SSN, passports, emails, AWS keys, JWT, credit cards (Luhn); 29 editable YAML rules, hot-reload |
| 🛡️ | **Prompt injection & jailbreaks** — regex + ML classifier (DeBERTa-v3) + vector similarity search over 10K known attacks |
| 🌊 | **Streaming-safe** — inspects SSE responses chunk-by-chunk (N=8 tokens) and terminates the stream the moment a violation appears |
| 🎯 | **Fast** — two-tier pipeline: cache + rules in < 1 ms, deep ML path p99 < 50 ms |
| 📊 | **Auditable** — every decision written to PostgreSQL with PII redacted, policy version and ML explainability |
| 📜 | **Policy-as-code** — OPA + Rego, OWASP LLM Top 10 mapping, versioned cosign-signed bundles, per-tenant presets |
| 🗝️ | **Reversible redaction** — HashiCorp Vault tokenizes PII and can detokenize it when the LLM echoes it back |
| 🎨 | **SecOps dashboard** — live metrics, audit log, YAML rule editor, latency breakdowns, cache and config management |
| 📈 | **Observable** — OTel traces (Jaeger), Prometheus metrics, Loki logs, Grafana dashboards, PagerDuty/Slack alerts |
| 🔌 | **Resilient** — per-upstream circuit breakers: degrade to rules-only scanning instead of failing your AI app |

**15+ features in detail** → [Full Documentation](analytics/README.md)

---

## 🧭 Status

| Phase | Scope | Status |
|---|---|:--:|
| **MVP** | Reverse proxy, rule engine, cache, audit, PDP, Web UI | 🟡 ~85% |
| **ALPHA** | Streaming, ML, Qdrant, OPA, Vault, observability | 🟢 52/53 prompts |
| **BETA / GA** | Multi-tenancy, HA, compliance | ⏳ planned |

The project is built **prompt-by-prompt** with AI assistants — every epic's prompts and their
verified implementation status are documented in
[analytics/MVP-PROMPTS.md](analytics/MVP-PROMPTS.md),
[analytics/ALPHA-PROMPTS.md](analytics/ALPHA-PROMPTS.md) and
[analytics/README.md](analytics/README.md).

---

## 📚 Documentation

Everything lives in **[analytics/README.md](analytics/README.md)** — architecture diagrams,
prompt-by-prompt implementation status, full API reference, configuration, testing and ops guides:
[docs/](docs/) (API, ML, OPA, Vault, Qdrant, Envoy, alerting) ·
[PRODUCTION.md](PRODUCTION.md) · [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md).

## 🤝 Contributing & License

PRs are welcome — see [CONTRIBUTING.md](CONTRIBUTING.md).
Licensed under **Apache 2.0** ([LICENSE.md](LICENSE.md)).

---

<p align="center"><b>OryaSecurity</b> — engineering AI you can trust. ⭐ Star the repo if it helps you ship LLM apps safely.</p>
