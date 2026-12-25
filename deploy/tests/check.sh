#!/usr/bin/env bash
# Run from the repository root. Nothing is sent to Render.
set -euo pipefail
export DOCKER_DEFAULT_PLATFORM=linux/amd64
tmp=$(mktemp -d)
container=
cleanup() {
    if [[ -n "$container" ]]; then docker rm -fv "$container" >/dev/null; fi
    rm -f "$tmp/conf.php"
    rmdir "$tmp"
}
trap cleanup EXIT
image=$(docker build --quiet .)
docker run --rm --entrypoint php -v "$PWD/deploy/tests:/tests:ro" "$image" /tests/security.php
docker run --rm --entrypoint php-fpm85 "$image" -v
version=$(awk -F '[:@]' 'NR == 1 {print $2}' Dockerfile)
docker run --rm --entrypoint php "$image" -r \
    'require "/srv/vendor/autoload.php"; exit(PrivateBin\Controller::VERSION === $argv[1] ? 0 : 1);' "$version"

# Only the disposable smoke instance gets the smaller limit and no throttle.
sed -e 's/^sizelimit = 50000000$/sizelimit = 1024/' \
    -e 's/^limit = 10$/limit = 0/' cfg/conf.php > "$tmp/conf.php"
chmod 644 "$tmp/conf.php"
container=$(docker run -d -p 127.0.0.1::8080 -v "$tmp/conf.php:/srv/cfg/conf.php:ro" "$image")
url="http://$(docker port "$container" 8080/tcp)"
curl -fsS --retry 10 --retry-all-errors --retry-delay 1 "$url/" -o /dev/null
python3 deploy/tests/http_smoke.py "$url"
node deploy/tests/browser.cjs "$url" "$container"
