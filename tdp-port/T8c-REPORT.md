# T8c — Post-Reboot-Diagnose: power.max_limit 450 → 500 W

**Datum:** 2026-12-30 · **Agent:** T8c-Sub (read-only Diagnose, kein Reboot, kein GPU-Touch)

## Konklusion (TL;DR)

**Der NEUE Payload (500 W) ist geladen und aktiv. `power.max_limit` = 500.00 W.**
Der 450-W-Befund des Parent-Sessions stammt aus dem **vor** dem Reboot laufenden
Boot-Fenster (altes Payload live, `activation_matches=false`). Nach dem User-Reboot
(11:37:53) ist der Override aktiv → Ceiling 500 W. **Kein Fix nötig, kein weiterer
Reboot nötig.** Nächster Schritt: `sudo nvidia-smi -pl 500` (GPU-Set → User-Konsent).

## 1. Boot-Zeit & Boot-Pfad

| Quelle | Wert |
|---|---|
| `uptime -s` | **2026-12-30 11:37:53** (aktueller Boot) |
| dmesg Kernel cmdline | `BOOT_IMAGE=/boot/nvidia-vbios/vbios-7.0.0-56-generic-dc2cff78113bb7e0fecd/vmlinuz` → gebootet über den T8b-GRUB-Entry ✓ |
| `/boot/nvidia-vbios/vbios-7.0.0-56-generic-dc2cff78113bb7e0fecd/` | `vmlinuz` (11:32) + `initramfs.img` (11:33) vorhanden ✓ |
| Loader `last_attempt.finished` | Epoch 1798626847 = **11:34:07** → reconcile lief im **vorherigen** Boot-Fenster |

Hinweis: Parent-Fakt „Boot 11:20" ≈ Boot des vorherigen Fensters; finaler User-Reboot
= 11:37:53. T8b-Deploy (11:31) + Reconcile-Finish (11:34:07) lagen im Fenster davor →
dort war `activation_matches=false` / 450 W live (EXPECTED). Audit-EPOCH 1798627094 =
11:38:14 = Boot + ~21 s ✓ konsistent.

## 2. Messung `power.max_limit`

- `nvidia-smi --query-gpu=power.max_limit,power.limit,power.default_limit,vbios_version`
  → **`500.00 W, 420.00 W, 420.00 W, 94.02.42.00.F5`**
- `nvidia-smi -q -d POWER` → `Max Power Limit: 500.00 W`, `Current/Default Power Limit: 420.00 W`
- **Ceiling 500 W aktiv** (Ziel erreicht). Current-Limit bleibt Default 420 W (Set pending).

## 3. Gestagedes/Deployed ROM (SHA/Größe)

- `/var/lib/nvidia-vbios/roms/c588daaa40f8b8e8edbf7da2bb09b2ab6a34da709ea8b7eb595cf36b983a7cce.bin`
  — 495104 B, SHA `c588daaa…cce` ✓ (= neuer 500-W-Payload), deployed 11:31.
- Altes `5d16abc0…bin` (495104 B, 450 W) liegt weiterhin auf Platte, wird aber **nicht referenziert**.
- Manifest `tdp-apply-output/normalized-custom-119pct-500w.bin.json`: `output_sha256 = c588daaa…`,
  `output_size = 495104` — lokale Datei `sha256sum` = `c588daaa…` ✓ identisch mit deployed.
- **dmesg Boot-Staging (2.45 s):** `NVRM: vbios_override: GPU 0000:01:00 selected: 457728 bytes from offset 0x9200 staged for GSP`
  — Rechenweg: 495104 − 0x9200 (=37376) = **457728** ✓ exakt der neue Payload (Header-Offset abzug).

## 4. Alt-vs-Neu-Konklusion: **NEU (500 W) geladen & aktiv**

Belege (alle aus `nvbios system status` + Messungen):

1. `runtime.activation_matches` = **true** (vor Reboot: false).
2. `module_parameters.NVreg_RegistryBinaryFilePerDevice` observed = expected =
   `pci=0000:01:00.0;RmLinuxVbiosOverrideImage=620.85.02/vbios-override/0000:01:00.0-c588daaa40f8b8e8.bin` → **neuer Payload referenziert**.
3. `NVreg_RegistryDwordsPerDevice` = `RmLinuxVbiosOverride=2;RmLinuxVbiosOverrideSize=495104` (matches: true) → volle 495104-B-Größe des neuen Payloads.
4. `NVreg_RegistryDwords` = `RmLinuxVbiosOverrideDisable=0` → Override aktiv.
5. `power.max_limit` = 500 W live → Edit-Wirksamkeit (`power_max_w` 450→500) hardware-seitig bestätigt.
6. VBIOS F5 (Override-Kennung, beide Payloads aus MSI-F5-Source) —SHA/Size/Staging-Größe entscheiden, alle deuten auf NEU.

## 5. Angewandter Fix

**Keiner nötig.** Loader war bereits korrekt (enrolled/ready/triggered); Reconcile +
User-Reboot haben den neuen Payload aktiviert. Kein Loader-Re-Apply, kein Edit-Problem.

## 6. Loader-State (verifiziert)

| Feld | Wert |
|---|---|
| `enrolled` / `installed` / `ready` / `triggers_enabled` | **true / true / true / true** ✓ |
| `runtime.activation_matches` | **true** ✓ |
| `last_attempt.entry` | `vbios-7.0.0-56-generic-dc2cff78113bb7e0fecd` (state: ready) |
| `running_kernel` | `7.0.0-56-generic` (matches loaded module) |
| Module srcversion/version | `D22861E1…` / `620.85.02` — expected==observed ✓ |

## 7. Nächster Schritt

1. **User-Reboot: NICHT mehr nötig** — Override ist live (activation_matches=true, 500 W gemessen).
2. `sudo nvidia-smi -pl 500` — **GPU-Set → User-Konsent erforderlich** (Current-Limit noch 420 W Default).
3. Danach: BF16/cuBLAS-Stabilitätstests (Lastspitzen ≤ 500-W-Ceiling; gemessener Avg-Draw ~393 W, Power-Sample-Max 446 W → Headroom vorhanden).
4. Fallback bei Instabilität: `nvbios system disable` (+ Reboot für Stock-Zustand — User-Konsent).

## Regeln eingehalten

Kein Reboot (User reboote manuell, 11:37:53). GPU nur read-only (`--query-gpu`, `-q -d POWER`).
Kein unbind/bind, kein rom-dump, kein diag-unlock, kein `-pl`. Daten in `$HOME` (dieser Report).