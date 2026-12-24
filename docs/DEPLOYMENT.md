# Deployment

## Requirements

- Docker Engine with the Compose plugin.
- A stable public DNS name for a federated node.
- An HTTPS reverse proxy that forwards the original `Host` header and `X-Forwarded-Proto`.
- Persistent storage for both PostgreSQL and uploaded media.

The container listens for HTTP on port 4000. TLS should be terminated by the reverse proxy. ActivityPub requires a stable public HTTPS origin; running a container alone does not provide one. `APP_URL` must exactly match that public origin because it is embedded in actor, post, and media URLs.

## Start a node

1. Copy `.env.example` to `.env` and replace every placeholder. Use `mix phx.gen.secret` for `SECRET_KEY_BASE` and a separate cryptographically random value for `RELEASE_COOKIE`.
2. Set `PHX_HOST` to the public DNS name and `APP_URL` to its HTTPS origin, without a trailing slash.
3. Use a long, random, URL-safe `POSTGRES_PASSWORD`. Compose interpolates it into `DATABASE_URL`; characters such as `@`, `:`, `/`, and `%` require URL encoding and are therefore best avoided.
4. Start the node:

   ```sh
   docker compose up -d --build
   docker compose ps
   ```

Compose waits for PostgreSQL to become healthy. The app then runs all pending migrations and starts its web and Oban workers. The default `BIND_ADDRESS=127.0.0.1` publishes HTTP only on the host's loopback interface. Keep that setting when the reverse proxy runs on the same host. Set `BIND_ADDRESS` only when a remote proxy or direct HTTP access is intentionally required.

The first registered account becomes the administrator. Open `/admin` immediately and select invite-only or closed registration as appropriate. Invites, reports, registration mode, and domain blocks are managed there.

For a generic container platform, build the `Dockerfile` and provide `DATABASE_URL`, `SECRET_KEY_BASE`, `RELEASE_COOKIE`, `PHX_HOST`, and `APP_URL`. Set `PHX_SERVER=true`, mount persistent storage at `/var/lib/space-me/media`, and ensure the database is ready before `/app/bin/server` runs. The image's default command migrates and then starts the release.

## Reverse proxy

Forward requests to the published app port and preserve `Host`. Set `X-Forwarded-Proto` to `https` so Phoenix's production SSL redirection and secure URL handling work correctly. Do not terminate TLS inside two different layers or change the public origin after accounts and federated posts have been created.

Check `https://your-domain.example/healthz`. It returns 200 only when the application can query PostgreSQL.

## Upgrades

Back up first, then run:

```sh
docker compose pull
docker compose up -d --build
```

The startup command applies pending migrations. Run one app replica: automatic startup migration does not provide leader election for multiple replicas. Review release notes before upgrading because a rolled-back application may not be compatible with a newer database schema.

## Backup

Store `.env` separately in a secret manager. Do not commit it or include it in world-readable backups. For a consistent database/media snapshot, briefly stop the app:

```sh
mkdir -p backups
chmod 700 backups
stamp=$(date -u +%Y%m%dT%H%M%SZ)
mkdir -p "backups/$stamp"
docker compose stop app
docker compose exec -T db sh -c 'pg_dump --format=custom --username="$POSTGRES_USER" --dbname="$POSTGRES_DB"' > "backups/$stamp/database.dump"
docker compose run --rm --no-deps -T --entrypoint tar app -C /var/lib/space-me -czf - media > "backups/$stamp/media.tar.gz"
docker compose start app
```

Verify that both files are nonempty and test restores periodically. Keep backups encrypted and access-controlled; they contain private account data, password hashes, and federation keys.

## Restore

Replace `backups/YYYYMMDDTHHMMSSZ` with the snapshot directory. Restoring replaces current database records and media:

```sh
restore=backups/YYYYMMDDTHHMMSSZ
docker compose stop app
docker compose exec -T db sh -c 'pg_restore --username="$POSTGRES_USER" --dbname="$POSTGRES_DB" --clean --if-exists --no-owner' < "$restore/database.dump"
docker compose run --rm --no-deps -T --entrypoint sh app -c 'find /var/lib/space-me/media -mindepth 1 -maxdepth 1 -exec rm -rf {} +'
docker compose run --rm --no-deps -T --entrypoint tar app -C /var/lib/space-me -xzf - < "$restore/media.tar.gz"
docker compose start app
```

Use the same `APP_URL` and `SECRET_KEY_BASE` as the original node. Changing the origin strands existing federation URLs; changing the secret invalidates signed sessions. A full disaster recovery also needs the original `.env` values from the secret manager.

## Operations and limits

- `docker compose logs -f app` shows application and worker logs.
- `docker compose exec app /app/bin/space_me remote` opens an authenticated release shell; protect access to it because it can read application data.
- Upload storage is local to the media volume. S3-compatible storage and distributed rate limiting are not implemented.
- The audio player saves volume, position, and play state in the browser, but browsers may block autoplay and playback is not guaranteed to continue seamlessly across page loads.
- Account export/deletion, provider-specific oEmbed integrations, automated backup scheduling, and one-click third-party host templates are follow-up work.
