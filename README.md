# reproduce_vllm_lmcache

This repo is a small reproduction workspace for using a local CPU build of
vLLM together with a local editable LMCache checkout.

The setup in `pyproject.toml` assumes:

- macOS on Apple Silicon (`darwin` + `arm64`)
- Python `>=3.13`
- `uv` for environment management
- local source checkouts at `./vllm` and `./LMCache`
- CPU-only builds, with LMCache GPU extensions disabled

## Repository Layout

```text
.
├── LMCache/                  # local editable LMCache checkout
├── vllm/                     # local editable vLLM checkout
├── src/reproduce_vllm_lmcache/
├── pyproject.toml
└── uv.lock
```

The root `pyproject.toml` records both local projects as editable sources:

```toml
[tool.uv.sources]
lmcache = { path = "./LMCache", editable = true }
vllm = { path = "./vllm", editable = true }
```

## 1. Install uv

If `uv` is not installed:

```bash
curl -LsSf https://astral.sh/uv/install.sh | sh
```

Check the version:

```bash
uv --version
```

## 2. Clone the Required Source Repositories

If the `vllm/` and `LMCache/` directories are not already present:

```bash
git clone https://github.com/vllm-project/vllm.git vllm
git clone https://github.com/LMCache/LMCache.git LMCache
```

This repo expects those directories to live directly under the project root.

## 3. Create or Sync the uv Environment

From the root of this repo:

```bash
uv sync
```

This installs the root project dependencies listed in `pyproject.toml`.

## 4. Install vLLM CPU Requirements

vLLM CPU on macOS should be installed from source/editable mode, not from the
Linux CPU wheel.

Install the CPU requirements first:

```bash
uv pip install -r vllm/requirements/cpu.txt --index-strategy unsafe-best-match
```

Do not forget the local build helpers. They are required when rebuilding vLLM
from source with `--no-build-isolation`:

```bash
uv pip install setuptools-scm setuptools-rust
```

Then install local vLLM in editable mode:

```bash
uv pip install -e ./vllm --no-build-isolation
```

Verify Python can see the local CPU build:

```bash
python -c "from importlib.metadata import version; print(version('vllm'))"
```

Expected output should look similar to:

```text
0.23.1rc1.dev764+g576bf75d0.cpu
```

The exact commit/version suffix may differ depending on your local `vllm`
checkout.

## 5. Install LMCache Without GPU Extensions

LMCache should be installed with GPU extensions disabled:

```bash
NO_GPU_EXT=1 uv pip install --no-build-isolation -e ./LMCache
```

The root `pyproject.toml` also includes:

```toml
[tool.uv]
no-build-isolation-package = ["lmcache"]
```

The `NO_GPU_EXT=1` environment variable is still important because it tells the
LMCache build to skip GPU extension compilation.

## 6. Verify Imports

Run:

```bash
python -c "import vllm; import lmcache; print('vllm + lmcache imports ok')"
```

Check that the vLLM v1 KV connector API is available:

```bash
python -c \
  'from vllm.distributed.kv_transfer.kv_connector.v1.base \
import KVConnectorBase_V1; print("v1 OK")'
```

Check that the LMCache vLLM multiprocessing connector is available:

```bash
python -c \
  'from lmcache.integration.vllm.lmcache_mp_connector \
   import LMCacheMPConnector; print("connector OK")'
```

You can also run the package entrypoint:

```bash
uv run reproduce-vllm-lmcache
```

## 7. E2E Benchmark

The following numbers were collected with `test_lmcache_e2e.py` using
`facebook/opt-125m`, a 641-token prompt, and `max_tokens=8`.

### float16

```text
round 1 200 1.71s {'prompt_tokens': 641, 'total_tokens': 649, 'completion_tokens': 8, 'prompt_tokens_details': None}
round 2 200 0.42s {'prompt_tokens': 641, 'total_tokens': 649, 'completion_tokens': 8, 'prompt_tokens_details': None}
```

### bfloat16

```text
round 1 200 0.68s {'prompt_tokens': 641, 'total_tokens': 649, 'completion_tokens': 8, 'prompt_tokens_details': None}
round 2 200 0.67s {'prompt_tokens': 641, 'total_tokens': 649, 'completion_tokens': 8, 'prompt_tokens_details': None}
```

Round 1 is the cold request. Round 2 reuses the same prompt and should exercise
the LMCache-backed warm path.

In this run, `bfloat16` is faster than `float16` on the cold request. This is
not a universal rule; it depends on the local CPU kernels, PyTorch build, model,
and whether the vLLM CPU extension can use the most efficient path for that
dtype. On Apple Silicon, BF16-capable CPU paths can avoid some conversion or
emulation overhead that FP16 may hit in parts of the stack. The warm request is
nearly identical for `bfloat16` because most of the prompt KV work is reused
through LMCache, while `float16` shows a larger warm-path speedup in this
particular run.

## Notes

- Do not use the `manylinux` vLLM CPU wheel on macOS. It is for Linux x86_64.
- `uv pip install ...` changes the active environment but does not update
  `pyproject.toml`.
- `uv add --editable ./vllm` or `uv add --editable ./LMCache` records editable
  local dependencies in `pyproject.toml`.
- If `uv sync` re-resolves local source metadata in a way that conflicts with
  CPU package pins, use the explicit `uv pip install ...` commands above for
  vLLM and LMCache after syncing the root project.
