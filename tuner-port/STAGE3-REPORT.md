# STAGE3-REPORT — Silicon-Tuner bounded Apply + Verify + Stabilität

Datum: 2026-12-30 · GPU: RTX 3090 GA102 (MSI Suprim X) @ 0000:01:00.0 · Treiber 620.85.02 (open, DKMS) · Kernel 7.0.0-56 · Ubuntu 26.04 · Stage-2 500-W-Payload aktiv (`power.limit=500 W`)

## 1. Constraints → Tuner-Flag-Mapping (Interpretation)

| User-Constraint | Mapping | Begründung |
|---|---|---|
| **Core NICHT anpassen** | GPC/Core-Clock + NVVDD **unjected** (stock); XBAR_ratio stock 0.95 | Tuner hat **KEIN** core-clock-Knob. GPC-VF-Kurve bleibt verbatim (bei MCLK-Write nur VF-Punkte 130/131, GPC-Deltas unverändert → `GPC_VF_mono=True` verifiziert). NVVDD=1081.25 mV stock (kein Voltage-OC). XBAR_ratio 0.95 = stock (0x0000F330; GPC→XBAR-Prop unjected). |
| **Max 50 MHz OC** | `--xbar 50` (XBARCLK-Offset ≤ 50 MHz) | XBAR = Fabric/L2-Clock-Domain (nicht Core). daily-Default 210 MHz → auf Cap **50 MHz** begrenzt. |
| **mem max 1000** → User-Clarification: **"mem clock max 10000, mehr geht nicht"** | `--mclk 500` (MCLK-Offset +500 MHz → mem clock ~10001 MHz ≈ 10000-Cap) | User-Cap: mem clock ≤ 10000 MHz. Stock mem clock 9501 MHz → Max-Offset ≈ 500 MHz. Der vorexistierende +500-Offset (clocks.mem ~10001 MHz) ist **exakt am Cap**. User verwaltet mem-OC via slimit-gui (+500). Tuner `--mclk 500` = konsistent (kein Clobber). **NICHT +1000** (→10501 MHz, über Cap; slimitd clobert). |

**Konservative Wahl:** mem-OC beim User-Cap (+500) belassen (nicht +1000); XBAR beim 50-MHz-Cap; Core/NVVDD/Ratio stock. Ambiguität "mem max 1000" (Offset?) vs "mem clock max 10000" (Clock) → User-Clarification supremacy: Clock-Cap 10000 MHz → Offset ~500.

## 2. Apply (bounded, root via pkexec)

**Elevation:** Tuner-Setter brauchen root (non-root → **rc=-137**, verifiziert: alle `*SetControl`-Calls failen non-root). `sudo` braucht Passwort (kein NOPASSWD-Cache, `sudo -n` → "interactive authentication required"); **pkexec** = GUI-Polkit-Prompt (User am Desktop) → funktioniert (uid=0, rc=0). **Absolute Script-Pfade** nötig (pkexec setzt cwd=/root; relativer Pfad → "can't open file '/root/…'").

**Command:**
```
pkexec python3 <repo>/tuner-port/ga102_tuner_linux.py \
  --profile daily --xbar 50 --mclk 500 --no-watchdog
```
→ **rc=0**, "Applied (--no-watchdog). Run `--reset` to restore stock."

**Knobs applied (verifiziert via `--status` read-only):**
- XBAR offset = **+50 MHz** (clkdom XBAR; ratio stock 0.9499x/0x0000F330)
- MCLK offset = **+500 MHz** (VF pt[130..131]; P0=10251 MHz; DRAM prog=10002 MHz)
- thermPol[2] = **90.0 °C** (acoustic target; daily-Default)
- NVVDD = **1081.25 mV stock** (deltas_uV=[0]×6, kein OC); MSVDD = **1081.25 stock** (deltas_uV=[0]×6)
- XBAR_ratio = **0.95 stock** (noop; GPC→XBAR-Prop unjected)
- GPC VF curve = **unjected** (`GPC_VF_mono=True`; @1.081V=1980, @1.125V=1995)

## 3. Baseline vs. Nachher

