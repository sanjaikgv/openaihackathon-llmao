---
name: rag-source-portal-ingest
description: One-shot ingestion for search form or portal-backed sources into local filesystem datasets with raw plus normalized outputs. Use when collecting data from query portals such as UTDirect syllabi search pages.
---

# RAG Source Portal Ingest

Run one-shot portal queries and write both raw pages and normalized rows.

## Output contract

- Write request and response HTML under `<outdir>/raw/`.
- Write normalized row results under `<outdir>/normalized/records.json`.
- Include `run_meta.json` with query parameters.

## Sources handled by this skill

- UTDirect course docs/syllabi search

## Run

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ingest-utdirect-syllabi.ps1 -OutDir ".\\data\\syllabi" -Year 2025 -Semester 2 -CourseType "In Residence"
```
