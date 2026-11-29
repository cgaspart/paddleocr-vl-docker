#!/bin/sh
# Starts the VLM behind vLLM on 127.0.0.1:8118, waits for it, then PaddleX serving on 0.0.0.0:8080.
# If either process dies, both are stopped and the container exits non-zero (PaddleX keeps answering
# /docs with its VLM dead, so this is what lets a health check notice).
/opt/genai/bin/python /usr/local/bin/paddlex_genai_server --model_name PaddleOCR-VL-1.8-0.9B \
    --host 127.0.0.1 --port 8118 --backend vllm > /root/vlm.log 2>&1 &
VLM_PID=$!

until curl -sf -o /dev/null http://127.0.0.1:8118/v1/models; do
    kill -0 "$VLM_PID" 2>/dev/null || { echo "vlm exited:" >&2; tail -n 20 /root/vlm.log >&2; exit 1; }
    sleep 2
done

paddlex --serve --pipeline /root/paddleocr-vl.yaml --host 0.0.0.0 --port "${PORT:-8080}" &
SERVE_PID=$!

while kill -0 "$VLM_PID" 2>/dev/null && kill -0 "$SERVE_PID" 2>/dev/null; do sleep 2; done
kill "$VLM_PID" "$SERVE_PID" 2>/dev/null
exit 1
