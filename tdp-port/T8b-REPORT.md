# T8b-REPORT — RTX-3090-TDP-Payload mit echtem Ceiling-Lift NEU gebaut (500 W) + Loader re-apply

Datum: 2026-12-30 · Host: <hostname> · Kernel: 7.0.0-56-generic · Treiber: 620.85.02 (open, DKMS)
GPU: RTX 3090 GA102 @ 0000:01:00.0 · **OHNE Reboot, OHNE GPU-Touch** (nur read-only-Queries + System/Editor/Loader-Commands).

## Board + physische Connector-Klasse
- **Board:** MSI RTX 3090 **Suprim X** — Subsystem `1462:3882` (lspci, Device `10de:2204` rev a1). Board-Part-Number: N/A (nvidia-smi). Source-ROM: `tdp-port/msi-rtx3090-suprim-x.rom` (999424 B, VBIOS 94.02.42.00.F5, SHA `79fad7c3219fa578…4bd` — unverändert).
- **Physische Connector-Klasse: 3× 8-Pin → Klasse 3.** Die echte Suprim X hat 3× 8-Pin-Stromanschlüsse. Das ROM bestätigt das: `connector_1/2/3_power_rated_w|max_w`-Felder vorhanden (je 150/175 W stock, editierbar), `connector_count=3` → `effective_connector_class=3`.
  - Hinweis: die Tool-Tabelle `LINUX_CONNECTOR_TOPOLOGY` ("rtx 3090"→2) beschreibt den FE-Referenz-Fall (12-Pin ≈ 2-Klasse); für diese Karte gilt ROM + Physischkarte = **3-Klasse** (entscheidend, nicht die Tabelle).
  - 3-Klassen-Ceilings (Port): TGP ≤ 600 W absolut, ≤ 210/220 W per 8-Pin, ≤ 19,0/21,5 A per Connector, NVVDD ≤ 135/155 W, OCP ≤ 360/400 A.

## Ziel-TGP: exakt 500 W (User-Ziel)
- Stock: `power_default_w=420 W`, `power_max_w=450 W` (Live-Treiber meldet `power.max_limit=450`).
- `--preset verified-500w` (=143%) ergäbe auf 3-Klasse `round(420×1.43)=600` → **600 W** (TGP-Cap 600 W). Zu hoch fürs User-Ziel.
- **Gewählt: `--tdp-pct 119`** → `round(420×1.19) = round(499.8) = **500 W**` — exakt das User-Ziel, wohlwithin 3-Klassen-Ceilings (500 W = 119% von 420 W; Connector-Legs nur 167/194 W statt Stock-… ≤ 210/220 Cap). Begründung 600 W verworfen: User-Ziel ist explizit 500 W; 500 W ist auf 3× 8-Pin komfortabel sicher.
- Dry-Run-Bestätigung: „Zero-Flash TDP Plan: custom-119pct (**500 W** / 119.0% of 420 W) · Connectors: 3 detected (safety class=3) · nvbios --dry-run: OK (34 bytes changed, 15 fields verified, **0 forbidden fields**)".

## Edit-Plan (staged, verifiziert im Edit-Manifest)
| Feld | Before → After |
|---|---|
| `power_max_w` | 450 → **500** |
| `connector_1/2/3_power_rated_w` | 150 → 167 |
| `connector_1/2/3_power_max_w` | 175 → 194 |
| `connector_1/2_current_threshold_rated/max_ma` | 17000/19200 → 19000/21500 (connector_3 hat im ROM keine Current-Felder — korrekt übersprungen) |
| `nvvdd_output_ocp_rated/max_ma` | 247500 → 275000 |
| `nvvdd_power_threshold_rated/max_w` | 103.125 → 115 |
- **Hard-locked unverändert (zero-diff verifiziert):** PCIe x16 Slot (66/78 W, 11.35/12.5 A) + MSVDD Row 18 (121.5/135 A). **0 forbidden slot_*/msvdd_*-Felder** im Manifest.

## NEUES Payload (< 512 KiB GSP-Limit)
- Artefakt: `tdp-port/tdp-apply-output/normalized-custom-119pct-500w.bin`
- **SHA256: `c588daaa40f8b8e8edbf7da2bb09b2ab6a34da709ea8b7eb595cf36b983a7cce`** (alt/450W: `5d16abc0c397f2df…f80f8` — ersetzt)
- Größe: **495104 B** < 524288 B (512 KiB) ✓ · Representation: `ampere-relocated-v1`
- Edited-ROM (Vor-Stufe): `edited-custom-119pct-500w.rom`, SHA `1ee72ec24d0f49f1ae4d017b91a26decec5bb1cfd86e6f803256de7860c8487f` (Source `79fad7c3…` per `--expect-sha256` verifiziert)
- Kopie im Projekt: `payloads/msi-rtx3090-suprim-x-ampere-relocated-v1-500w.rom` (+ `.rom.json`-Manifest) ✓
- Deployment: `/var/lib/nvidia-vbios/roms/c588daaa…cce.bin` vom Loader abliefert ✓

