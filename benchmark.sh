#!/usr/bin/env bash
#
# benchmark.sh — Compare local vs. RPC inference with llama-bench
#
# Usage:
#   ./benchmark.sh <model_path> [rpc_host:port]
#
# Examples:
#   ./benchmark.sh models/Qwen2.5-7B-Instruct-Q4_K_M.gguf
#   ./benchmark.sh models/Qwen2.5-7B-Instruct-Q4_K_M.gguf 192.168.100.2:50052
#   ./benchmark.sh models/Qwen2.5-72B-Instruct-Q4_K_M.gguf 192.168.100.2:50052
#
# Prerequisites:
#   - llama.cpp built with RPC support (see README.md)
#   - rpc-server running on remote machine (if testing RPC)
#   - Model file downloaded locally

set -euo pipefail

MODEL="${1:?Usage: $0 <model_path> [rpc_host:port]}"
RPC_HOST="${2:-}"

# Detect llama-bench location
BENCH=""
for candidate in \
    "./build/bin/llama-bench" \
    "../llama.cpp/build/bin/llama-bench" \
    "$(which llama-bench 2>/dev/null)"; do
    if [[ -x "$candidate" ]]; then
        BENCH="$candidate"
        break
    fi
done

if [[ -z "$BENCH" ]]; then
    echo "Error: llama-bench not found. Build llama.cpp first (see README.md)."
    exit 1
fi

if [[ ! -f "$MODEL" ]]; then
    echo "Error: Model file not found: $MODEL"
    exit 1
fi

# Benchmark parameters
PROMPT_TOKENS=512     # tokens for prefill benchmark
GEN_TOKENS=128        # tokens for decode benchmark
REPETITIONS=3         # runs per test for averaging
GPU_LAYERS=99         # offload all layers

MODEL_NAME=$(basename "$MODEL" .gguf)
RESULTS_DIR="results"
mkdir -p "$RESULTS_DIR"
TIMESTAMP=$(date +%Y%m%d_%H%M%S)
OUTFILE="$RESULTS_DIR/${MODEL_NAME}_${TIMESTAMP}.md"

echo "============================================"
echo "  llama.cpp Distributed Inference Benchmark"
echo "============================================"
echo ""
echo "Model:       $MODEL_NAME"
echo "Bench:       $BENCH"
echo "Prompt:      $PROMPT_TOKENS tokens"
echo "Generation:  $GEN_TOKENS tokens"
echo "Repetitions: $REPETITIONS"
echo "RPC:         ${RPC_HOST:-none (local only)}"
echo ""

# --- Local benchmark ---
echo ">>> Running LOCAL benchmark (Metal/CUDA only)..."
echo ""

LOCAL_OUTPUT=$("$BENCH" \
    -m "$MODEL" \
    -ngl "$GPU_LAYERS" \
    -p "$PROMPT_TOKENS" \
    -n "$GEN_TOKENS" \
    -r "$REPETITIONS" \
    2>&1) || true

echo "$LOCAL_OUTPUT"
echo ""

# Extract tok/s from llama-bench output (last two numeric columns)
LOCAL_PP=$(echo "$LOCAL_OUTPUT" | grep -E "pp\s+$PROMPT_TOKENS" | awk '{print $(NF-1)}' | tail -1)
LOCAL_TG=$(echo "$LOCAL_OUTPUT" | grep -E "tg\s+$GEN_TOKENS" | awk '{print $(NF-1)}' | tail -1)

echo "Local prefill:    ${LOCAL_PP:-N/A} tok/s"
echo "Local generation: ${LOCAL_TG:-N/A} tok/s"
echo ""

# --- RPC benchmark ---
if [[ -n "$RPC_HOST" ]]; then
    echo ">>> Running RPC benchmark (local + $RPC_HOST)..."
    echo ""

    RPC_OUTPUT=$("$BENCH" \
        -m "$MODEL" \
        --rpc "$RPC_HOST" \
        -ngl "$GPU_LAYERS" \
        -p "$PROMPT_TOKENS" \
        -n "$GEN_TOKENS" \
        -r "$REPETITIONS" \
        2>&1) || true

    echo "$RPC_OUTPUT"
    echo ""

    RPC_PP=$(echo "$RPC_OUTPUT" | grep -E "pp\s+$PROMPT_TOKENS" | awk '{print $(NF-1)}' | tail -1)
    RPC_TG=$(echo "$RPC_OUTPUT" | grep -E "tg\s+$GEN_TOKENS" | awk '{print $(NF-1)}' | tail -1)

    echo "RPC prefill:    ${RPC_PP:-N/A} tok/s"
    echo "RPC generation: ${RPC_TG:-N/A} tok/s"
    echo ""
fi

# --- Generate results table ---
{
    echo "# Benchmark: $MODEL_NAME"
    echo ""
    echo "Date: $(date '+%Y-%m-%d %H:%M:%S')"
    echo ""
    echo "## Parameters"
    echo "- Prompt tokens: $PROMPT_TOKENS"
    echo "- Generation tokens: $GEN_TOKENS"
    echo "- Repetitions: $REPETITIONS"
    echo "- GPU layers: $GPU_LAYERS"
    if [[ -n "$RPC_HOST" ]]; then
        echo "- RPC endpoint: $RPC_HOST"
    fi
    echo ""
    echo "## Results"
    echo ""
    echo "| Mode | Prefill (tok/s) | Generation (tok/s) |"
    echo "|---|---|---|"
    echo "| Local only | ${LOCAL_PP:-N/A} | ${LOCAL_TG:-N/A} |"
    if [[ -n "$RPC_HOST" ]]; then
        echo "| RPC (local + remote) | ${RPC_PP:-N/A} | ${RPC_TG:-N/A} |"

        # Calculate speedup/slowdown
        if [[ -n "$LOCAL_PP" && -n "$RPC_PP" ]]; then
            PP_RATIO=$(python3 -c "print(f'{float('$RPC_PP')/float('$LOCAL_PP'):.2f}')" 2>/dev/null || echo "N/A")
            echo ""
            echo "## Analysis"
            echo "- Prefill speedup: ${PP_RATIO}x"
        fi
        if [[ -n "$LOCAL_TG" && -n "$RPC_TG" ]]; then
            TG_RATIO=$(python3 -c "print(f'{float('$RPC_TG')/float('$LOCAL_TG'):.2f}')" 2>/dev/null || echo "N/A")
            echo "- Generation ratio: ${TG_RATIO}x (< 1.0 = slower with RPC)"
        fi
    fi
    echo ""
    echo "## Raw Output"
    echo ""
    echo "### Local"
    echo '```'
    echo "$LOCAL_OUTPUT"
    echo '```'
    if [[ -n "$RPC_HOST" ]]; then
        echo ""
        echo "### RPC"
        echo '```'
        echo "$RPC_OUTPUT"
        echo '```'
    fi
} > "$OUTFILE"

echo "============================================"
echo "  Results saved to: $OUTFILE"
echo "============================================"
