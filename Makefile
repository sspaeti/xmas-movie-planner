# xmas-movie-planner: every DuckDB capability in one run.
#
#   make xmas        run all steps, start to finish
#   make xmas-help   list every target
#
# Everything is pinned and local: `uv sync` puts the DuckDB CLI and dbt into .venv/, data lands in data/.
# The only thing you need installed is uv (https://docs.astral.sh/uv/).

SHELL := /usr/bin/env bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := xmas-help

# ---- settings (override on the command line or in the environment) --------------------------
DUCKDB         ?= .venv/bin/duckdb
SHEET_ID       ?= 1Dci8kYIFcTfX-QQ6yRR6MpAyxnLf751RxDgEq0jAxew
SHEET          ?= auto
XMAS_KEY       ?= ho-ho-ho-change-me
LAN_HOST       ?=
XMAS_YEAR      ?= $(shell date +%Y)
QUACK_URI      ?= quack:localhost:9494
QUACK_TOKEN    ?= xmas-2026
WEB_PORT       ?= 8000
DBT            ?= .venv/bin/dbt
CC_CRAWL       ?= CC-MAIN-2025-51
LAN            ?= 0

export DUCKDB SHEET_ID SHEET QUACK_URI QUACK_TOKEN WEB_PORT DBT LAN LAN_HOST

SQL     = $(DUCKDB) -no-agent -bail data/planner.duckdb
BANNER  = @printf '\n\033[1;33m━━ %s ━━\033[0m\n\033[2m%s\033[0m\n\n'

# ---- the one command --------------------------------------------------------------------------
.PHONY: xmas
xmas: xmas-clean xmas-1 xmas-2 xmas-3 xmas-4 xmas-5 xmas-6 xmas-7 xmas-8 xmas-9 xmas-bonus ## Run all steps, start to finish
	@printf '\n\033[1;32m🎄 Done.\033[0m Holiday schedule: out/schedule.csv\n'
	@scripts/web.sh start | sed 's/^/   /'
	@printf '   Stop everything with: make xmas-stop\n\n'

# ---- setup ------------------------------------------------------------------------------------
.venv/bin/duckdb: pyproject.toml
	@command -v uv > /dev/null || { echo "uv is required: https://docs.astral.sh/uv/getting-started/installation/"; exit 1; }
	@uv sync --quiet
	@touch .venv/bin/duckdb
	@.venv/bin/duckdb -no-agent --version

.PHONY: xmas-setup
xmas-setup: $(DUCKDB) ## Install the pinned DuckDB CLI and dbt into .venv/ with uv
	@mkdir -p data out

# ---- the nine capabilities --------------------------------------------------------------------
.PHONY: xmas-1
xmas-1: xmas-setup ## 1 Zero-Copy: one query joins IMDb, Wikidata, a Google Sheet and a CSV, then Fandango pages from Common Crawl
	$(BANNER) "1 · ZERO-COPY · Find all Christmas movies" "One query over IMDb (TSV.gz), Wikidata (SPARQL), a Google Sheet and a local CSV. Then which of them Fandango listed in December, from 270 GB of Common Crawl Parquet with async I/O. Give it up to a minute."
	@mode=$$(scripts/sheet_mode.sh); echo "family sheet source: $$mode"; \
	 $(SQL) -cmd "SET VARIABLE sheet_id = '$(SHEET_ID)'" -cmd "SET VARIABLE cc_crawl = '$(CC_CRAWL)'" \
	        -f sql/sheet_$$mode.sql -f steps/1_zero_copy.sql

.PHONY: xmas-2
xmas-2: xmas-setup ## 2 Lakehouse: DuckLake with one commit per December day, then time travel
	$(BANNER) "2 · LAKEHOUSE · Christmas fever" "A DuckLake with one commit per December day. Time travel shows Dec 1 next to Dec 24."
	@rm -rf data/lake data/lake.ducklake data/lake.ducklake.wal
	@$(SQL) -f steps/2_lakehouse.sql

.PHONY: xmas-3
xmas-3: xmas-setup xmas-stop ## 3 Reactive: triggers keep a leaderboard and an audit log
	$(BANNER) "3 · REACTIVE · Family voting" "Triggers update the leaderboard and write the audit log on every vote."
	@rm -f data/living_room.duckdb data/living_room.duckdb.wal
	@mode=$$(scripts/sheet_mode.sh); \
	 $(SQL) -cmd "SET VARIABLE sheet_id = '$(SHEET_ID)'" -f sql/sheet_$$mode.sql -f steps/3_reactive.sql

.PHONY: xmas-4
xmas-4: xmas-setup ## 4 Server: DuckDB serves over Quack, the whole family votes at once
	$(BANNER) "4 · SERVER · Living room server" "DuckDB serves the voting database over the Quack protocol. Every family member writes at the same time."
	@steps/4_server.sh

.PHONY: xmas-5
xmas-5: xmas-setup ## 5 Interactive: a browser page with DuckDB-Wasm talks to the Quack server
	$(BANNER) "5 · INTERACTIVE · Movie Picker page" "DuckDB-Wasm in the browser attaches to the Quack server. No backend code in between."
	@scripts/server.sh start
	@scripts/web.sh start
	@echo "Open it and vote. The leaderboard updates live (the triggers from step 3 run on the server)."

