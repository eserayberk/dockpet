#!/usr/bin/env python3
"""Ask a local LLM behind an OpenAI-compatible server (Ollama, LM Studio, llama.cpp, vLLM) to draw from the brief.

  DOCKPET_LLM_URL=http://127.0.0.1:11434/v1 DOCKPET_LLM_MODEL=qwen2.5-coder:32b \\
      ask_llm.py --brief brief.md --out reply-1.md [--feedback feedback-1.md]

The brief is the system message. The user message asks for the drawing, or is the feedback file's text.
Each call is stateless, so a feedback file must carry the artist's previous blocks along with the corrections.
Settings: DOCKPET_LLM_URL (base URL ending in /v1, or the full .../chat/completions URL), DOCKPET_LLM_MODEL,
optional DOCKPET_LLM_KEY (sent as a Bearer token) and DOCKPET_LLM_TEMPERATURE (default 0.2).
"""
import argparse
import json
import os
import pathlib
import sys
import time
import urllib.error
import urllib.request

DRAW = "Draw the character described at the end of the brief. Answer only in the output contract (Part F)."


def fail(msg):
    sys.exit(f"ask_llm: {msg}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--brief", required=True, help="brief from build_brief.py (sent as the system message)")
    ap.add_argument("--out", required=True, help="where to write the model's reply")
    ap.add_argument("--feedback", help="file sent as the user message instead of the first drawing request")
    ap.add_argument("--timeout", type=float, default=1800, help="seconds to wait for the whole answer (default 1800)")
    a = ap.parse_args()

    url, model = os.environ.get("DOCKPET_LLM_URL", "").strip(), os.environ.get("DOCKPET_LLM_MODEL", "").strip()
    missing = [n for n, v in (("DOCKPET_LLM_URL", url), ("DOCKPET_LLM_MODEL", model)) if not v]
    if missing:
        fail(f"set {' and '.join(missing)}, e.g. DOCKPET_LLM_URL=http://127.0.0.1:11434/v1 DOCKPET_LLM_MODEL=qwen2.5-coder:32b")
    try:
        temperature = float(os.environ.get("DOCKPET_LLM_TEMPERATURE", "0.2"))
    except ValueError:
        fail("DOCKPET_LLM_TEMPERATURE must be a number")
    try:
        brief = pathlib.Path(a.brief).read_text(encoding="utf-8")
        user = pathlib.Path(a.feedback).read_text(encoding="utf-8") if a.feedback else DRAW
    except OSError as e:
        fail(f"can't read {e.filename}: {e.strerror}")

    base = url.rstrip("/")
    endpoint = base if base.endswith("/chat/completions") else base + "/chat/completions"
    body = {"model": model, "temperature": temperature, "stream": False,
            "messages": [{"role": "system", "content": brief}, {"role": "user", "content": user}]}
    headers = {"Content-Type": "application/json"}
    if os.environ.get("DOCKPET_LLM_KEY"):
        headers["Authorization"] = "Bearer " + os.environ["DOCKPET_LLM_KEY"]
    req = urllib.request.Request(endpoint, data=json.dumps(body).encode("utf-8"), headers=headers, method="POST")

    print(f"ask_llm: {model} at {endpoint}, brief ~{len(brief) // 4} tokens, waiting up to {a.timeout:.0f} s …", file=sys.stderr)
    t0 = time.time()
    try:
        with urllib.request.urlopen(req, timeout=a.timeout) as r:
            raw = r.read()
    except urllib.error.HTTPError as e:
        fail(f"server answered HTTP {e.code} at {endpoint}: {e.read()[:600].decode('utf-8', 'replace')}")
    except urllib.error.URLError as e:
        fail(f"can't reach {endpoint}: {e.reason}. Is the server running, and is DOCKPET_LLM_URL right?")
    except TimeoutError:
        fail(f"no complete answer within {a.timeout:.0f} s; raise --timeout or use a smaller model")
    try:
        data = json.loads(raw)
        choice = data["choices"][0]
        reply = choice["message"]["content"] or ""
    except (ValueError, KeyError, IndexError, TypeError):
        fail(f"unexpected answer from {endpoint}: {raw[:600].decode('utf-8', 'replace')}")
    if not reply.strip():
        fail("the model answered with an empty message")

    pathlib.Path(a.out).write_text(reply, encoding="utf-8")
    usage = data.get("usage") or {}
    print(f"ask_llm: wrote {a.out} ({len(reply)} chars) in {time.time() - t0:.0f} s; usage {usage or 'not reported'}", file=sys.stderr)
    if choice.get("finish_reason") == "length":
        print("ask_llm: WARNING the reply was cut off (finish_reason=length): raise the server's context/max tokens", file=sys.stderr)
    prompt_tokens = usage.get("prompt_tokens") or 0
    if prompt_tokens and prompt_tokens < 0.6 * (len(brief) + len(user)) / 4:
        print(f"ask_llm: WARNING the server read only {prompt_tokens} prompt tokens; it probably cut the brief to fit its context. "
              "Load the model with a bigger context (Ollama: OLLAMA_CONTEXT_LENGTH or num_ctx; LM Studio: context length) "
              "or build the brief with --compact.", file=sys.stderr)


if __name__ == "__main__":
    main()
