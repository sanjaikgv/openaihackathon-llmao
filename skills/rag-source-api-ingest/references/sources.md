# Source Mapping

- Primary source: https://www.ratemyprofessors.com/search/professors/1255?q=*
- Method order:
  1. Query backend JSON/GraphQL-style endpoint.
  2. Scrape embedded JSON from search HTML.
  3. Scrape visible cards from HTML.

## Output schema

Each normalized record includes:

- `source`
- `ingested_at_utc`
- `school_id`
- `professor_name`
- `department`
- `avg_rating`
- `would_take_again_pct`
- `num_ratings`
- `profile_url`
- `method`

