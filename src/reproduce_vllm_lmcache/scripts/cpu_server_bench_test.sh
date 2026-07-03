#!/usr/bin/env bash
set -euo pipefail

ZMQ_PORT="${LMCACHE_ZMQ_PORT:-5555}"
HTTP_PORT="${LMCACHE_HTTP_PORT:-8080}"
TRANSFER_MODE="${LMCACHE_BENCH_TRANSFER_MODE:-lmcache_driven}"
BENCH_NUM_TOKENS="${BENCH_NUM_TOKENS:-512}"
BENCH_NUM_REQUESTS="${BENCH_NUM_REQUESTS:-3}"
HEALTHCHECK_TIMEOUT="${LMCACHE_HEALTHCHECK_TIMEOUT:-60}"
SERVER_LOG="${LMCACHE_LOG_FILE:-/tmp/lmcache_cpu_server_bench.log}"

check_port_free() {
    local port="$1"
    if lsof -nP -iTCP:"${port}" -sTCP:LISTEN >/dev/null 2>&1; then
        echo "ERROR: port ${port} is already in use."
        echo "Stop the existing process or set LMCACHE_ZMQ_PORT/LMCACHE_HTTP_PORT."
        lsof -nP -iTCP:"${port}" -sTCP:LISTEN || true
        exit 1
    fi
}

check_port_free "${ZMQ_PORT}"
check_port_free "${HTTP_PORT}"

rm -f "${SERVER_LOG}"

lmcache server \
    --host 127.0.0.1 \
    --port "${ZMQ_PORT}" \
    --http-port "${HTTP_PORT}" \
    --l1-size-gb 1 \
    --eviction-policy LRU \
    >"${SERVER_LOG}" 2>&1 &
SERVER_PID=$!

cleanup() {
    if kill -0 "${SERVER_PID}" 2>/dev/null; then
        kill "${SERVER_PID}" 2>/dev/null || true
        wait "${SERVER_PID}" 2>/dev/null || true
    fi
}
trap cleanup EXIT

for _ in $(seq 1 "${HEALTHCHECK_TIMEOUT}"); do
    if ! kill -0 "${SERVER_PID}" 2>/dev/null; then
        echo "ERROR: lmcache server exited before becoming healthy."
        tail -n 80 "${SERVER_LOG}" || true
        exit 1
    fi
    if curl -fsS "http://127.0.0.1:${HTTP_PORT}/healthcheck" >/dev/null 2>&1; then
        echo "Server ready"
        break
    fi
    sleep 1
done

if ! curl -fsS "http://127.0.0.1:${HTTP_PORT}/healthcheck" >/dev/null 2>&1; then
    echo "ERROR: lmcache server did not become healthy within ${HEALTHCHECK_TIMEOUT}s."
    tail -n 80 "${SERVER_LOG}" || true
    exit 1
fi

lmcache bench server \
    --rpc-url "tcp://127.0.0.1:${ZMQ_PORT}" \
    --url "http://127.0.0.1:${HTTP_PORT}" \
    --mode cpu \
    --transfer-mode "${TRANSFER_MODE}" \
    --num-tokens "${BENCH_NUM_TOKENS}" \
    --end "${BENCH_NUM_REQUESTS}"


kill %1


# Server ready
# [2026-07-03 16:58:45,592] LMCache INFO:  torch_dev=StubCPUDevice(device_type=cpu), torch_device_type=cpu (__init__.py:63:lmcache)
# [2026-07-03 16:58:45,677] LMCache INFO: Skipping backend lmcache.v1.platform.musa.ops: predicate returned False (__init__.py:114:lmcache)
# [2026-07-03 16:58:45,677] LMCache INFO: Skipping backend lmcache.xpu_ops: predicate returned False (__init__.py:114:lmcache)
# [2026-07-03 16:58:45,677] LMCache INFO: Skipping backend lmcache.c_ops: predicate returned False (__init__.py:114:lmcache)

#  _     __  __    ____           _          
# | |   |  \/  |  / ___|__ _  ___| |__   ___      LMCache v0.5.1rc3.dev1 (gc9742db4)
# | |   | |\/| | | |   / _` |/ __| '_ \ / _ \     Website:  https://lmcache.ai/
# | |___| |  | | | |__| (_| | (__| | | |  __/     Recipes:  https://docs.lmcache.ai/recipes
# |_____|_|  |_|  \____\__,_|\___|_| |_|\___|     LinkedIn: https://www.linkedin.com/company/lmcache-lab
# Set LMCACHE_DISABLE_BANNER=1 to hide this banner.

