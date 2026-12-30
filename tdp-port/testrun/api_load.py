#!/usr/bin/env python3
"""Sustained GPU load via ninfer-serve OpenAI API (existing context, no new allocs)."""
import json, time, urllib.request

URL = "http://127.0.0.1:8080/v1/chat/completions"
MODEL = "qwen4-35b-a3b"
DURATION_S = 90
PROMPTS = [
    "Write a very detailed 400-word essay about the history of graphics card power limits and TDP unlocking.",
    "Explain in detail how cuBLAS and BF16 tensor cores work on Ampere GPUs, 400 words.",
    "Describe the thermal and power behavior of the RTX 3090 under sustained compute load, 400 words.",
]

def chat(prompt, max_tokens=400):
    body = json.dumps({
        "model": MODEL,
        "messages": [{"role": "user", "content": prompt}],
        "max_tokens": max_tokens,
        "stream": False,
    }).encode()
    req = urllib.request.Request(URL, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=300) as r:
        return json.loads(r.read())

def main():
    t0 = time.monotonic()
    n = 0
    tokens = 0
    i = 0
    while time.monotonic() - t0 < DURATION_S:
        resp = chat(PROMPTS[i % len(PROMPTS)])
        n += 1
        u = resp.get("usage", {})
        tokens += u.get("completion_tokens", 0)
        i += 1
        print(f"req {n}: completion_tokens={u.get('completion_tokens')}", flush=True)
    dt = time.monotonic() - t0
    print(f"RESULT: OK {n} requests, {tokens} completion tokens in {dt:.1f}s "
          f"({tokens/dt:.1f} tok/s) — no API error")

if __name__ == "__main__":
    main()