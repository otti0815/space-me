# Space Me plan

## Product principles

1. People can express themselves instead of fitting every profile into one rigid template.
2. Independent servers can participate in one open social graph.
3. Self-hosting should be repeatable, observable, and safe to upgrade.
4. Retro personality must not remove accessibility, privacy, or moderation controls.
5. Core workflows remain usable without a JavaScript build chain or backend.
6. The 90s/modern-AI-slop combination is an aesthetic only, not a request for AI features.

## Architecture

- Phoenix and server-rendered HEEx templates provide the web interface.
- Ash resources and actions define accounts, profiles, posts, relationships, moderation, and federation state.
- AshPostgres and PostgreSQL provide transactional persistence.
- Oban runs federation delivery and inbox processing with retries.
- Local persistent storage holds validated image and audio uploads.
- ActivityPub provides WebFinger, actors, signed inboxes, following, posts, updates, deletes, boosts, likes, undo activities, and media attachments.
- Minimal vanilla browser JavaScript progressively enhances audio playback. Core form-based workflows do not depend on it.
- An OTP release runs behind an HTTPS reverse proxy. The supplied image runs as a non-root user and migrates before starting one app replica.

## Implementation status

### 1. Walking skeleton — implemented

The Elixir application, Ash domains, PostgreSQL migrations, authentication, base layout, design system, health check, release task, container image, Compose services, and automated tests are present.

### 2. Social core — implemented

Profiles, safe theme controls, microblog posts, photo/audio uploads, timelines, replies, boosts, likes, notifications, Top 8 friends, guestbooks, and visibility controls are present. Direct-object and reply authorization checks cover deleted, followers-only, and blocked content.

### 3. Federation — implemented, pending live interoperability validation

WebFinger, actor discovery, HTTP signatures, inbox processing, follow/accept flows, federated activities, remote actors, domain blocks, deduplication, and delivery retries are present. Tests use signed loopback requests and synthetic remote activities; no live external-server interoperability claim is made yet.

### 4. Music — implemented with player limits

Audio uploads, direct external audio URLs, track-page links, profile tracks, and a native HTML audio fallback are present. Browser localStorage preserves player settings and position, but autoplay policy and page navigation prevent a seamless-player guarantee.

### 5. Release hardening — partially implemented

Implemented: registration controls, invites, reports, blocks, mutes, domain blocks, per-file upload limits, rate limits, authorization regression tests, health checks, non-root container configuration, and manual backup/restore documentation.

Still open: account export/deletion, per-account upload quotas, scheduled backup automation, distributed rate limits, multi-replica migration coordination, S3-compatible storage, provider-specific oEmbed, third-party host templates, live federation testing, and a dedicated accessibility audit.

## Follow-up order

1. Validate a staging node against real ActivityPub servers and complete an accessibility/responsive audit.
2. Add account export/deletion and per-account storage quotas.
3. Add S3-compatible storage and provider-permitted external embeds.
4. Add scheduled encrypted backups, restore drills, and reviewed one-click host templates.
5. Design shared rate-limit and migration coordination before running multiple app replicas.

## MVP boundaries

Actual AI generation, native mobile applications, arbitrary profile JavaScript, and full Mastodon feature parity are outside the MVP. Third-party embeds are allowed only where the provider permits them; external players may require the provider's own browser JavaScript.

## Deployment requirements

Federation requires a stable public HTTPS domain and a reachable inbox. Deployments need persistent PostgreSQL and media volumes, secret management, health checks, and a tested backup/restore process. See [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).
