# grocy-docker

[Grocy](https://grocy.info) for Docker as two images, published to GitHub's container registry by CI:

| Image | Contents | Rebuilt |
|---|---|---|
| `ghcr.io/iphoting/grocy-code` | The checksum-pinned Grocy release files (`FROM scratch`) | When the Grocy version changes |
| `ghcr.io/iphoting/grocy-php` | Docker Official `php:8.5-fpm-trixie` plus `gd` and `intl`, no Grocy code | Every push and weekly |

nginx runs the stock Docker Official image. The code image is mounted read-only at `/var/www/grocy` in both nginx and PHP-FPM with a Compose image mount (`type: image`, Docker Engine 28 or later). Only `/var/www/grocy/data` is writable; mount your data volume there. See `example/` for a working Compose file and nginx site.

Compose does not pull the source of an image mount by itself, so `docker compose pull` would skip the code image. The example adds a `grocy-code` service with `deploy.replicas: 0`: it never runs, but it makes `docker compose pull` fetch the code image, and `docker compose up -d` then recreates nginx and PHP-FPM on the new code (both checked in CI).

## Tags

- `grocy-code`: `4.8.1`, `4.8`, `latest`
- `grocy-php`: `latest`, `8.5`, `8.5-YYYYMMDD`

Both are multi-arch (`linux/amd64`, `linux/arm64`).

## Upgrading Grocy

The "Watch Grocy releases" workflow checks Grocy's latest release every day. When a newer one appears, it opens a pull request that bumps `GROCY_VERSION` and `GROCY_SHA256` (copied from GitHub's checksum for the release zip) and starts the build and smoke test on it. Read the release notes, merge, and continue at step 3. It needs "Allow GitHub Actions to create and approve pull requests" under Settings > Actions > General. You can also run it by hand from the Actions tab.

To upgrade by hand:

1. Edit the two `ARG` lines at the top of `Dockerfile`: `GROCY_VERSION` and `GROCY_SHA256` (the sha256 of `grocy_<version>.zip` from the GitHub release).
2. Open a pull request. CI builds both images and smoke-tests them. Merging publishes them.
3. On the host, take a backup, then `docker compose pull && docker compose up -d`. Open Grocy once to run its database migrations.

Grocy's database migrations are one-way. Back up before pulling a new version; going back means restoring that backup.

## Upgrading PHP

The PHP runtime is built on the Docker Official image named in both `FROM` lines of `Dockerfile`:

```dockerfile
FROM docker.io/library/php:8.5-fpm-trixie AS source
FROM docker.io/library/php:8.5-fpm-trixie AS php
```

- **Patch releases and Debian security updates** (8.5.x) need no edit. CI rebuilds `grocy-php` every Monday with a fresh pull of the base image, and on every push to `main`. On the host, `docker compose pull && docker compose up -d` picks them up.
- **A new minor or major PHP version, or a new Debian release** (for example `8.6-fpm-trixie`): Dependabot opens a pull request when the tag appears. Before merging, check that Grocy supports that PHP version (the "Platform Support" section of Grocy's README; 4.8.1 lists PHP 8.5). CI builds and smoke-tests the runtime with the current code image. Merging publishes it as `latest`, `8.6` and `8.6-YYYYMMDD`. The `8.5` tags stay as they were, so a host pinned to `grocy-php:8.5` does not move.
- **By hand**, change both `FROM` lines to the same new tag (CI fails if they differ). For a new Debian release, also check that the `apt-get install` package names still exist there.

The PHP version only changes the runtime. The Grocy data volume and the code image stay the same.

## Upgrading nginx

nginx is the stock Docker Official image and is not built here.

- **On the host** (`iphoting/ansible-rpi`, role default `grocy_nginx_image`), it runs `nginx:stable-trixie`. That tag follows the stable line on Debian trixie, so patch releases and the yearly move to the next stable version (for example 1.30 to 1.32) arrive with `docker compose pull && docker compose up -d`, with no edit. Dependabot cannot watch Ansible variables, which is why the host uses this moving tag rather than a version.
- **A new Debian release** means changing the `-trixie` suffix by hand on the host.
- **In this repository**, `example/compose.yaml` uses the same `stable-trixie` tag, so CI tests the Grocy site config against the nginx the host will run. Dependabot is not used for nginx: it cannot tell nginx's stable line (even minor versions, such as 1.30) from mainline (odd, such as 1.31), and would propose mainline.
- After a major nginx change, `docker compose exec grocy nginx -t` checks that the Grocy site config still loads.

## Upgrading Grocy itself

Dependabot cannot watch Grocy releases (they are a zip download, not an image or package); the "Watch Grocy releases" workflow does that instead (see "Upgrading Grocy" above).

## Safety checks at start

Each time the PHP container starts, before PHP-FPM:

- **Pre-upgrade backup:** when the Grocy version in the code image differs from the one the data was last used with, it saves a consistent copy of `grocy.db` to `data/backups/grocy-<previous version>-<UTC time>.db` (SQLite `VACUUM INTO`) before Grocy runs its one-way migrations. It keeps the newest 5 copies; set `GROCY_KEEP_BACKUPS` to change that. Data migrated from another image has no recorded version, so its first backup is named `grocy-unknown-…`.
- **Downgrade guard:** if the database has a migration newer than the code image knows, for example after pinning an older `grocy-code` tag, the container stops with an error instead of running old code on a newer database.

These do not replace your regular backups; `data/backups` lives on the same volume as the database.

## First run

On an empty data volume the PHP container copies in `config.php` and the default plugins. It never overwrites an existing `config.php`, and it clears the compiled view cache whenever the Grocy version changes. Files in the data volume are owned by `www-data` (uid 33).
