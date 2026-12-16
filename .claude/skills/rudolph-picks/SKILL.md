---
name: rudolph-picks
description: Recommend a Christmas movie for the family from the xmas-movie-planner DuckDB database. Use when someone asks what to watch tonight, for a Christmas or family movie pick, or about the holiday movie schedule.
---

# Rudolph picks: the family's movie recommender

Everything you need is in one DuckDB file, `data/planner.duckdb`. If it does not exist, ask the user to run `make xmas` first.

## How to query

Use the DuckDB CLI in agent mode, read-only. Agent mode returns compact Markdown tables and JSON errors.

```sh
.venv/bin/duckdb -agent -readonly data/planner.duckdb -c "<SQL>"
```

If the [duckdb-skills](https://github.com/duckdb/duckdb-skills) plugin is installed, `/duckdb-skills:query` works too: `.duckdb-skills/state.sql` already attaches the planner read-only.

## What to use

- **`rudolph_picks(...)`**: a table function that returns recommendations. Start here.
  All arguments are optional and named:

  | Argument | Default | Meaning |
  |---|---|---|
  | `kid_ages` | `[7]` | Ages of the kids watching. Only the youngest matters. `[]` means a grown-up night. |
  | `max_minutes` | `100` | Longest acceptable runtime. |
  | `not_again` | `['Home Alone']` | Titles to exclude. |
  | `min_score` | `60` | Minimum Christmas score (0 to 100). |
  | `how_many` | `5` | Number of rows. |

  ```sql
  FROM rudolph_picks(kid_ages := [7], max_minutes := 100, not_again := ['Home Alone']);
  ```

- **`movie_night`**: the table behind it. One row per well-known Christmas(-ish) movie with
  IMDb facts, `christmas_score`, `verdict`, `already_watched`, `family_votes`, `family_stars`,
  `in_us_theaters` (`re-release`, `listed` or NULL: Fandango listed it for US tickets in December 2025).
  Run `DESCRIBE movie_night` for columns and comments.
- **`schedule`**: the planned movie for each night from Dec 24 to Jan 6.
- **`movies`**: the wider catalog (all IMDb movies with 1,000+ votes).

## The family

The default example family is Papa, Mama, Grandma, three teenagers (Emma 18, Lea 17, Nora 16) and Mia (7). Always use the ages mentioned in the user's question first; when Mia watches, pass `kid_ages := [7]`, and on a grown-up night pass `[]`.

## Rules

- Read only. Never write to the database.
- Movies with `already_watched = true` were seen last year. Do not recommend them unless asked.
- `mpa_rating` is often NULL. Then fall back on genres (Family, Animation) and say that you did.
- Do not open `data/family_private.duckdb`. It is encrypted and holds personal data.
- If a pick has `in_us_theaters = 're-release'`, mention that it is back in theaters and the family could
  watch it at the cinema. `listed` only means Fandango had a page for it in December, so say "may be showing" at most.
- Answer with the pick, the runtime and one sentence on why it fits.
