#!/usr/bin/env sh
set -eu

: "${MONGODB_URI:?Set MONGODB_URI}"

if [ "$#" -ne 1 ]; then
  echo "Usage: MONGODB_URI='mongodb...' sh server/scripts/restore-mongodb.sh /absolute/path/backup.archive" >&2
  exit 2
fi

archive="$1"
test -f "$archive" || {
  echo "Backup archive not found: $archive" >&2
  exit 2
}

mongorestore --uri="$MONGODB_URI" --archive="$archive" --gzip --drop
