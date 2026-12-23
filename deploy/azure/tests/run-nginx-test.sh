#!/bin/bash
# Real nginx: headers forged by a client must not reach the backend.
# A second server block plays the backend and echoes what it received.
set -u
cd "$(dirname "$0")/.." || exit 1
export MSYS_NO_PATHCONV=1
name=vendora-nginx-test
fake='server { listen 127.0.0.1:8080; default_type text/plain; location / { return 200 "$http_x_real_ip|$http_x_forwarded_for|$http_x_forwarded_proto|$http_host"; } }'
docker run -d --rm --name $name -e C="$(base64 -w0 nginx.conf)" -e F="$(printf %s "$fake" | base64 -w0)" --entrypoint /bin/sh nginx:1.30.9-alpine \
  -c 'echo "$C" | base64 -d > /etc/nginx/conf.d/default.conf; echo "$F" | base64 -d > /etc/nginx/conf.d/fake.conf; exec nginx -g "daemon off;"' >/dev/null || exit 1
trap 'docker stop -t 1 $name >/dev/null' EXIT
sleep 2
fails=0
ok() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1: expected [$2], got [$3]"; fails=1; fi; }
req() { docker exec $name curl -s -H 'Host: api.test.vendora.live' -H 'X-Real-IP: 1.2.3.4' -H 'X-Forwarded-For: 1.2.3.4, 9.9.9.9' -H 'X-Forwarded-Proto: http' "http://localhost:8081$1"; }
want='9.9.9.9|9.9.9.9|https|api.test.vendora.live'
ok "forged headers are replaced" "$want" "$(req /api/auth/login)"
ok "also on the SSE path" "$want" "$(req /api/notifications/stream)"
ok "robots.txt blocks crawlers" "Disallow: /" "$(req /robots.txt | tail -1)"
exit $fails
