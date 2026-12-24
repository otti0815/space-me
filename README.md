# Space Me

Space Me is a decentralized, self-hostable social platform inspired by the personality of early personal homepages and the fediverse. Each installation can host a community, while ActivityPub connects it to other servers.

## Direction

- Multi-user profiles with themes, Top 8 friends, guestbooks, and profile music.
- Microblogging with photos, audio, replies, boosts, likes, and visibility controls.
- ActivityPub federation rather than a proprietary central network.
- Audio uploads and external media links.
- A playful retro/futuristic interface that remains responsive and accessible.
- One-command container deployment with persistent storage and backups.

## Technical stack

The application uses Elixir, Phoenix, Ash, AshPostgres, AshPhoenix, PostgreSQL, and Oban. The server renders the core interface; no Node.js or JavaScript backend is required. Only minimal vanilla browser JavaScript is used for progressive enhancement, principally persistent audio playback.

See [PLAN.md](PLAN.md) for the architecture, delivery phases, and MVP boundaries.

## Status

The project is being built incrementally. Federation requires a stable public HTTPS domain; container deployment alone does not provide a public identity or HTTPS.
