# Space Me plan

## Product principles

1. People can express themselves instead of fitting every profile into one rigid template.
2. Independent servers can participate in one open social graph.
3. Self-hosting should be repeatable, observable, and safe to upgrade.
4. Retro personality must not remove accessibility, privacy, or moderation controls.
5. Core workflows remain usable without a JavaScript build chain or backend.

## Architecture

- Phoenix and server-rendered templates provide the web interface.
- Ash resources and actions define accounts, profiles, posts, relationships, moderation, and federation state.
- AshPostgres and PostgreSQL provide transactional persistence.
- Oban runs federation and media jobs outside web requests.
- Local persistent storage is the default; S3-compatible storage is a deployment option.
- ActivityPub provides WebFinger, actors, signed inboxes, following, posts, updates, deletes, boosts, likes, and media attachments.
- Minimal vanilla browser JavaScript progressively enhances audio playback and selected controls. Core form-based workflows do not depend on it.

## Delivery phases

### 1. Walking skeleton

Create the Elixir application, Ash domain, database setup, authentication, base layout, design system, health checks, tests, and container configuration.

### 2. Social core

Add profiles, safe theme controls, microblog posts, photo uploads, timelines, replies, boosts, likes, notifications, Top 8 friends, and guestbook entries.

### 3. Federation

Add WebFinger, actor discovery, HTTP signatures, inbox processing, follow/accept flows, federated activities, remote actors, and delivery retries.

### 4. Music

Add audio uploads, external media links, profile tracks, and a persistent player with a native HTML fallback.

### 5. Release hardening

Add registration controls, reports, blocks, mutes, domain blocks, upload quotas, rate limits, account export/deletion, accessibility checks, integration tests, and backup/restore documentation.

## MVP boundaries

Actual AI generation, native mobile applications, arbitrary profile JavaScript, and full Mastodon feature parity are outside the MVP. Third-party embeds are allowed only where the provider permits them; external players may require the provider's own browser JavaScript.

## Deployment requirements

Federation requires a stable public HTTPS domain and a reachable inbox. Deployments need persistent PostgreSQL and media volumes, secret management, health checks, and a backup/restore process.
