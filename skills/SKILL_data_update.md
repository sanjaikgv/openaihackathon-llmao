# SKILL Data Update

Use this guide to add new knowledge entries to the local markdown knowledge base.

## Steps
1. Choose the target file in `/skills`:
   - `cs_core_courses.md` for course-level details.
   - `grading_policy.md` for policy context.
   - `advisor_tips.md` for heuristic guidance.
2. Add content in concise markdown sections with clear headings.
3. Label uncertain or synthetic entries as `Demo` to avoid accidental overclaiming.
4. Keep formatting consistent with existing entries for predictable parsing.
5. Save file in UTF-8.

## Course Entry Template
Use this shape for each course:
- `## <COURSE> - <TITLE>`
- `**Avg GPA:** ... | **Workload:** ... | **Difficulty:** ...`
- `**Professors:** ...`
- `**Topics:** ...`
- `**Prereqs:** ...`
- `**Best for:** ...`

## Validation
1. Restart backend or re-run the API.
2. Call `/api/health` and confirm new markdown file appears in `loaded_skill_files`.
3. Ask a targeted question and verify `sources` includes the updated file.