.PHONY: xmas-6
xmas-6: xmas-setup ## 6 Secure: kids' profiles and watch history in an encrypted DuckDB file
	$(BANNER) "6 · SECURE · Private watch history" "Personal data goes into an AES-256 encrypted DuckDB file. Without the key it is noise."
	@if [ "$(XMAS_KEY)" = "ho-ho-ho-change-me" ]; then echo "(using the demo key; set XMAS_KEY=... for a real one)"; fi
	@rm -f data/family_private.duckdb data/family_private.duckdb.wal
	@mode=$$(scripts/sheet_mode.sh); \
	 $(SQL) -cmd "SET VARIABLE sheet_id = '$(SHEET_ID)'" -cmd "SET VARIABLE xmas_key = '$(XMAS_KEY)'" \
	        -f sql/sheet_$$mode.sql -f steps/6_secure.sql
	@scripts/check_encryption.sh

.PHONY: xmas-7
xmas-7: xmas-setup ## 7 Pipeline: export to Parquet, dbt builds and tests the Christmas score
	$(BANNER) "7 · PIPELINE · Nightly refresh" "Export to Parquet, then dbt builds and tests the Christmas score."
	@steps/7_pipeline.sh

.PHONY: xmas-8
xmas-8: xmas-setup ## 8 Lightweight: SUMMARIZE and bar() charts answer "Is Die Hard a Christmas movie?"
	$(BANNER) "8 · LIGHTWEIGHT · Is Die Hard a Christmas movie?" "SUMMARIZE and bar() charts in the terminal. One binary, no BI tool."
	@$(DUCKDB) -no-agent -readonly data/planner.duckdb -f steps/8_lightweight.sql

.PHONY: xmas-9
xmas-9: xmas-setup ## 9 Agent: one table, one SQL function, agent mode output
	$(BANNER) "9 · AGENT · Rudolph picks" "One table and one SQL function for an AI agent, served in DuckDB's compact agent mode."
	@steps/9_agent.sh

.PHONY: xmas-bonus
xmas-bonus: xmas-setup ## Bonus: the whole holiday break schedule (Dec 24 to Jan 6) in one query
	$(BANNER) "BONUS · The holiday break schedule" "Dec 24 to Jan 6: no repeats, mixed genres, short movies on school nights."
	@mkdir -p out
	@$(SQL) -cmd "SET VARIABLE xmas_key = '$(XMAS_KEY)'" -cmd "SET VARIABLE xmas_year = $(XMAS_YEAR)" -f steps/10_bonus_schedule.sql

# ---- extras -----------------------------------------------------------------------------------
.PHONY: xmas-sheet-push
xmas-sheet-push: xmas-setup ## Write the seed tabs and the schedule to the Google Sheet (gsheets extension, opens a browser login)
	@scripts/gsheet.sh push

.PHONY: xmas-sheet-pull
xmas-sheet-pull: xmas-setup ## Read the Google Sheet with the gsheets extension into data/sheet/ (used by step 1)
	@scripts/gsheet.sh pull

.PHONY: xmas-pageviews
xmas-pageviews: xmas-setup ## Refresh seeds/wikipedia_pageviews.parquet from the Wikimedia API (slow: rate limited)
	@scripts/fetch_pageviews.sh

.PHONY: xmas-snapshot
xmas-snapshot: xmas-setup ## Append today's IMDb ratings as a new DuckLake snapshot (run daily to collect real history)
	@$(DUCKDB) -no-agent -bail -f sql/daily_snapshot.sql

.PHONY: xmas-lan
xmas-lan: ## Run everything and open it to the home network; clears the demo votes so the family starts from zero
	@$(MAKE) --no-print-directory xmas LAN=1
	@scripts/reset_votes.sh | sed 's/^/   /'
	@$(MAKE) --no-print-directory xmas-picks > /dev/null
	@printf '   After the family voted, update Rudolph and the schedule: make xmas-picks\n\n'

.PHONY: xmas-reset-votes
xmas-reset-votes: ## Clear all votes on the running Quack server (the demo votes from steps 3 and 4 included)
	@scripts/reset_votes.sh

.PHONY: xmas-picks
xmas-picks: xmas-9 xmas-bonus ## Rebuild Rudolph's picks and the holiday schedule from the current votes

.PHONY: xmas-firewall-open
xmas-firewall-open: ## Let phones on the home network through ufw (ports 8000 and 9494, local subnet only; sudo)
	@scripts/firewall.sh open

.PHONY: xmas-firewall-close
xmas-firewall-close: ## Remove the ufw rules from xmas-firewall-open again (sudo)
	@scripts/firewall.sh close

.PHONY: xmas-serve
xmas-serve: xmas-setup ## Start the Quack server and the web page (after a full run)
	@scripts/server.sh start
	@scripts/web.sh start

.PHONY: xmas-stop
xmas-stop: ## Stop the Quack server and the web page
	@scripts/server.sh stop
	@scripts/web.sh stop

.PHONY: xmas-clean
xmas-clean: xmas-stop ## Stop servers and delete all generated data (keeps .venv/ and seeds/)
	@rm -rf data out dbt/target dbt/logs
	@mkdir -p data out

.PHONY: xmas-help
xmas-help: ## Show this help
	@printf '\n🎄 \033[1mxmas-movie-planner\033[0m: every DuckDB capability in one run\n\n'
	@grep -E '^[a-z0-9-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{ printf "  \033[33m%-18s\033[0m %s\n", $$1, $$2 }'
	@printf '\n'
