# 🎄 xmas-movie-planner

**Every DuckDB capability in one run.** A family movie planner for the Christmas break that uses
DuckDB as a zero-copy query engine, a lakehouse, a reactive app backend, a server, a browser
database, an encrypted store, a pipeline engine, a terminal analytics tool and an agent toolkit.

```sh
make xmas
```

One command, about 30 seconds, no Docker, no cloud account, no API key. It downloads a pinned
DuckDB 2.0.1 into `.bin/` and leaves everything else in `data/`.

![The Movie Picker page: DuckDB-Wasm in the browser talking to a DuckDB server](web/movie-picker.png)

## The story

Every year the same question comes up after the gifts are unwrapped: *what do we watch?*
So we build a **family movie planner**, and each part of it uses a different blade of the
DuckDB Swiss army knife.

| # | Step | What happens | Capability | Code |
|---|------|--------------|------------|------|
| 1 | **Find all Christmas movies** | One query joins IMDb (gzipped TSV over HTTPS), Wikidata (SPARQL), the family's Google Sheet and a local CSV | Zero-Copy | [`steps/1_zero_copy.sql`](steps/1_zero_copy.sql) |
| 2 | **Christmas fever** | A DuckLake with one commit per December day, then time travel: Dec 1 next to Dec 24 | Lakehouse | [`steps/2_lakehouse.sql`](steps/2_lakehouse.sql) |
| 3 | **Family voting** | Triggers keep the leaderboard and write the audit log ("Papa voted for Die Hard again!") | Reactive | [`steps/3_reactive.sql`](steps/3_reactive.sql) |
| 4 | **Living room server** | DuckDB serves over the Quack protocol, five DuckDB clients vote at the same time | Server | [`steps/4_server.sh`](steps/4_server.sh) |
| 5 | **Movie Picker page** | DuckDB-Wasm in the browser attaches to the Quack server, no backend in between | Interactive | [`web/index.html`](web/index.html) |
| 6 | **Private watch history** | Kids' profiles and who watched what live in an AES-256 encrypted DuckDB file | Secure | [`steps/6_secure.sql`](steps/6_secure.sql) |
| 7 | **Nightly refresh** | Export to Parquet, then dbt v2 builds and tests a "Christmas score" per film | Pipeline | [`steps/7_pipeline.sh`](steps/7_pipeline.sh), [`dbt/`](dbt/) |
| 8 | **Is Die Hard a Christmas movie?** | `SUMMARIZE` and `bar()` charts in the terminal settle it with data | Lightweight | [`steps/8_lightweight.sql`](steps/8_lightweight.sql) |
| 9 | **Rudolph picks** | One table and one SQL function for an AI agent, in DuckDB's agent mode | Agent | [`steps/9_agent.sql`](steps/9_agent.sql), [`AGENTS.md`](AGENTS.md) |
| 🎁 | **The holiday schedule** | Dec 24 to Jan 6 in one query: no repeats, mixed genres, short films on school nights | Lightweight | [`steps/10_bonus_schedule.sql`](steps/10_bonus_schedule.sql) |

Run a single step with `make xmas-1` … `make xmas-9`, `make xmas-bonus`. `make xmas-help` lists everything.

## What you get

```
━━ 8 · LIGHTWEIGHT · Is Die Hard a Christmas movie? ━━

│ title           │ dec_share │ interest in December │ score │ verdict               │
│ Die Hard        │ 43%       │ █████████████████▏   │    70 │ Christmas movie       │
│ Die Hard 2      │ 35%       │ █████████████▊       │    63 │ Christmas movie       │
│ Gremlins        │ 25%       │ ██████████▏          │    51 │ Christmas-adjacent    │
│ Lethal Weapon   │ 12%       │ ████▋                │    34 │ Not a Christmas movie │
│ The Godfather   │ 9%        │ ███▌                 │     1 │ Not a Christmas movie │
```

