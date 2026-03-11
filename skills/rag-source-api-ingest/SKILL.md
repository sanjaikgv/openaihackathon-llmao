---
name: rag-source-api-ingest
description: One-shot ingestion for API-oriented sources into local filesystem datasets with raw plus normalized outputs. Use when collecting professor ratings and other JSON-backed endpoints (including RateMyProfessors) for a UT advising knowledge base. Prefer package/API access first, then fall back to scraping.
---

# RAG Source API Ingest

Run one-shot API-oriented data pulls and write both raw and normalized records.

## Output contract

- Write raw payloads under `<outdir>/raw/`.
- Write normalized records under `<outdir>/normalized/`.
- Include `run_meta.json` with method, timestamp, source, and parameters.

## Sources handled by this skill

- RateMyProfessors search for school id `1255` (UT Austin) with package-first fallback workflow.

## Run

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ingest-rate-my-professors.ps1 -OutDir ".\\data\\rate_my_professors" -SchoolId 1255 -Query "*" -MaxPages 20
```

## Notes

- Method order is strict: PyPI package first, then GraphQL/API access, then HTML scraping fallback.
- Keep one-shot behavior: no scheduler, no incremental checkpointing.