# [2026-07-03 16:58:45,963] LMCache INFO: multi_layer_block_kv_transfer mode: tensor (base.py:94:lmcache.v1.multiprocess.transfer_context.base)
#   [info] --transfer-mode=lmcache_driven on cpu mode: using REGISTER_KV_CACHE + STORE/RETRIEVE over POSIX SHM
# Connecting to LMCache MP Server at tcp://127.0.0.1:5555 (mode=cpu) ...
# Server chunk_size = 256
# Resolved KV shape spec: (2,1024,16,8,128):float16:32
# Each request: 513 tokens (2 full chunks)
# KV shape: 32 layers, 8 heads x 128, dtype=float16, blocks=1024x16, kv=2
# Allocated 32 CPU SHM tensors (prefix=/lmcache_kv_88221)
# REGISTER_KV_CACHE: OK

# === Request seq=0 ===
#   [seq 0/cold] LOOKUP: 0/2 chunks hit (0.9 ms)
#   [seq 0/cold] STORE: stored (512 tokens, 22.7 ms)
#   [seq 0/cold] CHECKSUM: 142dbc52e32f9574 (2 chunks)
#   [seq 0/warm] LOOKUP: 2/2 chunks hit (4.0 ms)
#   [seq 0/warm] RETRIEVE: retrieved (512 tokens, 25.9 ms)
#   [seq 0/warm] CHECKSUM: 142dbc52e32f9574 (2 chunks)
#   [seq 0] CHECKSUM MATCH OK

# === Request seq=1 ===
#   [seq 1/cold] LOOKUP: 0/2 chunks hit (3.0 ms)
#   [seq 1/cold] STORE: stored (512 tokens, 31.1 ms)
#   [seq 1/cold] CHECKSUM: 55d5c26724c1f6be (2 chunks)
#   [seq 1/warm] LOOKUP: 2/2 chunks hit (1.9 ms)
#   [seq 1/warm] RETRIEVE: retrieved (512 tokens, 14.4 ms)
#   [seq 1/warm] CHECKSUM: 55d5c26724c1f6be (2 chunks)
#   [seq 1] CHECKSUM MATCH OK

# === Request seq=2 ===
#   [seq 2/cold] LOOKUP: 0/2 chunks hit (3.3 ms)
#   [seq 2/cold] STORE: stored (512 tokens, 31.4 ms)
#   [seq 2/cold] CHECKSUM: 307f6ad70555d9e8 (2 chunks)
#   [seq 2/warm] LOOKUP: 2/2 chunks hit (3.6 ms)
#   [seq 2/warm] RETRIEVE: retrieved (512 tokens, 23.2 ms)
#   [seq 2/warm] CHECKSUM: 307f6ad70555d9e8 (2 chunks)
#   [seq 2] CHECKSUM MATCH OK

# UNREGISTER_KV_CACHE: OK
# ===================== Server Bench Result ======================
# ------------------------ Configuration -------------------------
# RPC URL:                                    tcp://127.0.0.1:5555
# Mode:                                                        cpu
# Transfer mode:                                    lmcache_driven
# Tokens / request:                                            512
# Interval (s):                                               0.50
# --------------------------- Results ----------------------------
# Total requests:                                                3
# Checksum OK:                                                   3
# Checksum FAIL:                                                 0
# Pass rate (%):                                            100.00
# ----------------------- Cold Lookup (ms) -----------------------
# count:                                                         3
# mean:                                                       2.41
# min:                                                        0.94
# max:                                                        3.34
# p50:                                                        2.97
# p99:                                                        3.34
# ----------------------- Cold Store (ms) ------------------------
# count:                                                         3
# mean:                                                      28.40
# min:                                                       22.66
# max:                                                       31.39
# p50:                                                       31.14
# p99:                                                       31.39
# ----------------------- Warm Lookup (ms) -----------------------
# count:                                                         3
# mean:                                                       3.16
# min:                                                        1.89
# max:                                                        4.02
# p50:                                                        3.57
# p99:                                                        4.02
# ---------------------- Warm Retrieve (ms) ----------------------
# count:                                                         3
# mean:                                                      21.14
# min:                                                       14.36
# max:                                                       25.90
# p50:                                                       23.16
# p99:                                                       25.90
# ================================================================
# Done.