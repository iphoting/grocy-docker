#!/bin/sh
# Prepares the Grocy data volume, then starts PHP-FPM.
# /var/www/grocy is the read-only code image; only data/ is writable.
set -eu

app=/var/www/grocy
data=$app/data
db=$data/grocy.db
backups=$data/backups
keep_backups=${GROCY_KEEP_BACKUPS:-5}

log() { echo "grocy-entrypoint: $*" >&2; }

if [ ! -f "$app/version.json" ]; then
    log "$app/version.json missing; is the code image mounted?"
    exit 1
fi
version=$(php -r 'echo json_decode(file_get_contents($argv[1]))->Version;' "$app/version.json")

mkdir -p "$data/viewcache" "$data/storage" "$data/plugins"

if [ -f "$db" ]; then
    # Downgrade guard: Grocy's database migrations are one-way. Refuse to
    # run code older than the database (8888 is Grocy's run-always
    # migration, not a schema version).
    php -r '
        $code = 0;
        foreach (glob($argv[1] . "/migrations/*.{sql,php}", GLOB_BRACE) as $f) {
            $n = (int) basename(basename($f, ".sql"), ".php");
            if ($n != 8888 && $n > $code) { $code = $n; }
        }
        try {
            $pdo = new PDO("sqlite:" . $argv[2]);
            $db = (int) $pdo->query("SELECT MAX(migration) FROM migrations WHERE migration <> 8888")->fetchColumn();
        } catch (Exception $e) {
            exit(0);  // no migrations table yet
        }
        if ($db > $code) {
            fwrite(STDERR, "grocy-entrypoint: the database is at migration $db but Grocy {$argv[3]} only knows up to $code.\n");
            fwrite(STDERR, "grocy-entrypoint: refusing to start an older Grocy on a newer database; use a newer grocy-code image or restore a backup from data/backups.\n");
            exit(1);
        }
    ' "$app" "$db" "$version"

    # Pre-upgrade backup: before a new Grocy version runs its migrations,
    # keep a consistent copy of the database (VACUUM INTO also folds in
    # any WAL), then keep only the newest $keep_backups copies.
    if ! cmp -s "$app/version.json" "$data/.grocy-version.json"; then
        previous=$(php -r 'echo @json_decode(@file_get_contents($argv[1]))->Version ?? "unknown";' "$data/.grocy-version.json")
        mkdir -p "$backups"
        target="$backups/grocy-${previous}-$(date -u +%Y%m%dT%H%M%SZ).db"
        php -r '(new PDO("sqlite:" . $argv[1]))->exec("VACUUM INTO " . (new PDO("sqlite::memory:"))->quote($argv[2]));' "$db" "$target"
        log "backed up the database to ${target#$data/} before starting Grocy $version (was $previous)"
        ls -1t "$backups"/grocy-*.db | tail -n +$((keep_backups + 1)) | while read -r old; do
            rm -f "$old"
            log "removed old backup ${old#$data/}"
        done
    fi
fi

# First run only: never overwrite an existing config.php or plugins.
[ -f "$data/config.php" ] || cp "$app/config-dist.php" "$data/config.php"
cp -an "$app/data-dist/plugins/." "$data/plugins/" 2>/dev/null || true

# Compiled views are tied to the code version: clear them when it changes.
if ! cmp -s "$app/version.json" "$data/.grocy-version.json"; then
    find "$data/viewcache" -mindepth 1 -delete
    cp "$app/version.json" "$data/.grocy-version.json"
fi

# PHP-FPM workers run as www-data (uid 33).
chown -R www-data:www-data "$data"

exec "$@"
