#!/usr/bin/env bash
# Read-only drift check. Also catches rebuilt tags and Alpine-only PHP updates.
set -euo pipefail
image=$(awk 'NR == 1 && $1 == "FROM" {print $2}' Dockerfile)
[[ "$image" =~ ^privatebin/nginx-fpm-alpine:([0-9]+\.[0-9]+\.[0-9]+)@sha256:[0-9a-f]{64}$ ]]
version=${BASH_REMATCH[1]}
latest=$(curl --retry 3 -fsSL https://api.github.com/repos/PrivateBin/PrivateBin/releases/latest | jq -er .tag_name)
digest=$(docker buildx imagetools inspect "${image%@*}" | awk '/^Digest:/ {print $2}')
# Resolve the amd64 image ID without changing the local multi-arch tag.
base=$(printf 'FROM %s\n' "$image" | docker build --platform linux/amd64 -q -)
php=$(docker run --rm --platform linux/amd64 --user root --entrypoint apk "$base" \
    --no-cache list --available php85 | awk '/^php85-[0-9]/ {sub(/^php85-/, "", $1); print $1}')
[[ "$php" =~ ^8\.5\.[0-9]+-r[0-9]+$ && "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
echo "PrivateBin release $latest, manifest for $version $digest, Alpine php85=$php"
result=0
if [[ "$latest" != "$version" ]]; then
    echo "::error::PrivateBin $latest is available. Review release notes and the matching container."
    result=1
fi
if [[ "$digest" != "${image#*@}" ]]; then
    echo "::error::The official $version image was rebuilt. Review the new digest."
    result=1
fi
if ! grep -Fqx "RUN apk --no-cache add --upgrade php85=$php \\" Dockerfile; then
    echo "::error::Review the Alpine package pin and PHP floor for php85=$php."
    result=1
fi
exit "$result"
