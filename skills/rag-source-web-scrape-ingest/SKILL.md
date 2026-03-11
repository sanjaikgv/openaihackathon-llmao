---
name: rag-source-web-scrape-ingest
description: One-shot ingestion for HTML or web-report sources into local filesystem datasets with raw plus normalized outputs. Use when collecting UT calendar pages and grade distribution report pages where data is exposed through web content instead of stable APIs.
---

# RAG Source Web Scrape Ingest

Run one-shot HTML/report scraping and write raw plus normalized outputs.

## Output contract

- Write fetched HTML and discovered links under `<outdir>/raw/`.
- Write parsed entities under `<outdir>/normalized/`.
- Include `run_meta.json` with source URL and parse strategy.

## Sources handled by this skill

- UT Austin academic calendar (`registrar.utexas.edu`)
- UT grade distribution report landing page (`reports.utexas.edu`)

## Run

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ingest-calendar-and-grades.ps1 -OutDir ".\\data\\web_sources"
```
