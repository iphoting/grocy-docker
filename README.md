# grocy-docker

[Grocy](https://grocy.info) for Docker as two images, published to GitHub's container registry by CI:

| Image | Contents | Rebuilt |
|---|---|---|
| `ghcr.io/iphoting/grocy-code` | The checksum-pinned Grocy release files (`FROM scratch`) | When the Grocy version changes |
| `ghcr.io/iphoting/grocy-php` | Docker Official `php:8.5-fpm-trixie` plus `gd` and `intl`, no Grocy code | Every push and weekly |

nginx runs the stock Docker Official image. The code image is mounted read-only at `/var/www/grocy` in both nginx and PHP-FPM with a Compose image mount (`type: image`, Docker Engine 28 or later). Only `/var/www/grocy/data` is writable; mount your data volume there. See `example/` for a working Compose file and nginx site.

## Tags

- `grocy-code`: `4.8.1`, `4.8`, `latest`
- `grocy-php`: `latest`, `8.5`, `8.5-YYYYMMDD`

Both are multi-arch (`linux/amd64`, `linux/arm64`).

## Upgrading Grocy

1. Edit the two `ARG` lines at the top of `Dockerfile`: `GROCY_VERSION` and `GROCY_SHA256` (the sha256 of `grocy_<version>.zip` from the GitHub release).
2. Open a pull request. CI builds both images and smoke-tests them. Merging publishes them.
3. On the host, take a backup, then `docker compose pull && docker compose up -d`. Open Grocy once to run its database migrations.

Grocy's database migrations are one-way. Back up before pulling a new version; going back means restoring that backup.

## First run

On an empty data volume the PHP container copies in `config.php` and the default plugins. It never overwrites an existing `config.php`, and it clears the compiled view cache whenever the Grocy version changes. Files in the data volume are owned by `www-data` (uid 33).
