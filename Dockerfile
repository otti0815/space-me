FROM elixir:1.18.3-otp-27 AS build

WORKDIR /app
ENV MIX_ENV=prod LANG=C.UTF-8

RUN apt-get update \
    && apt-get install -y --no-install-recommends build-essential ca-certificates git \
    && rm -rf /var/lib/apt/lists/*

RUN mix local.hex --force && mix local.rebar --force

COPY mix.exs mix.lock ./
RUN mix deps.get --only prod && mix deps.compile

COPY config config
COPY lib lib
COPY priv priv
COPY rel rel

RUN mix compile --warnings-as-errors && mix release

FROM debian:bookworm-slim AS runtime

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl libncurses6 libssl3 libstdc++6 postgresql-client tar \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd --gid 10001 app \
    && useradd --uid 10001 --gid app --create-home app \
    && mkdir -p /var/lib/space-me/media \
    && chown -R app:app /var/lib/space-me

WORKDIR /app
COPY --from=build --chown=app:app /app/_build/prod/rel/space_me /app

USER 10001:10001
ENV PHX_SERVER=true PORT=4000 MEDIA_PATH=/var/lib/space-me/media LANG=C.UTF-8
EXPOSE 4000
STOPSIGNAL SIGTERM

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD curl --fail --silent --show-error http://127.0.0.1:4000/healthz || exit 1

CMD ["/app/bin/server"]
