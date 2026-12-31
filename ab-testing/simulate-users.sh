#!/usr/bin/env bash
# simulate-users.sh [users] [conversion-%-of-A] [conversion-%-of-B]
# On Windows it is much faster inside the router, where starting curl takes less time:
#   docker compose exec -T -e URL=http://127.0.0.1 router sh -s -- 1500 10 14 < simulate-users.sh
URL="${URL:-http://localhost:8080}"
USERS="${1:-1500}"
RATE_A="${2:-10}"
RATE_B="${3:-14}"

for _ in $(seq 1 "$USERS"); do
  JAR="$(mktemp)"
  BODY="$(curl -s -m 2 -c "$JAR" -b "$JAR" "$URL/")"     # visit: the router assigns a variant
  VARIANT="$(echo "$BODY" | awk '{ print $3 }')"
  RATE="$RATE_A"; [ "$VARIANT" = "B" ] && RATE="$RATE_B"
  if [ $((RANDOM % 100)) -lt "$RATE" ]; then
    curl -s -m 2 -o /dev/null -c "$JAR" -b "$JAR" "$URL/convert"   # the user "buys"
  fi
  rm -f "$JAR"
done
echo "simulated $USERS users"
