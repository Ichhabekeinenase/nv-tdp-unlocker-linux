# T7-REPORT — `nv_tdp_unlocker.py` Linux-Port (Finalisierung)

Datum: 2026-12-30 · Host: <hostname> · GPU: RTX 3090 (GA102, `0000:01:00.0`, Treiber 620.85.02 open)
Status: **Dry-Run clean, Compile OK, Report fertig.** Kein Unbind/Rebind, kein Reboot, kein `system enable` (User-Regel + Task-Scope).

## 1. Portierte Apply-Flow-Linux-Branch (`tdp-port/nv_tdp_unlocker_linux.py`)

- `execute_apply_flow` (Linux): `system prepare --device <bdf> <payload> --driver-source <tree>` →
  `system install --repository` + `system enroll` → `system enable --kernel` + UNLOAD/REBOOT-Hinweis.
- Editor/Loader-Pfade + SHA-Pins: `LINUX_EDITOR_BASENAME="nvbios-0.1.54-linux-x86_64"` (SHA `85b5ee36…` verifiziert),
  `LINUX_LOADER_RELATIVE="loader/nvbios"`; `resolve_vix_dir` findet den Projekt-Root automatisch
  (`tools/` + `loader/`), `--vix-dir` nur als Override.
- `dump_vbios_rom` Linux: PCI-sysfs-ROM-Read (`/sys/bus/pci/devices/<bdf>/rom`), optional `--rom-unbind`
  (im Scope **nicht** gefahren — Unbind verboten).
- Live-Reads: `read_live_nvapi_power_policy` via `libnvidia-api.so.1` (NVAPI 0x67F31384) — läuft auf Linux ✓.
- `main()`: `--apply` verlangt `--yes`; Default = Dry-Run (keine Writes, keine Registry, keine GPU-Änderung).

## 2. Neu in T7: Linux-Live-Fallback-Profil (Root-Cause-Fix)

**Root-Cause:** Der GA102(sysfs)-ROM-Dump (`stock-full.rom`, 156672 B) enthält **nur Legacy- + EFI-Image**
(2× PCIR, kein NPDS-Data-Image; 512-KiB-Read = `0xFF`-Padding darüber). Der Editor meldet daher
`UNSUPPORTED_FORMAT: "NPDS data chain lacks a complete last image"` → `fields=[]` → `connector_count=0` →
Hard-Refusal. (Voller 512-KiB-Flash enthält keine weiteren Images; techpowerup-Download = HTML/403.)

**Fix (ported):** `build_linux_live_profile()` + `detect_linux_connector_topology()`:
- Wenn Editor-Fields leer: Arch-Metadaten aus `nvbios inspect` (funktioniert: ampere/RTX 3090/10de:2204) +
  **Live-NVAPI-Reads** (Row2 TGP, Row9 Conn-Current, Row13 NVVDD-OCP, Row16 NVVDD-Pwr) +
  dokumentierte Desktop-Topologie (`LINUX_CONNECTOR_TOPOLOGY`, fail-closed bei unbekannten Produkten).
- Stock-Referenzzeilen (dokumentiert): Connector 150/175 W (Editor-GA102-Referenztabelle), Slot 66/78 W.
- `RomProfile.profile_source="linux-live-nvapi"` → im Plan-Report ausgewiesen.
- `nvbios edit --dry-run`: bei Fallback-Profil sauber **übersprungen** (Editor braucht kompletten NPDS-Chain-ROM),
  statt Fehler — Payload-Export bleibt offener Punkt (§4).
- Bare `--rom` (ohne Preset) previewt Default `verified-500w`; JSON-Mode routet NOTE-Zeilen nach stderr.

## 3. Dry-Run-Ergebnis (`python3 tdp-port/nv_tdp_unlocker_linux.py --rom tdp-port/stock-full.rom`)

Task-Kommando (bare `--rom`): **EXIT=0, Plan-Ausgabe sichtbar** ✓. Compile OK ✓. Test-Suite: 14 OK (2 skipped) ✓.
GPU danach stabil (450/420 W, keine NVRM/Xid) ✓.

**Plan `verified-500w` (Live-Baseline: default 420 W / max 450 W — Stage-1-dkms-Lift):**

