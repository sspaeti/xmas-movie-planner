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
# `make xmas` runs all steps and leaves both servers running; tail keeps the container alive.
CMD ["sh", "-c", "make xmas LAN=1 && tail -f data/server.log data/web.log"]
