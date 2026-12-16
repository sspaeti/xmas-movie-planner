# The whole demo in one container: builds the data on start, then serves
# the Movie Picker page (8000) and the DuckDB Quack server (9494) to the home network.
FROM ghcr.io/astral-sh/uv:python3.13-bookworm-slim

RUN apt-get update \
    && apt-get install -y --no-install-recommends make curl ca-certificates iproute2 util-linux \
    && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen

COPY . .

ENV LAN=1
EXPOSE 8000 9494
# First start runs `make xmas-lan` (clean build + clears demo votes so the family starts from zero).
# Subsequent restarts keep existing family votes and just bring both servers back up.
CMD ["sh", "-c", "if [ ! -f data/living_room.duckdb ]; then make xmas-lan; else make xmas-serve; fi && tail -f data/server.log data/web.log"]
