# Space Me

Space Me is a decentralized, self-hostable social platform inspired by personal homepages, early MySpace, and the fediverse. Each installation hosts an independent multi-user community and federates through ActivityPub. The interface mixes 90s personality with a playful modern neon/glass aesthetic; AI generation is not part of the backend or product features.

## Current capabilities

- Local accounts with bcrypt password hashing, signed sessions, first-user admin bootstrap, and open, invite-only, or closed registration.
- Customizable profiles with validated themes, avatar/banner uploads, profile music, Top 8 friends, and guestbooks.
- Microblog posts with public, unlisted, or followers-only visibility, replies, images, audio, likes, boosts, notifications, and home/local/profile timelines.
- ActivityPub WebFinger, actor and outbox documents, signed inboxes, follow/accept flows, creates, updates, deletes, likes, boosts, undo activities, and Oban-backed delivery retries.
- Reports, blocks, mutes, domain blocks, per-route rate limits, upload type/signature validation, and per-file size limits.
- Server-rendered responsive pages with reduced-motion support. Minimal vanilla browser JavaScript enhances the audio player; there is no JavaScript backend or Node.js build chain.

The audio player stores volume, position, and play state locally. Browser autoplay rules still apply, and uninterrupted playback across page loads is not guaranteed.

## Stack

- Elixir 1.18 / OTP 27 (tested with Elixir 1.18.3)
- Phoenix 1.8 and server-rendered HEEx templates
- Ash 3, AshPostgres, and AshPhoenix
- PostgreSQL 16 or newer
- Oban for background jobs
- Bandit for HTTP

See [PLAN.md](PLAN.md) for architecture, implementation status, and follow-up boundaries.

## Run with containers

Requirements: Docker Engine with the Compose plugin, a persistent host, and an HTTPS reverse proxy for a public federated node.

```sh
cp .env.example .env
# Edit .env: set the public domain, URL, and all secret placeholders.
docker compose up -d --build
docker compose ps
```

The app waits for healthy PostgreSQL, runs pending migrations, and starts the web and Oban workers. PostgreSQL and uploaded media use separate named volumes. The published HTTP port defaults to `127.0.0.1`; keep it loopback-only when the reverse proxy runs on the same host.

The first registered account becomes the administrator. Visit `/admin` to configure registration, invites, reports, and domain blocks.

Federation requires a stable public HTTPS origin. `APP_URL` is embedded in federation URLs, so changing it later can strand existing identities and posts. See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) for proxy requirements, upgrades, backups, restores, and single-replica migration limits.

## Development

Install Elixir, OTP, PostgreSQL, and the build tools required by the Hex dependencies. Adjust the local database settings in `config/dev.exs`, then run:

```sh
mix setup
mix phx.server
```

The development endpoint binds to loopback at `http://localhost:4000`. Development-only configuration is not suitable for production.

## Verification

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
mix ash.codegen --check
mix precommit
```

The test suite covers authentication, registration, social flows, authorization, profile uploads, media validation/serving, admin moderation, WebFinger/actor/outbox documents, HTTP signature tampering, inbox processing/deduplication, and rate limiting. Federation tests use local request tests and synthetic remote activities; live interoperability with an external production server still requires a staging deployment.

To assemble and check the production release locally:

```sh
MIX_ENV=prod mix deps.get
MIX_ENV=prod mix compile --warnings-as-errors
MIX_ENV=prod mix release
```

Production runtime configuration requires `DATABASE_URL` and `SECRET_KEY_BASE`; the supplied container startup also requires `RELEASE_COOKIE`, `PHX_HOST`, and `APP_URL`.

## Known follow-ups

- S3-compatible media storage and per-account storage quotas; current uploads use the local media volume and per-file limits.
- SoundCloud/YouTube/Spotify oEmbed integrations; current external music support uses direct audio URLs and track-page links.
- Account export and deletion.
- Scheduled backup automation and third-party one-click host templates; manual backup/restore commands are documented.
- Distributed rate limits and multi-replica startup migration coordination; current rate limits are per-node ETS state.
- Live cross-server interoperability testing and a dedicated accessibility audit.

Arbitrary profile JavaScript, actual AI generation, native mobile apps, and full Mastodon feature parity remain outside the current scope.
