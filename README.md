# 🎄 xmas-movie-planner

**Every DuckDB capability in one run.** A family movie planner for the Christmas break that uses
DuckDB as a zero-copy query engine, a lakehouse, a reactive app backend, a server, a browser
database, an encrypted store, a pipeline engine, a terminal analytics tool and an agent toolkit.

```sh
make xmas
```

One command, under a minute, no Docker, no cloud account, no API key. The only prerequisite is
[uv](https://docs.astral.sh/uv/): `uv sync` puts a pinned DuckDB 2.0.1 CLI and dbt into `.venv/`,
everything else lands in `data/`.

![The Movie Picker page: DuckDB-Wasm in the browser talking to a DuckDB server](web/movie-picker.png)

## The story

Every year the same question comes up after the gifts are unwrapped: *what do we watch?*
So we build a **family movie planner**, and each part of it uses a different blade of the
DuckDB Swiss army knife.

| # | Step | What happens | Capability | Code |
|---|------|--------------|------------|------|
| 1 | **Find all Christmas movies** | One query joins IMDb (gzipped TSV over HTTPS), Wikidata (SPARQL), the family's Google Sheet and a local CSV. Then: which of them did Fandango list for US tickets in December? Read from 270 GB of Common Crawl Parquet over HTTPS with async I/O | Zero-Copy | [`steps/1_zero_copy.sql`](steps/1_zero_copy.sql) |
| 2 | **Christmas fever** | A DuckLake with one commit per December day, then time travel: Dec 1 next to Dec 24 | Lakehouse | [`steps/2_lakehouse.sql`](steps/2_lakehouse.sql) |
| 3 | **Family voting** | Triggers keep the leaderboard and write the audit log ("Papa voted for Die Hard again!"), with each event's details as `VARIANT` | Reactive | [`steps/3_reactive.sql`](steps/3_reactive.sql) |
| 4 | **Living room server** | DuckDB serves over the Quack protocol, the whole family votes at the same time, each from their own DuckDB client | Server | [`steps/4_server.sh`](steps/4_server.sh) |
| 5 | **Movie Picker page** | DuckDB-Wasm in the browser attaches to the Quack server, no backend in between | Interactive | [`web/index.html`](web/index.html) |
| 6 | **Private watch history** | Kids' profiles and who watched what live in an AES-256 encrypted DuckDB file | Secure | [`steps/6_secure.sql`](steps/6_secure.sql) |
| 7 | **Nightly refresh** | Export to Parquet, then dbt builds and tests a "Christmas score" per film | Pipeline | [`steps/7_pipeline.sh`](steps/7_pipeline.sh), [`dbt/`](dbt/) |
| 8 | **Is Die Hard a Christmas movie?** | `SUMMARIZE` and `bar()` charts in the terminal settle it with data | Lightweight | [`steps/8_lightweight.sql`](steps/8_lightweight.sql) |
| 9 | **Rudolph picks** | One table and one SQL function for an AI agent, in DuckDB's agent mode, with a skill that tells the agent how to use them | Agent | [`steps/9_agent.sql`](steps/9_agent.sql), [`rudolph-picks` skill](.claude/skills/rudolph-picks/SKILL.md) |
| 🎁 | **The holiday schedule** | Dec 24 to Jan 6 in one query: no repeats, mixed genres, short films on school nights | Lightweight | [`steps/10_bonus_schedule.sql`](steps/10_bonus_schedule.sql) |

Run a single step with `make xmas-1` … `make xmas-9`, `make xmas-bonus`. `make xmas-help` lists everything.

**In US theaters in December?** Step 1 also looks for our Christmas movies on Fandango (US cinema tickets) in
[Common Crawl](https://commoncrawl.org/)'s December 2025 web crawl. Its index is 300 Parquet files (about
270 GB) over HTTPS, sorted by URL, so DuckDB reads the footers, skips every row group without Fandango URLs and
fetches the rest with async I/O. It takes about 5 seconds and finds 30 of our movies, among them the *Grinch*
25th anniversary re-release. A Fandango page means the movie was listed for US tickets in December, not that
every one was screened; re-releases are the real evidence. Change the crawl with `CC_CRAWL=…`.

**Async I/O and this query.** Read-ahead barely matters here (2.5 s with it, 2.9 s with `SET read_ahead_depth = 0`),
because DuckDB skips almost all of the 270 GB and only a few requests are left to overlap. On a full scan it
does: one column of 90 million [Overture Maps](https://docs.overturemaps.org/) places on S3 (about 8,000 row
groups) took 32 to 43 s with read-ahead and 84 to 96 s without, 2.2x to 2.6x faster. Without read-ahead, each
worker thread asks for its row group and then waits; with it, a pool of async threads keeps the next requests in
flight while the workers decode. See [Asynchronous I/O in DuckDB](https://duckdb.org/2026/07/31/asynchronous-io).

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
    CC["Fandango pages<br/>Common Crawl Parquet"] --> P
    GS --> ENC[("6 · family_private.duckdb<br/>encrypted")]
    PV[Wikipedia pageviews] --> L[("2 · DuckLake")]
    P --> L
    P --> LR[("3 · living_room.duckdb<br/>triggers")]
    LR --> S["4 · Quack server"]
    S <--> C1[DuckDB CLI clients]
    S <--> W["5 · DuckDB-Wasm<br/>in the browser"]
    P --> PQ[Parquet] --> DBT["7 · dbt"] --> M[(marts.duckdb)]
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
| `data/living_room.duckdb` | The voting app: candidates, votes, leaderboard, audit log (with a `VARIANT` payload), four triggers. Served over Quack |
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

- Linux or macOS with [uv](https://docs.astral.sh/uv/), `make`, `bash`, `curl` and `python3` (only to serve the static page)
- Internet access for step 1 (IMDb and Wikidata) and for the browser page (DuckDB-Wasm from a CDN, posters from Wikipedia)

`pyproject.toml` pins `duckdb-cli==2.0.1` (the DuckDB command line client as a Python wheel), `duckdb==2.0.1`,
`dbt-core` and `dbt-duckdb`. To use your own DuckDB instead: `make xmas DUCKDB=duckdb` (2.0.1 or newer).

## Ask an agent

Step 9 builds `movie_night` and `rudolph_picks()` for AI agents. The ranking puts family votes first, then
the Christmas score and rating, and gives movies that Fandango listed in December a small push (a re-release a
bit more), so the Fandango check from step 1 feeds into the pick. The
[`rudolph-picks` skill](.claude/skills/rudolph-picks/SKILL.md) tells an agent how to use them, and DuckDB's
agent mode (`duckdb -agent`) returns compact Markdown tables instead of box drawings:

```sh
claude -p "Mia is 7 and watches with us. Max 100 minutes, not Home Alone again. What should we watch tonight?"
```

With the official [duckdb-skills](https://github.com/duckdb/duckdb-skills) plugin for Claude Code installed
(`/plugin marketplace add duckdb/duckdb-skills`, then `/plugin install duckdb-skills@duckdb-skills`), the repo's
[`.duckdb-skills/state.sql`](.duckdb-skills/state.sql) attaches the planner read-only, so
`/duckdb-skills:query "what should Mia watch tonight?"` works right away.

## Share it with the family

By default everything listens on `localhost`. To let phones and tablets on the home network vote:

```sh
make xmas-lan
# For the family: http://192.168.1.200:8000/?token=xmas-2026
#   Mia      http://192.168.1.200:8000/?token=xmas-2026&person=mia
#   Papa     http://192.168.1.200:8000/?token=xmas-2026&person=papa
#   ...
```

Send each person their own link: `&person=…` selects their name on the page (and the phone remembers it).

`make xmas-lan` runs everything like `make xmas`, with `LAN=1`, and then **clears the demo votes**: steps 3 and 4
cast example votes to show the triggers and seven concurrent writers, and your family should start from zero.
After everyone voted, run `make xmas-picks` so Rudolph and the holiday schedule use the real votes.
`make xmas-reset-votes` clears the votes again at any time. The Google Sheet only provides the family's names and
the "already watched" list, never votes.

`LAN=1` makes the Quack server listen on all interfaces over plain HTTP and the page attach with
`DISABLE_SSL true`. Set your own `QUACK_TOKEN=…`; it travels in the link.

**Phones only see a loading page?** A firewall blocks them. Many Linux desktops (Ubuntu, Omarchy and others)
turn on `ufw` with "deny incoming", and `make xmas-lan` prints a warning when that is the case. Open the two ports
for your home network only, and close them again after the holidays:

```sh
make xmas-firewall-open    # sudo ufw allow from <your subnet, e.g. 192.168.1.0/24> to ports 8000 and 9494
make xmas-firewall-close   # removes exactly those two rules
```

Both ports are needed: 8000 serves the page, and the page then talks to the Quack server on 9494 from the phone.
The rules apply to your local subnet only, so nothing becomes reachable from the internet.

**On a home server or NAS** (Unraid, UGREEN, Synology, anything with Docker):

```sh
git clone <this repo> && cd xmas-movie-planner
LAN_HOST=192.168.1.50 QUACK_TOKEN=pick-your-own docker compose up -d --build
docker compose logs -f     # prints the link once all steps ran
```

The container runs `make xmas-lan` on its first start (clean build, demo votes cleared) and keeps
family votes across restarts in a named volume (`docker compose down -v` or `make xmas-reset-votes`
resets them manually). It leaves the page (port 8000) and the Quack server (port 9494) up. FreeBSD has no official DuckDB CLI build or wheel, so there it needs a Linux
jail or VM; a Docker host is the easier home for it.

**What the server exposes.** A Quack server gives full SQL to anyone who has the token. This demo limits that:

- The served session only has `living_room.duckdb` attached: candidates, first names, votes. Ages and
  watch history are in the encrypted file, which the server never opens.
- Right after `quack_serve()`, the session runs `SET enable_external_access = false` and
  `SET lock_configuration = true`, so clients cannot read files on the host or reach the network.
- Clients can still insert, update and delete votes. That is the point of the app, and the audit log
  records every insert and update.

Keep it on the home network. For relatives elsewhere use a VPN such as Tailscale or WireGuard and
send them the VPN address. Do not forward the ports to the internet: it is plain HTTP with a shared token.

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

- **The gsheets community extension has no DuckDB 2.0 build yet** (November 2026). The sheet scripts run a
  DuckDB 1.5.6 CLI through `uvx` for that one job and switch to 2.0 automatically once a build exists.
  Reading works on 2.0 today without the extension: the sheet is public, so step 1 reads it as CSV over HTTPS. `sql/sheet_gsheets.sql`
  is ready for the day `read_gsheet()` works inside the step 1 query.
- **Concurrent writers can conflict.** Quack lets many clients write, but DuckDB uses optimistic concurrency:
  when two votes make the trigger update the same leaderboard row at the same instant, one client gets
  `Conflict on update` and has to retry. Both the CLI voters and the browser page retry. With seven voters
  you usually see two to four retries per run.
- **Quack needs matching versions.** DuckDB-Wasm 1.5 could not talk to a 2.0 server (serialization error).
  The page pins `@duckdb/duckdb-wasm@1.33.1-dev124.0`, which ships DuckDB 2.0.1.
- **The browser reaches Quack directly.** No proxy or CORS setup was needed, on localhost or across the LAN.
  Off localhost Quack defaults to HTTPS with a self-signed certificate, which browsers reject, so `LAN=1`
  turns TLS off on both ends. For anything beyond the home network put a reverse proxy with a real
  certificate in front (see the [Quack security docs](https://duckdb.org/docs/2.0/quack/security.html)).
- **Lock the server down after it starts.** `quack_serve()` needs file access to start (it looks for stored
  secrets), so `enable_external_access = false` has to come right after it, not before.
- **`VARIANT` fits an audit log.** A vote and a change of mind carry different fields. One `payload VARIANT`
  column stores both (`{'stars': 5, ...}` and `{'old_stars': 5, 'new_stars': 2, ...}`), and `payload.stars`
  reads a field directly. `variant_typeof(payload)` shows which shape each row has.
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
- **Async I/O needs a host that takes many requests.** It only applies to Parquet and uncompressed CSV, so the
  gzipped IMDb files do not benefit. I first tried the Wikipedia Parquet dataset on Hugging Face: anonymous
  clients get 3,000 requests per five minutes, and read-ahead hit HTTP 429 halfway through. Overture Maps on
  public S3 and Common Crawl over HTTPS need no account and have no such limit.
- **There is no open data on what US theaters show.** Showtimes are sold by Gracenote and others, and the only
  daily box office dataset is scraped and stopped in January 2025. Fandango pages in Common Crawl are the
  closest open signal.

## Data sources and licenses

| Source | Used for | Terms |
|--------|----------|-------|
| [IMDb non-commercial datasets](https://developer.imdb.com/non-commercial-datasets/) | Titles, runtime, genres, ratings | Personal and non-commercial use only. Read live, never redistributed here |
| [Wikidata](https://www.wikidata.org/wiki/Q28026639) | "Christmas film" tag, Wikipedia article, age rating | CC0 |
| [Wikimedia pageviews API](https://wikimedia.org/api/rest_v1/) | Daily pageviews 2025 (`seeds/wikipedia_pageviews.parquet`) | CC0 |
| [Common Crawl](https://commoncrawl.org/) columnar index, CC-MAIN-2025-51 | Fandango URLs crawled in December 2025 (only URLs, no page content) | [Terms of use](https://commoncrawl.org/terms-of-use) |
| Wikipedia page summaries | Posters on the web page (hot-linked, mostly fair-use images) | Per image |
| `seeds/family.csv`, `seeds/watched.csv` | The family (also in the Google Sheet) | Made up |

## Not verified yet

- **Docker**: `Dockerfile` and `compose.yaml` are written but were not built or run (no Docker daemon on the dev machine).
- **macOS**: uv has wheels for it, the run was only tested on Linux x86_64.
- **dbt v2 (Fusion)**: the pipeline runs on dbt-core 1.12 with dbt-duckdb. The models are plain SQL and should run on
  the v2 engine with its built-in DuckDB adapter, but that was not tried.
