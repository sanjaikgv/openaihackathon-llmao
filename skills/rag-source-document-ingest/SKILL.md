---
name: rag-source-document-ingest
description: One-shot ingestion for document-centric sources into local filesystem datasets with raw plus normalized outputs. Use when crawling shared folders and downloading handbooks or PDFs (for example UT graduate handbooks hosted in Box).
---

# RAG Source Document Ingest

Run one-shot document discovery and download for shared document hubs.

## Output contract

- Write landing pages and downloaded documents under `<outdir>/raw/`.
- Write normalized document metadata under `<outdir>/normalized/documents.json`.
- Include `run_meta.json` with attempted methods and counts.

## Sources handled by this skill

- UT Austin Graduate Program Handbooks (Box shared folder)

## Run

```powershell
powershell -ExecutionPolicy Bypass -File scripts/ingest-box-handbooks.ps1 -OutDir ".\\data\\graduate_handbooks"
```