43% of everything people read about *Die Hard* on Wikipedia in a year, they read in December.
For a movie with no Christmas link that number is 8.5%. The data says yes.

## How the pieces fit

```mermaid
graph LR
    IMDb[IMDb TSV.gz] --> Q1
    WD[Wikidata SPARQL] --> Q1
    GS[Google Sheet] --> Q1
    CSV[suspects.csv] --> Q1
    Q1["1 · one query"] --> P[(planner.duckdb)]
    GS --> ENC[("6 · family_private.duckdb<br/>encrypted")]
    PV[Wikipedia pageviews] --> L[("2 · DuckLake")]
    P --> L
    P --> LR[("3 · living_room.duckdb<br/>triggers")]
    LR --> S["4 · Quack server"]
    S <--> C1[DuckDB CLI clients]
    S <--> W["5 · DuckDB-Wasm<br/>in the browser"]
    P --> PQ[Parquet] --> DBT["7 · dbt v2"] --> M[(marts.duckdb)]
    M --> T["8 · terminal charts"]
    M --> A["9 · rudolph_picks()"]
    S --> A
    A --> B["🎁 schedule"]
    ENC --> B
```

| File | Role |
|------|------|
| `data/planner.duckdb` | Working database: the movie catalog, `movie_night`, `rudolph_picks()`, `schedule` |
| `data/lake.ducklake` + `data/lake/` | DuckLake catalog and Parquet files (swap `DATA_PATH` for `s3://…` to move it to the cloud) |
| `data/living_room.duckdb` | The voting app: candidates, votes, leaderboard, audit log, four triggers. Served over Quack |
| `data/family_private.duckdb` | Encrypted: profiles (name, age, attention span) and watch history |
| `data/marts.duckdb` | Built by dbt: `christmas_score`, `pageview_seasonality` |

## The Christmas score

A transparent 0 to 100 score, built as a dbt model ([`christmas_score.sql`](dbt/models/marts/christmas_score.sql)):

| Points | Signal | Source |
|--------|--------|--------|
| 40 | **Seasonality**: share of yearly Wikipedia pageviews that fall in December | Wikimedia pageviews |
| 30 | **Tagged** with the genre "Christmas film" | Wikidata |
| 20 | **Title** says so (Christmas, Santa, Grinch, …) | IMDb |
| 10 | **Family** or Animation genre | IMDb |

60+ is a Christmas movie, 35 to 59 is Christmas-adjacent. Wikidata tags *Ted* and *Silver Linings
Playbook* as Christmas films; the seasonality signal disagrees, and the score follows the data.
Seasonality is only available for the 46 movies in the pageview snapshot (top 40 by IMDb votes
plus the "suspects"); all other movies can reach 60 points at most.

## Requirements

