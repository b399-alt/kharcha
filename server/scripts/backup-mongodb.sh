#!/usr/bin/env sh
set -eu
# Backups hold everyone's expenses: readable by the current user only.
umask 077

: "${MONGODB_URI:?Set MONGODB_URI}"
: "${BACKUP_DIR:=./backups}"

mkdir -p "$BACKUP_DIR"
stamp="$(date -u +"%Y%m%dT%H%M%SZ")"
archive="$BACKUP_DIR/kharcha-$stamp.archive"

mongodump --uri="$MONGODB_URI" --archive="$archive" --gzip
printf 'Created %s\n' "$archive"
