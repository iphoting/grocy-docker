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

## Upgrading PHP

The PHP runtime follows the Docker Official image named in `Dockerfile`:

```dockerfile
ARG PHP_IMAGE=docker.io/library/php:8.5-fpm-trixie
```

- **Patch releases and Debian security updates** (8.5.x) need no edit. CI rebuilds `grocy-php` every Monday with a fresh pull of the base image, and on every push to `main`. On the host, `docker compose pull && docker compose up -d` picks them up.
- **A new minor or major PHP version** (for example 8.6): first check that Grocy supports it (the "Platform support" section of Grocy's README). Then change the tag in `PHP_IMAGE`, for example to `php:8.6-fpm-trixie`, and open a pull request. CI builds and smoke-tests the runtime with the current code image. Merging publishes it as `latest`, `8.6` and `8.6-YYYYMMDD`. The `8.5` tags stay as they were, so a host pinned to `grocy-php:8.5` does not move.
- **A new Debian release** (for example trixie to forky): change the suffix of the same tag and check that the `apt-get install` package names in `Dockerfile` still exist there.

The PHP version only changes the runtime. The Grocy data volume and the code image stay the same.

## Upgrading nginx

nginx is the stock Docker Official image and is not built here. Its version lives in the Compose file of the host (in `iphoting/ansible-rpi`, the role default `grocy_nginx_image`):

- **`nginx:stable-trixie`** (the host default) follows the stable line on Debian trixie. Patch releases and the yearly move to the next stable version (for example 1.30 to 1.32) arrive with `docker compose pull && docker compose up -d`, with no edit.
- **To pin a version**, use a tag such as `nginx:1.30-trixie` instead, and change it by hand to upgrade.
- **A new Debian release**: change the `-trixie` suffix.
- After a major nginx change, run `docker compose exec grocy nginx -t` to check that the Grocy site config still loads. The config in `example/nginx-grocy.conf` uses only long-standing directives.

`example/compose.yaml` pins `nginx:1.30-trixie` so that CI runs against a known version.

## First run

On an empty data volume the PHP container copies in `config.php` and the default plugins. It never overwrites an existing `config.php`, and it clears the compiled view cache whenever the Grocy version changes. Files in the data volume are owned by `www-data` (uid 33).
