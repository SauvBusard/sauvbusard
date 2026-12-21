#!/bin/sh
set -eu
export BACKUP_S3_BUCKET="${BACKUP_S3_BUCKET:-sauvbusard-backup}"
export BACKUP_S3_PATH="${BACKUP_S3_PATH:-busard.db}"
export BACKUP_S3_ENDPOINT="${BACKUP_S3_ENDPOINT:-http://s3:3900}"
export BACKUP_S3_REGION="${BACKUP_S3_REGION:-garage}"
export BACKUP_S3_ACCESS_KEY="${BACKUP_S3_ACCESS_KEY:-${S3_ACCESS_KEY:?}}"
export BACKUP_S3_SECRET_KEY="${BACKUP_S3_SECRET_KEY:-${S3_SECRET_KEY:?}}"
exec litestream "$@"