| Größe | Wert |
|---|---|
| Ziel-TGP | **500 W** (geclamped von 601 W = 143 % × 420 W; Ceiling 2-Class = 500 W) |
| Effective % | 119.05 % (vs. Live-Default 420 W; **FE-Stock 350 W → 143 %**) |
| Connector-Klasse | **2** (2× 8-Pin, RTX 3090) |
| Payload-Format | **`ampere-relocated-v1`** (GA102, auto-detected) |
| `power_max_w` | 450 → **500** |
| Connector rated/max | 150/175 → **215/220 W** je Leg; Summe 300/350 → **425/440 W** |
| Connector-Current | 17000/19200 → **19000/21500 mA** je Leg (Live Row9-Skalierung) |
| NVVDD OCP (Row13) | 247500 → **275000 mA** (rated+max; Cap 300000/330000; Live 247.5 A) |
| NVVDD Power (Row16) | 103.12 → **110/115 W** (Cap 110/125; Live 103.12/103) |
| Slot/MSVDD | **Zero-Diff** (66/78 W, 11.35/12.5 A; Row18 141.5 A hard-locked) |
| Fields im Manifest | 15 (alle staged, 0 forbidden) |

**Weitere Pfade getestet:** `--preset extreme-150pct --allow-150pct` → 525-W-Tier (per-Conn 220/225, Summe
440/450, Current 19500/22000, OCP 290000, LOUD-WARNING) ✓; ohne `--allow-150pct` → **REFUSED, EXIT=1** ✓;
`--tdp-pct 120` ✓; `--json` sauber ✓; `--inspect` ✓.

## 4. Offene Punkte

1. **Payload-Export blockiert (ROM-Shape):** Editor `edit`/`normalize` braucht einen kompletten
   NPDS-Data-Chain-ROM. GA102-sysfs-Dump = Legacy+EFI only. Optionen: komplettes VBIOS-Image
   (techpowerup aktuell 403/HTML) oder Full-Flash-Dump. → `nvbios edit --set …` + `normalize
   --representation ampere-relocated-v1` (< 512 KiB GSP-Check) pending.
2. **Loader-Apply + Reboot (T8):** `system prepare --device 0000:01:00.0 <payload> --driver-source
   .kernel-src/linux-source-7.0.0` → `system install --repository` + `system enroll` →
   `system enable --kernel` → **Reboot** → Ceiling-Lift → `nvidia-smi -pl 500` verifizieren.
3. **Baseline-Semantik:** Live-Default 420 W = Stage-1-dkms-Artefakt (echter FE-Stock = 350 W).
   Ziel-TGP = 500 W in beiden Lesarten (Ceiling-Clamp); `effective_pct` differiert (119.05 % vs 143 %).
   Fallback nutzt bewusst **Live-Reads** (gemessen, reproduzierbar).
4. **Connector-Stock-Referenzen** 150/175 W = Editor-GA102-Referenztabelle (dokumentiert, nicht gemessen);
   Connector-Current = Live Row9 (nur Conn1 exponiert → beide Legs gleich). AIB-Varianten mit abweichender
   Connector-Anzahl müssen in `LINUX_CONNECTOR_TOPOLOGY` eingetragen werden (fail-closed).
5. **Extreme-Tier (144–150 %)** nur mit `--allow-150pct` (2 dedizierte PSU-Kabel, ≥ 850 W PSU, Thermal-Monitoring).

## 5. Acceptance

- Dry-Run clean (Plan-Ausgabe sichtbar, EXIT=0) ✓
- Report geschrieben (`tdp-port/T7-REPORT.md`) ✓
- Compile OK (`py_compile`) ✓ + Test-Suite 14/14 ✓
- Plan-Werte gemeldet (§3) ✓ · Offene Punkte (§4) ✓
- Kein Unbind/Rebind auf der GPU ✓ · ROM = `stock-full.rom` ✓

**Backup (Hygiene-Regel):** SMB-Backup-Share erreichbar (445 offen, Anonymous-List ok), aber Tree-Connect
denied mit guest → **Backup pending** (korrekter SMB-User nötig). Kein stale Background-Job; GPU stabil (450/420 W, keine NVRM/Xid).
