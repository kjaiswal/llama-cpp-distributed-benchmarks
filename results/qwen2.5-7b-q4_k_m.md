# Benchmark: Qwen2.5-7B-Instruct-Q4_K_M (4.4 GB)

Date: 2026-03-28

## Hardware
- **Machine A:** Apple M2 Ultra, 128 GB unified memory, Metal backend
- **Machine B:** NVIDIA GB10 Blackwell, 120 GB unified memory, CUDA 13
- **Network:** 10 Gbps direct-attach Ethernet (measured 9.41 Gbps, RTT 0.17ms)

## Parameters
- Context: 4096 tokens
- GPU layers: 99 (all offloaded)

## Results

| Mode | Prefill (tok/s) | Generation (tok/s) |
|---|---|---|
| Local Metal only | 76.1 | **91.8** |
| RPC Metal + CUDA | **317.7** | 52.7 |

## Analysis

- **Prefill speedup: 4.17x** — Blackwell tensor cores significantly accelerate prompt processing
- **Generation slowdown: 0.57x** — each token requires a network round-trip; decode is latency-bound
- At this model size (4.4 GB), the model fits entirely on either machine. RPC is not necessary but demonstrates the prefill advantage clearly.

## Takeaway

For small models that fit on one machine: **keep it local**. The 91.8 tok/s local decode vs. 52.7 tok/s RPC decode is a clear win for local. However, if your workload is prefill-heavy (long prompts, RAG, document ingestion), RPC to a tensor-core GPU can dramatically improve time-to-first-token.
