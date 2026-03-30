# Benchmark: Qwen2.5-72B-Instruct-Q4_K_M (44.2 GB)

Date: 2026-03-28

## Hardware
- **Machine A:** Apple M2 Ultra, 128 GB unified memory, Metal backend
- **Machine B:** NVIDIA GB10 Blackwell, 120 GB unified memory, CUDA 13
- **Network:** 10 Gbps direct-attach Ethernet (measured 9.41 Gbps, RTT 0.17ms)

## Parameters
- Context: 4096 tokens
- GPU layers: 99 (all offloaded)

## Results

| Mode | Prefill (tok/s) | Generation (tok/s) | Model Split |
|---|---|---|---|
| Local Metal only | 28.2 | **11.1** | 44.2 GB on Metal |
| RPC Metal + CUDA | **29.5** | 5.9 | 30.7 GB Metal + 13.8 GB CUDA |

## Analysis

- **Prefill speedup: 1.05x** — minimal improvement; at 72B scale, memory bandwidth (not compute) is the bottleneck, so Blackwell tensor cores help less
- **Generation slowdown: 0.53x** — network overhead is proportionally larger because each token already takes ~90ms locally; adding ~0.17ms RTT per layer crossing adds up across many layers
- Model auto-split: llama.cpp placed ~70% of layers on Metal (more memory available) and ~30% on CUDA

## Key Insight

At 72B Q4_K_M (44.2 GB), the model fits entirely on the M2 Ultra's 128 GB. **Splitting across two machines is strictly worse** for this model — both prefill and decode are slower or negligibly faster.

The value proposition of RPC becomes clear only when the model **doesn't fit** on a single machine. At 100GB+, RPC is not competing with "local" — it's competing with "can't run at all."

## Projected: Models That Actually Need RPC

| Model | Q4_K_M Size | Fits 128 GB? | Fits 248 GB combined? |
|---|---|---|---|
| Qwen2.5-72B | 44.2 GB | Yes | N/A — use local |
| Qwen3-235B-A22B | ~132 GB | No | Yes (82 + 50 split) |
| MiniMax M2.5 (230B) | ~138 GB | No | Yes (82 + 56 split) |
| DeepSeek-R1 (671B) | ~404 GB | No | No — needs more machines |
