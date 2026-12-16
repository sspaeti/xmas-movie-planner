#!/usr/bin/env bash
# Step 9: AGENT
# DuckDB 2.0 has an agent mode: when an AI agent runs the CLI, output switches to compact
# Markdown tables with row counts and JSON errors, which costs far fewer tokens.
# The rudolph-picks skill (.claude/skills/) tells the agent which table and function to use.
set -euo pipefail
DUCKDB="${DUCKDB:-.venv/bin/duckdb}"
QUACK_URI="${QUACK_URI:-quack:localhost:9494}"
QUACK_TOKEN="${QUACK_TOKEN:-xmas-2026}"

scripts/server.sh start > /dev/null
"$DUCKDB" -no-agent -bail data/planner.duckdb \
    -cmd "SET VARIABLE quack_uri = '$QUACK_URI'" -cmd "SET VARIABLE quack_token = '$QUACK_TOKEN'" \
    -f steps/9_agent.sql

question='Mia is 7 and watches with us. Max 100 minutes, not Home Alone again. What should we watch tonight?'
echo "The question:  \"$question\""
echo "What the agent runs, and what it gets back (duckdb -agent):"
echo
echo "  .venv/bin/duckdb -agent -readonly data/planner.duckdb -c \"FROM rudolph_picks(kid_ages := [7], max_minutes := 100, not_again := ['Home Alone'])\""
echo
"$DUCKDB" -agent -readonly data/planner.duckdb \
    -c "FROM rudolph_picks(kid_ages := [7], max_minutes := 100, not_again := ['Home Alone']);" 2>&1
echo
echo "Try it with a real agent (uses the rudolph-picks skill and the DuckDB CLI in agent mode):"
echo "  claude -p \"$question\""
