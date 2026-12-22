#!/bin/sh
# Prepares the Grocy data volume, then starts PHP-FPM.
# /var/www/grocy is the read-only code image; only data/ is writable.
set -eu

app=/var/www/grocy
data=$app/data

if [ ! -f "$app/version.json" ]; then
    echo "grocy-entrypoint: $app/version.json missing; is the code image mounted?" >&2
    exit 1
fi

mkdir -p "$data/viewcache" "$data/storage" "$data/plugins"

# First run only: never overwrite an existing config.php or plugins.
[ -f "$data/config.php" ] || cp "$app/config-dist.php" "$data/config.php"
cp -an "$app/data-dist/plugins/." "$data/plugins/" 2>/dev/null || true

# Compiled views are tied to the code version: clear them when it changes.
if ! cmp -s "$app/version.json" "$data/.grocy-version.json"; then
    find "$data/viewcache" -mindepth 1 -delete
    cp "$app/version.json" "$data/.grocy-version.json"
fi

# PHP-FPM workers run as www-data (uid 33); the LinuxServer image used 1000.
chown -R www-data:www-data "$data"

exec "$@"
