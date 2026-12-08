#!/bin/sh
# Starts the VLM behind vLLM on 127.0.0.1:8118, waits for it, then starts PaddleX serving on HOST:PORT.
# Note: PaddleX HTTP serving has no authentication. Publish only on 127.0.0.1 or behind an SSH tunnel or
# authenticated reverse proxy.
# If either process dies, both are stopped and the container exits non-zero (PaddleX keeps answering
# /docs with its VLM dead, so this is what lets a health check notice).
set -eu

PIPELINE="${PIPELINE_CONFIG:-/opt/paddleocr-vl.yaml}"
if [ ! -f "$PIPELINE" ] && [ -f /root/paddleocr-vl.yaml ]; then
    PIPELINE=/root/paddleocr-vl.yaml
fi
VLM_LOG="${VLM_LOG:-/tmp/vlm.log}"
HOST="${HOST:-0.0.0.0}"
PORT="${PORT:-8080}"

VLM_PID=""
SERVE_PID=""

cleanup() {
    [ -n "$SERVE_PID" ] && kill "$SERVE_PID" 2>/dev/null || true
    [ -n "$VLM_PID" ] && kill "$VLM_PID" 2>/dev/null || true
}

trap 'cleanup; exit 0' TERM INT

/opt/genai/bin/python /usr/local/bin/paddlex_genai_server --model_name PaddleOCR-VL-1.8-0.9B \
    --host 127.0.0.1 --port 8118 --backend vllm > "$VLM_LOG" 2>&1 &
VLM_PID=$!

until curl -sf -o /dev/null http://127.0.0.1:8118/v1/models; do
    if ! kill -0 "$VLM_PID" 2>/dev/null; then
        echo "vlm exited:" >&2
        tail -n 20 "$VLM_LOG" >&2 || true
        exit 1
    fi
    sleep 2
done

paddlex --serve --pipeline "$PIPELINE" --host "$HOST" --port "$PORT" &
SERVE_PID=$!

while kill -0 "$VLM_PID" 2>/dev/null && kill -0 "$SERVE_PID" 2>/dev/null; do
    sleep 2
done

cleanup
exit 1
