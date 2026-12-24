#!/bin/sh
set -eu

: "${S3_ACCESS_KEY:?}" "${S3_SECRET_KEY:?}" "${S3_BUCKETS:?}"
RPC_ADDR="${S3_RPC_ADDR:-s3:3901}"
CAPACITY="${S3_CAPACITY:-1TB}"

retry() {
  n=0
  until "$@" >/dev/null 2>&1; do
    n=$((n + 1))
    [ "$n" -ge 120 ] && { echo "giving up: $*" >&2; return 1; }
    sleep 1
  done
}

node_id=$(garage node id -q 2>/dev/null | cut -d@ -f1)
GARAGE_RPC_HOST="${node_id}@${RPC_ADDR}"
export GARAGE_RPC_HOST

retry garage status

if garage status 2>/dev/null | grep -q "NO ROLE ASSIGNED"; then
  version=$(garage layout show 2>/dev/null | sed -n 's/^Current cluster layout version: //p')
  garage layout assign -z dc1 -c "$CAPACITY" "$node_id" >/dev/null 2>&1
  garage layout apply --version $((version + 1)) >/dev/null 2>&1
  echo "layout applied"
fi

retry garage key list

if current=$(garage key info "$S3_ACCESS_KEY" --secret-key 2>/dev/null); then
  [ "$current" = "$S3_SECRET_KEY" ] || { echo "key $S3_ACCESS_KEY exists with a different secret: rotate S3_ACCESS_KEY too" >&2; exit 1; }
  echo "key present"
else
  garage key import --yes -n sauvbusard "$S3_ACCESS_KEY" "$S3_SECRET_KEY" >/dev/null
  echo "key imported"
fi

for bucket in $S3_BUCKETS; do
  garage bucket info "$bucket" >/dev/null 2>&1 || garage bucket create "$bucket" >/dev/null
  garage bucket allow --read --write --owner "$bucket" --key "$S3_ACCESS_KEY" >/dev/null
  echo "bucket $bucket ready"
done
