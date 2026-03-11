# SKILL Frontend

Use this guide to add or modify chat UI components in the Next.js app.

## Steps
1. Open `app/page.tsx` and locate the message rendering block.
2. Add new UI state with `useState` near existing `history`, `question`, and `loading` state.
3. Render the new component inside `.chat-shell` so layout remains intact.
4. If styling is needed, add class rules in `app/globals.css` using existing color variables.
5. Keep mobile behavior valid by checking the `@media (max-width: 640px)` section.
6. If the component displays assistant content, render markdown through `ReactMarkdown` for consistency.

## Guardrails
- Do not remove starter chips unless replacing with a better onboarding pattern.
- Keep chat input pinned in `.composer` at bottom.
- Preserve `Thinking...` loading feedback.

## Quick Test
1. Run `npm install` then `npm run dev`.
2. Confirm page loads at `http://localhost:3000`.
3. Send a message and verify user bubble, loading state, and assistant bubble all render.
