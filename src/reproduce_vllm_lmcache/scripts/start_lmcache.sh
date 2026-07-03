#!/usr/bin/env bash
set -euo pipefail

LMCACHE_HOST="${LMCACHE_HOST:-127.0.0.1}"
LMCACHE_ZMQ_PORT="${LMCACHE_ZMQ_PORT:-5555}"
LMCACHE_HTTP_PORT="${LMCACHE_HTTP_PORT:-8080}"
LMCACHE_L1_SIZE_GB="${LMCACHE_L1_SIZE_GB:-1}"
LMCACHE_EVICTION_POLICY="${LMCACHE_EVICTION_POLICY:-LRU}"

check_port_free() {
    local port="$1"
    if lsof -nP -iTCP:"${port}" -sTCP:LISTEN >/dev/null 2>&1; then
        echo "ERROR: port ${port} is already in use."
        echo "Stop the existing process or set LMCACHE_ZMQ_PORT/LMCACHE_HTTP_PORT."
        lsof -nP -iTCP:"${port}" -sTCP:LISTEN || true
        exit 1
    fi
}

check_port_free "${LMCACHE_ZMQ_PORT}"
check_port_free "${LMCACHE_HTTP_PORT}"

lmcache server \
    --host "${LMCACHE_HOST}" \
    --port "${LMCACHE_ZMQ_PORT}" \
    --http-port "${LMCACHE_HTTP_PORT}" \
    --l1-size-gb "${LMCACHE_L1_SIZE_GB}" \
    --eviction-policy "${LMCACHE_EVICTION_POLICY}"