## Loader-State (re-applied, OHNE Reboot)
| Schritt | State |
|---|---|
| prepare (`--device 0000:01:00.0 <payload> --driver-source src-open-gpu-kernel-modules-620.85.02 --userspace deb --initramfs initramfs-tools --boot-backend grub`) | `prepared` ✓ (Profile: `tdp-apply-output/prepared-custom-119pct-20261230-113102/profile.json`, Payload-ShA `c588daaa…` ✓) |
| disable (Trigger inaktiv für Re-Enrollment) | ✓ |
| install (`--repository loader`) | `published`, Runtime `/usr/local/lib/nvidia-vbios-tools/releases/a09805bb…` ✓ |
| enroll (`--profile …/profile.json`) | `enrolled`, version 620.85.02 ✓ |
| reconcile (`--kernel 7.0.0-56-generic --select-default`) | `ready` ✓, neuer Boot-Entry `vbios-7.0.0-56-generic-dc2cff78113bb7e0fecd` |
| enable (`--kernel 7.0.0-56-generic`) | `published`, `triggers_enabled: true` ✓ |
- `nvbios system status`: **enrolled=true, ready=true, triggers_enabled=true** ✓; `saved_entry=vbios-7.0.0-56-generic-dc2cff78113bb7e0fecd` ✓; Normal-Entry `gnulinux-simple-328226c3-…` bleibt Fallback.

## `nvbios system status` (Override-Parameter)
```
NVreg_RegistryDwordsPerDevice:  expected = "pci=0000:01:00.0;RmLinuxVbiosOverride=2;RmLinuxVbiosOverrideSize=495104"
                                observed = identisch            → matches: TRUE
NVreg_RegistryDwords:           "RmLinuxVbiosOverrideDisable=0" = "RmLinuxVbiosOverrideDisable=0" → matches: TRUE
NVreg_RegistryBinaryFilePerDevice: expected = "…0000:01:00.0-c588daaa40f8b8e8.bin" (NEU, 500 W)
                                   observed = "…0000:01:00.0-5d16abc0c397f2df.bin" (ALT, 450 W, live)
                                   → matches: FALSE  [EXPECTED bis Reboot — live Modul läuft noch auf altem Payload]
loaded_module: srcversion/version 620.85.02 → matches: TRUE
activation_matches: false [EXPECTED bis Reboot]
```
- `nvidia-smi --query-gpu=power.limit,power.max_limit` → **450.00 W, 450.00 W** — EXPECTED: Ceiling bleibt 450 bis Reboot (Override-Modul mit NEuem Payload加载 erst ab Boot).

## Port-Fixes unterwegs (in `tdp-port/nv_tdp_unlocker_linux.py`, re-apply-tauglich)
1. **BDF-Normalisierung:** nvidia-smi meldet `00000000:01:00.0` (8-Stellen-Domain) → `_normalize_bdf()` akzeptiert jetzt `{4,8}`-Domain, normalisiert auf 4 Stellen (`0000:01:00.0`).
2. **Re-Apply-Reihenfolge im `execute_apply_flow`:** `disable` → `install` → `enroll` (nutzt `prepare_res["profile"]` = `profile.json` statt Verzeichnis) → `reconcile --kernel K --select-default` → `enable`. (Loader exige inaktive Trigger vor Runtime-Ersetzung + Enroll; `enable` exigiert ready-State; `--select-default` nötig weil `disable` den Normal-Entry als Default restored hatte.)
3. **Runtime-Snapshot-Cleanup:** `__pycache__/*.pyc` im Release-Snapshot (von manischen T8-Läufen) = „foreign files" → einmalig删除 (`find …/releases -name __pycache__ -exec rm -rf`); `PYTHONDONTWRITEBYTECODE=1` gegen-Rezidiv.

## Nächster Schritt (User-Konsent nötig)
1. **User-Reboot-Konsent** → Boot-Entry `vbios-…-dc2cff78…` lädt Override-Initramfs mit **neuem 500-W-Payload** (`c588daaa…`).
2. Post-Reboot (Folgesub): `nvidia-smi -q -d POWER` → `power.max_limit` **> 450 W** (Ceiling-Lift bestätigt, erwartet ≥ 500).
3. `sudo nvidia-smi -pl 500` (GPU-Touch — User-Erlaubnis) → Limit auf 500 W.
4. Stabilität: BF16/cuBLAS-Last ~10–15 min, Power/Temperature monitoren, dmesg auf NVRM-Fehler.
5. Fallback bei Problem: `nvbios system disable` + Reboot → Normal-Entry (450-W-Stock-State).

## Risiken / Notes
- Payload-Manifest: „Experimental, not hardware validated" — Ceiling-Lift ist der Hardware-Test ab Reboot.
- `connector_3` hat im Source-ROM keine `current_threshold`-Felder — Plan/Editor überspringt sie korrekt (nur Power-Felder gestaged).
- Retention `awaiting-matching-running-ready` (1 Generation) — first Boot cleanup erwartet.