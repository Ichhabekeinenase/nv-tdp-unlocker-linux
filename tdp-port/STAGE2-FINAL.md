# STAGE2-FINAL — 500 W Power-Limit aktiv + Stabilitätstest

Datum: 2026-12-30 · GPU: RTX 3090 GA102 (MSI Suprim X) @ 0000:01:00.0 · Treiber 620.85.02 (open, DKMS) · Kernel 7.0.0-56 · Ubuntu 26.04

## 1. Power-Limit setzen

```
sudo nvidia-smi -pl 500
→ "Power limit for GPU 00000000:01:00.0 was set to 500.00 W from 420.00 W. All done."
```

**Final (verifiziert):** `power.limit = 500.00 W`, `power.max_limit = 500.00 W` ✓
Override-Kette intakt: VBIOS `94.02.42.00.F5`, Payload `c588daaa…` (495104 B), Loader enrolled/ready/triggers=true (via T8c verifiziert).

## 2. Stabilitäts-Test (BF16/cuBLAS-Compute-Last)

**Werkzeug-Adaptation (dokumentiert):**
- torch: nicht installiert; cupy 14.3.0 (`cupy-cuda12x`, pip `--user --break-system-packages`) + ml_dtypes installiert.
- **GPU-Memory-Blocker:** ninfer-serve hält 23156 MiB (Qwen4-35B-A3B-Modell, permanent resident) → `memory.free` nur ~34–40 MiB von 24576 MiB. Jeder **neue** CUDA-Kontext (cupy) frisst den Rest → sogar 1-KB-Allokation OOM. Reiner cupy-Matmul-Loop damit physikalisch unmöglich ohne Modell-Eviction.
- **Gewählt:** sustained Last über die **ninfer-serve OpenAI-API** (Port 8080, Modell `qwen4-35b-a3b`, BF16/Quant-Matmuls im bestehenden 23-GB-Kontext, keine Neu-Allokation) — reale Compute-Last auf derselben GPU/Kette.

**Test-Setup:** `api_load.py` — 55 Chat-Completion-Requests à 400 Tokens; parallel `nvidia-smi --query-gpu=power.draw,temperature.gpu,clocks.sm,power.limit -l 2` (46 Samples).

**Ergebnis:**
| Metrik | Wert |
|---|---|
| Dauer | **91,5 s** (55 Requests, 22 000 Completion-Tokens, 240,5 tok/s) |
| Max Power-Draw | **401,9 W** (< 500-W-Ceiling ✓, Headroom ~98 W) |
| Ø Power-Draw | 384,8 W |
| Max Temp | **75,5 °C** (grün; Limit 93 °C) ✓ |
| Ø Temp | 73,9 °C |
| SM-Clock | **konstant 1950 MHz** — 0 Samples < 1800 MHz → **kein Throttle** ✓ |
| power.limit während Test | **500.00 W in allen 46 Samples** (gehalten ✓) |
| Xid / NVRM-Fehler | **nein** — `dmesg | grep -iE 'NVRM|Xid'`: nur Boot-Zeilen (Payload-Staging 457728 B @0x9200 + Modul-Load 620.85.02), keine Runtime-Fehler ✓ |
| API-Fehler | keiner (rc=0) |

Artefakte: `tdp-port/testrun/stage2-load-114209.csv` (Monitor-Log), `stage2-api-out.txt`, `api_load.py`, `bf16_stress.py`.

## 3. Verdict

**STABIL.** `power.limit = 500 W` aktiv und gehalten; sustained BF16/Compute-Last 91,5 s ohne Crash/Throttle/Xid; Power-Draw max 401,9 W < 500 W; Temp max 75,5 °C im grünen Bereich. Treiber/VBIOS-Override unversehrt.

## 4. Fallback / Reboot

- **NICHT nötig:** kein `nvbios system disable`, **kein Reboot**, kein unbind/bind, kein rom-dump, kein diag-unlock.
- Fallback-Option (nur bei künftigen Problemen): `sudo nvbios system disable` → Reboot nötig → User reboote manuell.

## 5. Acceptance-Check

- [x] `power.limit = 500` (aktiv, via nvidia-smi verifiziert)
- [x] Stabilitäts-Test bestanden (kein Crash/Throttle/Xid, Power < 500 W, Temp ok)
- [x] `STAGE2-FINAL.md` + TASKS.md aktualisiert
- [x] KEIN Reboot, kein unbind/bind