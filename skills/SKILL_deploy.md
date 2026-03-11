# SKILL Deploy

Use this guide to run the full stack locally.

## Frontend
1. From repo root: `npm install`
2. Start Next.js: `npm run dev`
3. Frontend URL: `http://localhost:3000`

## Backend
1. Create venv (Windows): `python -m venv .venv`
2. Activate: `.venv\Scripts\activate`
3. Install deps: `pip install -r backend/requirements.txt`
4. Set API key: `set OPENAI_API_KEY=<your_key>`
5. Start API: `uvicorn backend.main:app --reload --port 8000`

## End-to-End Check
1. Open `http://localhost:3000`
2. Ask a question about GPA, workload, or prereqs.
3. Confirm backend returns `sources` and assistant reply appears in chat.

## Troubleshooting
- CORS error: ensure backend is running on port `8000`.
- Empty answers: verify `OPENAI_API_KEY` and internet access.
- Missing context: verify markdown files exist in `/skills` at repo root.

