#!/usr/bin/env bash
# rolling.sh init <version> | deploy <version> | status | down
set -euo pipefail
export MSYS_NO_PATHCONV=1                      # Git Bash on Windows: do not rewrite container paths
cd "$(dirname "$0")"
source ../lib.sh
HOST_DIR="$(pwd -W 2>/dev/null || pwd)"         # Git Bash: C:/... instead of /c/..., so Docker finds the folder

NET=rolling-net
ROUTER=rolling-router
REPLICAS="${REPLICAS:-4}"
SURGE="${SURGE:-1}"                             # how many instances are replaced in each step
STATE=.state                                   # one line per running instance: "<container> <version>"

render_router() {                              # the router's upstream list = the instances in the state file
  mkdir -p router
  cat > router/default.conf <<'EOF'
server {
  listen 80;
  location / { proxy_pass http://app; }
}
EOF
  { echo "upstream app {"; awk '{ print "  server " $1 ":8080;" }' "$STATE"; echo "}"; } > router/upstream.conf
}

reload_router() {                              # graceful: running requests finish on the old workers
  docker exec "$ROUTER" nginx -t > /dev/null 2>&1
  docker exec "$ROUTER" nginx -s reload > /dev/null 2>&1
}

wait_router() {                                # "docker run" returns before nginx listens, so wait for the first answer
  for _ in $(seq 1 50); do
    curl -fsS -m 1 -o /dev/null http://localhost:8080/ 2>/dev/null && return 0
    sleep 0.2
  done
  echo "!! the router does not answer" >&2
  exit 1
}

start_instance() {                             # start_instance <version> → prints the new container's name
  local name="app-$(printf '%04x' "$RANDOM")"
  docker run -d --name "$name" --network "$NET" "demo-app:$1" > /dev/null
  echo "$name"
}

init() {
  local version="${1:?usage: rolling.sh init <version>}" name
  docker network create "$NET" > /dev/null 2>&1 || true
  : > "$STATE"
  for _ in $(seq 1 "$REPLICAS"); do
    name="$(start_instance "$version")"
    wait_healthy "$name" 30 || { echo "!! $name is not healthy" >&2; exit 1; }
    echo "$name $version" >> "$STATE"
  done
  render_router
  docker rm -f "$ROUTER" > /dev/null 2>&1 || true
  docker run -d --name "$ROUTER" --network "$NET" -p 8080:80 \
    -v "$HOST_DIR/router:/etc/nginx/conf.d:ro" nginx:1.27-alpine > /dev/null
  wait_router
  echo "started $REPLICAS instances of $version behind http://localhost:8080"
}

deploy() {
  local new="${1:?usage: rolling.sh deploy <version>}" old name group news
  local olds=($(awk -v v="$new" '$2 != v { print $1 }' "$STATE"))    # instances that are not yet at the new version

  while [ "${#olds[@]}" -gt 0 ]; do
    group=("${olds[@]:0:$SURGE}")                                    # the old instances of this step
    olds=("${olds[@]:$SURGE}")
    news=()
    for old in "${group[@]}"; do                                     # 1. surge: the extra instances
      news+=("$(start_instance "$new")")
    done
    for name in "${news[@]}"; do                                     # 2. wait until they are ready
      if ! wait_healthy "$name" "${HEALTH_TIMEOUT:-15}"; then
        echo "!! $name did not become healthy: the rollout is STOPPED. The remaining old instances keep serving." >&2
        docker rm -f "${news[@]}" > /dev/null
        exit 1
      fi
    done
    for old in "${group[@]}"; do                                     # 3. new instances in, old instances out of the router
      { grep -v "^$old " "$STATE" || true; } > "$STATE.tmp"
      mv "$STATE.tmp" "$STATE"
    done
    for name in "${news[@]}"; do echo "$name $new" >> "$STATE"; done
    render_router
    reload_router
    sleep 1                                                          # 4. let the in-flight requests finish
    docker stop -t 10 "${group[@]}" > /dev/null                      # 5. graceful stop (SIGTERM), then remove
    docker rm "${group[@]}" > /dev/null
    echo "replaced ${group[*]} with ${news[*]} ($new)"
    sleep "${STEP_DELAY:-2}"
  done
  echo "rollout of $new finished"
}

case "${1:-}" in
  init)   shift; init "$@" ;;
  deploy) shift; deploy "$@" ;;
  status) cat "$STATE" ;;
  down)   docker rm -f "$ROUTER" $(awk '{ print $1 }' "$STATE" 2>/dev/null) > /dev/null 2>&1 || true
          docker network rm "$NET" > /dev/null 2>&1 || true
          rm -f "$STATE" ;;
  *)      echo "usage: rolling.sh init <version> | deploy <version> | status | down" >&2; exit 1 ;;
esac