| Metrik | Baseline (vor) | Nachher (apply) |
|---|---|---|
| GPC/Core (nvidia-smi clocks.sm) | 1965–1980 MHz (stock boost, bursty) | 1860–1965 MHz (stock boost, idle) — **unjected** (VF-Kurve intakt) |
| clocks.mem (nvidia-smi) | 10001 MHz (= 9501 + 500 existing) | 10001 MHz (= +500, User-Cap) — **identisch** (User's slimit-gui State) |
| XBAR offset (tuner) | +0 MHz | **+50 MHz** ✓ |
| MCLK offset (tuner) | +500 MHz (existing) | +500 MHz (User-Cap, konsistent) |
| NVVDD / MSVDD | 1081.25 stock | 1081.25 stock ✓ (deltas=[0]) |
| thermPol[2] | 83.0 °C | **90.0 °C** ✓ |
| power.limit | 500.00 W (Stage 2) | 500.00 W (intakt) ✓ |
| TGP (idle) | ~130–390 W (bursty Load) | ~136 W (idle) |

**Core NICHT angepasst** bestätigt: GPC-VF-Kurve verbatim, NVVDD/Ratio stock, clocks.sm im stock-Boost-Bereich (1965/1980 = VF-Top-Points, kein OC).

## 4. Stabilitäts-Test (ninfer-API-Load, wie Stage 2)

**Methodik:** `tdp-port/testrun/api_load.py` — sustained Chat-Completion-Last via ninfer-serve (Port 8080, Modell `qwen4-35b-a3b`, BF16/Quant-Matmuls im bestehenden 23-GB-Kontext, keine Neu-Allokation; cupy/torch-OOM-Blocker wie Stage 2). Parallel `nvidia-smi` Monitor (`-l 2`, 46 Samples).

**Final-State Test (+500 mem OC, XBAR=+50):**
| Metrik | Wert |
|---|---|
| Dauer / Last | **90.9 s**, 43 Requests, 17 200 Completion-Tokens, 189.3 tok/s |
| API-Fehler | **keiner** (rc=0) |
| Max Power-Draw | **376.95 W** (< 500 W ✓, Headroom ~123 W) |
| Max Temp | **67.44 °C** (grün; acoustic 90, hot 95, Limit 93) ✓ |
| SM-Clock | **1965 MHz konstant** (Min=1965, alle 46 Samples) → **kein Throttle** ✓ |
| clocks.mem | **10001 MHz konstant** (User-Cap, alle Samples) ✓ |
| power.limit | 500.00 W in allen Samples (gehalten) ✓ |
| Xid / NVRM | **keine Runtime-Fehler** (pkexec dmesg: nur Boot-Zeilen — Payload-Staging 457728 B @0x9200 + Modul-Load 620.85.02) ✓ |

**Referenz (earlier 90s-Test bei +1000 mem OC — höherer Stress):** 52 Requests, 20 800 Tokens, 90.2 s, max **407.49 W**, max **68.97 °C**, SM **1980 MHz konstant** → auch STABIL. (+500 = niedriger Stress → stabil per Extension + User's tägliche slimit-gui-Config.)

**Verdict: STABIL.** Sustained Load 90.9 s ohne Crash/Throttle/Xid; Power 377 W < 500 W; Temp 67 °C grün; SM/mem-Clocks konstant. Treiber/VBIOS-Override unversehrt.

## 5. slimitd-Interaktion (mem-OC ownership)

**Befund:** `slimitd` (SLimit-Daemon, root, `/usr/local/bin/slimitd`; User's GPU-Manager via slimit-gui GUI) feuert gRPC `GpuApplyMemoryTune` + `GpuApplyPowerLimit` + `GpuApplyFanCurve`. User re-applied mem-OC (+500) via slimit-gui um **12:10:21** → **clobberte** Tuner's initales +1000 zurück auf +500.
- **mem-OC wird vom User via slimit-gui verwaltet** (+500 = User-Cap ~10000 MHz). Tuner `--mclk` überlappt; +500 = konsistent (kein Clobber), +1000 = Konflikt (slimitd clobert).
- **XBAR/thermPol/NVVDD = Tuner-Domain** (slimitd touching XBAR nicht; thermPol/NVVDD stuck ✓).
- `nvidia-vbios-reconcile.timer` (15 min, `OnUnitInactiveSec=15min`) = Loader's VBIOS-reconcile (`/usr/libexec/nvidia-vbios lifecycle reconcile`; lief 12:10:09) — touching NVAPI-VF-Knobs nicht direkt (slimitd's `GpuApplyMemoryTune` war der MCLK-Reverter).

**Resolution:** Tuner MCLK=+500 (User-Cap) → konsistent mit slimit-gui. Mem-OC-Persistenz = slimit-gui-Setting (User-Domain); Tuner setzt +500 (match). XBAR=+50 persistent (Tuner-Knob, slimitd touching nicht).

## 6. Fallback / Reset / Reboot

- **`--reset` verfügbar:** `pkexec python3 ga102_tuner_linux.py --reset` → restore stock (XBAR=0, MCLK=0, NVVDD=1081.25, thermPol[2]=83, DRAM_dom=0). **NICHT nötig** (Stabil).
- **Volatile:** alle Tuner-Knobs = volatile NVAPI → revert auf Reboot/Driver-Reload. Nach Reboot: Tuner re-apply (`--profile daily --xbar 50 --mclk 500 --no-watchdog`) + slimit-gui mem-OC (+500) + Stage-2 power.limit (500 W, via slimit-gui/nvidia-smi).
- **KEIN Reboot, kein unbind/bind, kein rom-dump, kein diag-unlock.** Treiber/VBIOS-Override (F5, 500-W-Payload `c588daaa…`) intakt. `power.limit=500 W` (Stage 2) intakt.

## 7. Acceptance-Check

- [x] Constraints gemappt + dokumentiert (Core/XBAR/MCLK; User-Clarification "mem clock max 10000" → MCLK=+500)
- [x] Bounded Tuner-Apply (`--no-watchdog` + pkexec/root), verifiziert via `--status` + nvidia-smi
- [x] Stabilitäts-Test (43 req / 90.9 s, max 377 W, max 67 °C, SM 1965 konstant → STABIL)
- [x] Core NICHT angepasst (GPC-VF verbatim, NVVDD/Ratio stock)
- [x] Max 50 MHz OC (XBAR=+50) ✓
- [x] mem clock ~10000 MHz (MCLK=+500, User-Cap) ✓
- [x] `STAGE3-REPORT.md` + TASKS.md aktualisiert
- [x] KEIN Reboot, kein unbind/bind

Artefakte: `tdp-port/testrun/stage3-final-load-121411-monitor.csv` (Final-State Monitor), `stage3-load-121010-*` (earlier +1000-Test).