- Linux or macOS, `make`, `bash`, `curl`, `tar`, `python3` (only to serve the static page)
- Internet access for step 1 (IMDb and Wikidata) and for the browser page (DuckDB-Wasm from a CDN, posters from Wikipedia)
- Optional: [dbt v2](https://docs.getdbt.com/docs/local/install-dbt?version=2) for step 7. Run `make xmas-install-dbt` to
  install it into `.tools/dbt`, then `make xmas-7 DBT=.tools/dbt/bin/dbt`. Without dbt, step 7 runs the same models
  with plain DuckDB ([`scripts/run_models.sh`](scripts/run_models.sh)), without tests or lineage.

## The Google Sheet

The family's "already watched" list and profiles live in a
[Google Sheet](https://docs.google.com/spreadsheets/d/1Dci8kYIFcTfX-QQ6yRR6MpAyxnLf751RxDgEq0jAxew) with the tabs
`family`, `watched` and (written by the planner) `schedule`.

```sh
make xmas-sheet-push   # write seeds/*.csv and the schedule to the sheet (gsheets extension, browser login)
make xmas-sheet-pull   # read the tabs with the gsheets extension into data/sheet/
```

Step 1 picks its source automatically ([`scripts/sheet_mode.sh`](scripts/sheet_mode.sh)):

1. `pulled`: `data/sheet/*.csv` exist (from `make xmas-sheet-pull`)
2. `export`: the sheet is public and has the tabs, so DuckDB reads it live over HTTPS as CSV
3. `seed`: fall back to `seeds/*.csv`

Force one with `make xmas SHEET=export` (or `gsheets`, `pulled`, `seed`). Use your own sheet with `SHEET_ID=…`.
For unattended runs set `GSHEET_KEY_FILE` to a service-account key.

## Things I learned building this

- **The gsheets community extension has no DuckDB 2.0 build yet** (November 2026). The sheet scripts use a
  DuckDB 1.5.6 binary for that one job and switch to 2.0 automatically once a build exists. `sql/sheet_gsheets.sql`
  is ready for the day `read_gsheet()` works inside the step 1 query.
- **Concurrent writers can conflict.** Quack lets many clients write, but DuckDB uses optimistic concurrency:
  when two votes make the trigger update the same leaderboard row at the same instant, one client gets
  `Conflict on update` and has to retry. Both the CLI voters and the browser page retry. With five voters
  you usually see one to three retries per run.
- **Quack needs matching versions.** DuckDB-Wasm 1.5 could not talk to a 2.0 server (serialization error).
  The page pins `@duckdb/duckdb-wasm@1.33.1-dev124.0`, which ships DuckDB 2.0.1.
- **The browser reaches Quack directly.** No proxy or CORS setup was needed on localhost. For phones on the
  Wi-Fi the server has to listen on another interface, where Quack switches to HTTPS; put a reverse proxy with
  a real certificate in front (see the [Quack security docs](https://duckdb.org/docs/2.0/quack/security.html)).
  The demo token `xmas-2026` is fine for localhost only.
- **Triggers in 2.0 are statement-level first.** `AFTER … FOR EACH STATEMENT` with `REFERENCING NEW TABLE`
  works well and can run `MERGE`. `UPDATE … FOR EACH ROW`, `BEFORE … FOR EACH ROW` and
  `UPDATE OF column` with transition tables are not supported.
- **A server lives as long as its session.** `quack_serve()` returns immediately, so
  [`scripts/server.sh`](scripts/server.sh) keeps the DuckDB process alive with an open stdin.
- **DuckLake snapshot times cannot be backdated.** Step 2 replays December 2025 as one commit per day and
  travels by version and commit message. For real history run `make xmas-snapshot` daily: it appends that
  day's IMDb ratings as a new snapshot.
- **The Wikimedia pageviews API rate-limits hard.** `make xmas` therefore uses a committed Parquet snapshot
  (43 KB). `make xmas-pageviews` refreshes it and takes about five minutes.

## Data sources and licenses

| Source | Used for | Terms |
|--------|----------|-------|
| [IMDb non-commercial datasets](https://developer.imdb.com/non-commercial-datasets/) | Titles, runtime, genres, ratings | Personal and non-commercial use only. Read live, never redistributed here |
| [Wikidata](https://www.wikidata.org/wiki/Q28026639) | "Christmas film" tag, Wikipedia article, age rating | CC0 |
| [Wikimedia pageviews API](https://wikimedia.org/api/rest_v1/) | Daily pageviews 2025 (`seeds/wikipedia_pageviews.parquet`) | CC0 |
| Wikipedia page summaries | Posters on the web page (hot-linked, mostly fair-use images) | Per image |
| `seeds/family.csv`, `seeds/watched.csv` | The family | Made up |

## Not verified yet

- **dbt v2**: the project in `dbt/` is written for the built-in DuckDB adapter but has only been run through the
  plain-DuckDB fallback.
- **Google Sheet push/pull**: needs a Google login, so `scripts/gsheet.sh` has not been run end to end.
- **macOS**: the download paths exist, the run was only tested on Linux x86_64.
