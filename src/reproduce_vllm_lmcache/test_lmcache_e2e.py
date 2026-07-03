import os
import sys
import time

import requests

VLLM_HOST = os.environ.get("VLLM_HOST", "127.0.0.1")
VLLM_PORT = os.environ.get("VLLM_PORT", "18000")
VLLM_BASE_URL = f"http://{VLLM_HOST}:{VLLM_PORT}"
COMPLETIONS_URL = f"{VLLM_BASE_URL}/v1/completions"
HEALTH_URL = f"{VLLM_BASE_URL}/health"
STARTUP_TIMEOUT_S = int(os.environ.get("VLLM_STARTUP_TIMEOUT_S", "120"))

words = ["the", "quick", "brown", "fox", "jumps", "over", "lazy", "dog"] * 80

prompt = " ".join(words)

payload = {
    "model": "facebook/opt-125m",
    "prompt": prompt,
    "max_tokens": 8,
    "temperature": 0.0,
}


def wait_for_vllm() -> None:
    deadline = time.time() + STARTUP_TIMEOUT_S
    while time.time() < deadline:
        try:
            response = requests.get(HEALTH_URL, timeout=2)
            if response.status_code == 200:
                return
        except requests.RequestException:
            pass
        time.sleep(1)

    print(
        f"ERROR: vLLM is not reachable at {HEALTH_URL} after "
        f"{STARTUP_TIMEOUT_S}s. Start it first with "
        "src/reproduce_vllm_lmcache/scripts/start_vllm_sh.",
        file=sys.stderr,
    )
    sys.exit(1)


wait_for_vllm()

for i in (1, 2):
    t0 = time.time()
    r = requests.post(COMPLETIONS_URL, json=payload, timeout=600)
    elapsed = time.time() - t0
    if not r.ok:
        print(
            f"round {i} failed {r.status_code} after {elapsed:.2f}s",
            file=sys.stderr,
        )
        print(r.text, file=sys.stderr)
        r.raise_for_status()
    body = r.json()
    print(f"round {i} {r.status_code} {elapsed:.2f}s {body.get('usage')}")
