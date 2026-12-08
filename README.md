# paddleocr-vl-docker

A ready-to-run Docker image for [PaddleOCR-VL 1.8](https://github.com/PaddlePaddle/PaddleOCR): the 0.9B
vision-language model behind vLLM, PaddleX's HTTP serving, and every model the pipeline needs, all baked in.
It downloads nothing at start, so it boots fast on rented GPUs and runs fully offline.

```
ghcr.io/cgaspart/paddleocr-vl
```

Built and used in production by [papertight](https://papertight.app) to read scanned documents.

## Run it

Needs an NVIDIA GPU with about 10 GB of free VRAM (tested on RTX 3090, RTX 4090 and L4) and a host driver
that supports CUDA 13. The image is an 11.7 GB download.

> **Security note:** PaddleX HTTP serving has **no built-in authentication** and should never be published directly on a public interface. Always bind to loopback (`-p 127.0.0.1:8080:8080`) and reach it through an SSH tunnel or an authenticated reverse proxy. Using `-p 8080:8080` binds `0.0.0.0` and bypasses Linux host firewalls such as UFW and firewalld.

Build from this repository (recommended) and run with loopback-only port binding:

```sh
docker build -t paddleocr-vl .
docker run --gpus all -p 127.0.0.1:8080:8080 paddleocr-vl
```

If you run a prebuilt GHCR image, pin it by immutable `@sha256:` digest rather than `:latest`, and avoid executing unpinned scripts directly from `main`. If mounting `start.sh` into the legacy `paddleocr3.8-nvidia-gpu-v1` image, verify your local copy of `start.sh` from a pinned commit before mounting it read-only:

```sh
docker run --gpus all -p 127.0.0.1:8080:8080 -v "$PWD/start.sh:/start.sh:ro" \
  ghcr.io/cgaspart/paddleocr-vl@sha256:3750b1abf4acc6baae319b86691b0c495121306a8a411b86299d394deac93388 \
  sh /start.sh
```

It is ready once `curl -sf http://127.0.0.1:8080/docs` answers (about 2 minutes on a 3090 while the models load onto the GPU).

## Read a page

```sh
python3 - <<'EOF'
import base64, json, urllib.request
body = {"file": base64.b64encode(open("page.png", "rb").read()).decode(),
        "fileType": 1,        # 1 = image, 0 = PDF
        "visualize": False}   # otherwise each reply carries base64 preview images
req = urllib.request.Request("http://localhost:8080/layout-parsing", json.dumps(body).encode(),
                             {"Content-Type": "application/json"})
result = json.load(urllib.request.urlopen(req, timeout=300))["result"]
for block in result["layoutParsingResults"][0]["prunedResult"]["parsing_res_list"]:
    print(block["block_label"], block["block_bbox"], block["block_content"][:80])
EOF
```

Blocks come back in reading order, each with a label (text, table, title, ...), a bounding box and its content
(tables as HTML, formulas as LaTeX). Pages around 2000 px on the longest side work well.

## Build it yourself

```sh
docker build -t paddleocr-vl .
```

The build downloads the models listed in the pipeline config and fails if any is missing on disk.

## What's inside

- Base: Baidu's official `paddleocr-vl:paddleocr3.8-nvidia-gpu` image, pinned by digest
- Non-root runtime user (`paddleocr`)
- vLLM in its own venv (`/opt/genai`), so its torch never clashes with Paddle's
- PaddleX serving, with the pipeline config pointed at the local vLLM (`/opt/paddleocr-vl.yaml`)
- All weights under `/opt/paddle-cache`, with Hugging Face and PaddleX set to offline and SHA-256 digests logged at build time

## Licence

Apache 2.0, the same as PaddleOCR and the PaddleOCR-VL weights.
