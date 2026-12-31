#!/usr/bin/env bash
# probe.sh [url] [requests] [delay-seconds]
# Output per request:  <version> <host> <variant> <status>     ("<status>" alone = no answer, 000)
# Ctrl+C (or kill) stops the requests and shows the summary.
URL="${1:-http://localhost:8080/}"
N="${2:-100}"
DELAY="${3:-0.1}"
LOG="${PROBE_LOG:-probe.log}"
: > "$LOG"

# The interruptions are measured with a clock. Counting the failed requests is not enough: a request
# without an answer can take up to 2 seconds, and starting curl is slow on Windows.
now() { local t="${EPOCHREALTIME/,/.}"; echo "${t%.*}${t#*.}"; }      # microseconds
LAST_ANSWER="" LAST_VERSION="" DOWN="" INTERRUPTIONS=()

STOP=""
trap 'STOP=yes' INT TERM

for _ in $(seq 1 "$N"); do
  LINE="$(curl -s -m 2 -w ' %{http_code}' "$URL" 2>/dev/null)"
  [ -z "$STOP" ] || break
  echo "$LINE" | tee -a "$LOG"
  case "${LINE##* }" in
    000 | 502 | 503 | 504) DOWN=yes ;;                               # nobody is serving
    *)
      T="$(now)" VERSION="${LINE%% *}"
      if [ -n "$DOWN" ] && [ -n "$LAST_ANSWER" ]; then
        INTERRUPTIONS+=("$((T - LAST_ANSWER)) $LAST_VERSION $VERSION")
      fi
      LAST_ANSWER="$T" LAST_VERSION="$VERSION" DOWN=""
      ;;
  esac
  sleep "$DELAY"
  [ -z "$STOP" ] || break
done

echo "--- summary (version variant status) ---"
awk 'NF == 1 { print "unreachable", $1; next } { print $1, (NF >= 4 ? $3 : "-"), $NF }' "$LOG" | sort | uniq -c | sort -rn
echo "--- interruptions: ${#INTERRUPTIONS[@]} ---"
for i in "${INTERRUPTIONS[@]}"; do
  echo "$i" | awk '{ printf "%.1f s without service, from %s to %s\n", $1 / 1000000, $2, $3 }'
done
[ -z "$DOWN" ] || echo "the service was still down at the end"
