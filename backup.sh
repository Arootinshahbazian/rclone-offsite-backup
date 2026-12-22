#!/usr/bin/env bash
# rclone off-site backup: dump databases, archive web files, upload, prune old copies.
# Usage: ./backup.sh            (uses settings from backup.conf next to this script)
#        ./backup.sh --dry-run  (shows what would be uploaded or deleted)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONF="${CONF:-$SCRIPT_DIR/backup.conf}"
[ -f "$CONF" ] || { echo "Config not found: $CONF (copy backup.conf.example)"; exit 1; }
# shellcheck source=/dev/null
source "$CONF"

DRY=""
[ "${1:-}" = "--dry-run" ] && DRY="--dry-run"

STAMP="$(date +%F_%H%M)"
WORK="${WORK_DIR:-/var/backups/rclone-work}/$STAMP"
LOG="${LOG_FILE:-/var/log/rclone-backup.log}"
LOCK="/tmp/rclone-backup.lock"

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

exec 9>"$LOCK"
flock -n 9 || { log "Another backup is running, exiting."; exit 1; }

mkdir -p "$WORK"
trap 'rm -rf "$WORK"' EXIT

log "Backup started ($STAMP)"

# 1) Databases (credentials come from ~/.my.cnf, never from this script)
if [ -n "${DATABASES:-}" ]; then
  for db in $DATABASES; do
    log "Dumping database $db"
    mysqldump --single-transaction --quick --routines --triggers "$db" \
      | gzip -6 > "$WORK/db_${db}.sql.gz"
  done
fi

# 2) Files
for path in $SOURCE_PATHS; do
  name="$(echo "$path" | sed 's#^/##; s#/#_#g')"
  log "Archiving $path"
  nice -n 10 ionice -c3 tar --exclude-from="${EXCLUDE_FILE:-/dev/null}" \
    -czf "$WORK/files_${name}.tar.gz" -C / "${path#/}"
done

# 3) Optional encryption with a public GPG key (private key stays off the server)
if [ -n "${GPG_RECIPIENT:-}" ]; then
  for f in "$WORK"/*.gz; do
    gpg --batch --yes --trust-model always -r "$GPG_RECIPIENT" -o "$f.gpg" -e "$f" && rm -f "$f"
  done
fi

# 4) Upload
DEST="$RCLONE_REMOTE/$(hostname -s)/$STAMP"
log "Uploading to $DEST"
rclone copy $DRY "$WORK" "$DEST" \
  --transfers 4 --checkers 8 --retries 3 --low-level-retries 10 \
  ${BWLIMIT:+--bwlimit "$BWLIMIT"} --log-file "$LOG" --log-level INFO

# 5) Verify the upload
if [ -z "$DRY" ]; then
  rclone check "$WORK" "$DEST" --one-way --log-file "$LOG" --log-level INFO
  log "Upload verified"
fi

# 6) Retention: remove backup folders older than KEEP_DAYS on the remote
if [ -n "${KEEP_DAYS:-}" ]; then
  log "Removing remote copies older than ${KEEP_DAYS} days"
  rclone delete $DRY "$RCLONE_REMOTE/$(hostname -s)" --min-age "${KEEP_DAYS}d" --log-file "$LOG"
  rclone rmdirs $DRY "$RCLONE_REMOTE/$(hostname -s)" --leave-root --log-file "$LOG"
fi

log "Backup finished ($STAMP)"
