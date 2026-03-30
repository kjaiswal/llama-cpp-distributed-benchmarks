# Ollama KV Cache Leak: How Default Context Size Can Eat 70GB of VRAM

If you're running Ollama for automated workloads (APIs, bots, monitoring pipelines), you might be losing most of your VRAM to an invisible KV cache allocation. Here's what happened and how to fix it.

## The Problem

After running `qwen2.5vl:7b` on an NVIDIA DGX Spark (120 GB unified memory) for automated camera analysis (~3 requests per 5 seconds, 24/7), VRAM usage climbed to **70.8 GB**:

- Model weights: ~6 GB
- KV cache: **~65 GB**
- Actual context needed per request: ~1,000 tokens

The model's GGUF metadata specifies `context_length: 131072` (128K). Ollama pre-allocates the **full KV cache** for this context length on first load — regardless of actual request size.

## Why It Happens

Ollama allocates KV cache based on the model's declared `context_length`, not on the actual tokens used per request. Once the model is loaded, the allocation is fixed.

**Things that DON'T work:**

| Approach | Why it fails |
|---|---|
| `OLLAMA_NUM_CTX=4096` env var | Doesn't override per-model defaults once model is loaded |
| `num_ctx` in `/api/chat` options | Doesn't shrink an already-loaded model's allocation |
| `/v1/chat/completions` (OpenAI API) | Has no way to pass `num_ctx` at all |

## The Fix

Create a **derived model** with an explicit `num_ctx` parameter baked in:

```dockerfile
# Modelfile.vision
FROM qwen2.5vl:7b
PARAMETER num_ctx 4096
```

```bash
ollama create qwen2.5vl:7b-4k -f Modelfile.vision
```

Then use `qwen2.5vl:7b-4k` instead of `qwen2.5vl:7b` in your API calls.

### Belt-and-suspenders: global default

Set a global default in Ollama's systemd service to catch any model without an explicit setting:

```bash
# /etc/systemd/system/ollama.service (Environment section)
Environment="OLLAMA_NUM_CTX=4096"
```

```bash
sudo systemctl daemon-reload
sudo systemctl restart ollama
```

## Results

| | Before | After |
|---|---|---|
| Model VRAM | 70.8 GB | 14.5 GB |
| Context length | 128,000 | 4,096 |
| Total RAM used | 72 GB | 19 GB |
| Free RAM | 37 GB | 85 GB |
| **VRAM saved** | | **56 GB** |

Inference speed and quality were unchanged — our requests never used more than ~1K tokens anyway.

## When Does This Matter?

This primarily affects **automated/API workloads** where:

1. The model stays loaded continuously (high-frequency requests keep it hot)
2. Actual context per request is much smaller than the model's declared maximum
3. You're running multiple models or other GPU workloads alongside Ollama

Interactive chat sessions are less affected because Ollama unloads models after idle timeout.

## Rule of Thumb

> For any Ollama model used in automated pipelines, **always** create a derived Modelfile with an explicit `num_ctx` matching your actual needs:
>
> - Camera/vision analysis: 2K–4K tokens
> - Chatbot/agent: 4K–8K tokens
> - Document analysis: 8K–16K tokens
> - RAG with large context: 16K–32K tokens
>
> Never leave a model at its default 128K context unless you actually need 128K.

## Models Known to Have Large Default Context

| Model | Default context | KV cache at default (approx) |
|---|---|---|
| qwen2.5vl:7b | 128K | ~65 GB |
| qwen2.5:32b | 128K | ~130 GB |
| llama3.1:70b | 128K | ~130 GB |
| mistral-large | 128K | ~130 GB |
| qwen3:30b | 128K | ~65 GB |

Check your model's context with:
```bash
ollama show <model> --modelfile | grep -i ctx
# or
curl -s http://localhost:11434/api/show -d '{"name":"<model>"}' | python3 -m json.tool | grep context
```
