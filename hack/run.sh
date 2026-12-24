#!/bin/sh
# Runs the waas UI here, as built by make build: make run.
#
# Deliveries are kept in memory, and a key is made for the run, so it needs
# nothing else. PORT is where it serves (default 8080); SEED=1 records thirty
# sample deliveries over ten days, across staging and production, a few
# failed and about half with made-up vulnerabilities, so the page has
# something to show. LOGIN is a login configuration
# (docs/ui.md, Who may read), to sign in to read; its client secrets come from
# the environment variables it names. Ctrl-C stops it, and its data goes with
# it.
set -eu

port=${PORT:-8080}
keys=$(mktemp -d)
key=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
printf %s "$key" > "$keys/local"

bin/waas-ui --keys-dir "$keys" --port "$port" ${LOGIN:+--login-config "$LOGIN"} &
ui=$!
trap 'kill $ui 2>/dev/null; rm -rf "$keys"' EXIT INT TERM

i=0
until curl -fs "http://localhost:$port/healthz" >/dev/null; do
  i=$((i + 1))
  [ "$i" -lt 50 ] || { echo "run-ui: the UI didn't start" >&2; exit 1; }
  sleep 0.2
done

# rand prints a random number from 0 to $1-1.
rand() { echo $(($(od -An -N2 -tu2 /dev/urandom) % $1)); }

# findings prints a record's "vulnerabilities" field, for service $1 and a
# policy that does $2 (warn or deny): one to eight made-up vulnerabilities.
findings() {
  n=$(($(rand 8) + 1))
  list=
  j=0
  while [ "$j" -lt "$n" ]; do
    sev=$(echo "CRITICAL HIGH HIGH MEDIUM MEDIUM MEDIUM LOW LOW UNKNOWN" | cut -d' ' -f$(($(rand 9) + 1)))
    pkg=$(echo "openssl curl zlib glibc libxml2 busybox" | cut -d' ' -f$(($(rand 6) + 1)))
    fixed=; [ "$(rand 4)" -eq 0 ] || fixed=",\"fixed\":\"1.$j.5\""
    id="CVE-2026-$((10000 + $(rand 50000)))"
    list="$list${list:+,}{\"id\":\"$id\",\"package\":\"$pkg\",\"installed\":\"1.$j.0\"$fixed,\"severity\":\"$sev\",\"url\":\"https://example.com/advisories/$id\"}"
    j=$((j + 1))
  done
  printf ',"vulnerabilities":[{"rule":"image_scan","on_violation":"%s","message":"%s: %s known vulnerabilities","vulnerabilities":[%s]}]' "$2" "$1" "$n" "$list"
}

if [ "${SEED:-}" = 1 ]; then
  services="api billing orders search gateway"
  i=0
  while [ "$i" -lt 30 ]; do
    env=staging; [ $((i % 3)) -eq 0 ] && env=production
    svc=$(echo "$services" | cut -d' ' -f$((i % 5 + 1)))
    status=success; [ $((i % 7)) -eq 3 ] && status=failure
    at=$(date -u -d "-$((i / 3)) day" +%Y-%m-%dT%H:%M:%S.000000 2>/dev/null || date -u -v-$((i / 3))d +%Y-%m-%dT%H:%M:%S.000000)
    # About half have findings; a failure's may be what denied it.
    vulns=
    if [ "$(rand 2)" -eq 0 ]; then
      on=warn; [ "$status" = failure ] && on=deny
      vulns=$(findings "$svc-acme-$env" "$on")
    fi
    curl -fs -o /dev/null -X POST "http://localhost:$port/api/record" \
      -H "Authorization: Bearer $key" -H 'Content-Type: application/json' \
      -d "{\"environment\":\"$env\",\"service\":\"$svc-acme-$env\",\"service_type\":\"backend\",\"status\":\"$status\",\"outcome\":\"built\",\"duration_seconds\":$((60 + i * 7)),\"timestamp\":\"$at\",\"commit_hash\":\"abc$((1000 + i))\",\"commit_author\":\"dev\",\"commit_message\":\"Change $i\",\"run_url\":\"https://ci.example/runs/$i\",\"image_tag\":\"build-$i-sha-abc$((1000 + i))\",\"run_id\":\"$i\",\"triggered_by\":\"dev\"$vulns}"
    i=$((i + 1))
  done
  echo "Recorded 30 sample deliveries."
fi

cat <<EOF

The waas UI: http://localhost:$port
Its key for this run: $key
Record a delivery, as waas deliver does:
  curl -X POST -H "Authorization: Bearer $key" -H 'Content-Type: application/json' http://localhost:$port/api/record \\
    -d '{"service":"api-staging","environment":"staging","status":"success"}'

EOF
wait "$ui"
