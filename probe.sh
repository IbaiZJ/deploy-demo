#!/usr/bin/env bash
# probe.sh [url] [requests] [delay-seconds]
# Output per request:  <version> <host> <variant> <status>     ("<status>" alone = no answer, 000)
URL="${1:-http://localhost:8080/}"
N="${2:-100}"
DELAY="${3:-0.1}"
LOG="${PROBE_LOG:-probe.log}"
: > "$LOG"

# The real time without service. Counting the failed requests is not enough: a request without
# an answer can take up to 2 seconds, and starting curl is slow on Windows.
now() { local t="${EPOCHREALTIME/,/.}"; echo "${t%.*}${t#*.}"; }      # microseconds
LAST_OK="" FAILED="" LONGEST=0

for _ in $(seq 1 "$N"); do
  LINE="$(curl -s -m 2 -w ' %{http_code}' "$URL" 2>/dev/null)"
  echo "$LINE" | tee -a "$LOG"
  if [ "${LINE##* }" = 200 ]; then
    T="$(now)"
    if [ -n "$FAILED" ] && [ -n "$LAST_OK" ] && [ $((T - LAST_OK)) -gt "$LONGEST" ]; then LONGEST=$((T - LAST_OK)); fi
    LAST_OK="$T" FAILED=""
  else
    FAILED=yes
  fi
  sleep "$DELAY"
done

echo "--- summary (version variant status) ---"
awk 'NF == 1 { print "unreachable", $1; next } { print $1, (NF >= 4 ? $3 : "-"), $NF }' "$LOG" | sort | uniq -c | sort -rn
awk -v us="$LONGEST" 'BEGIN { printf "longest time without a correct answer: %.1f s\n", us / 1000000 }'
[ -z "$FAILED" ] || echo "(the last request failed, so the interruption was not over yet)"
