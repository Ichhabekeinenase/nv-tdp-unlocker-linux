# nv-tdp-unlocker-linux

Linux-Port der TDP-Unlocker-/VBIOS-Suite plus slimit-GUI-Enhancements für
NVIDIA GA102 (RTX 3090): Power-Limit über einen VBIOS-Override (VIX-Loader +
Open-Kernel-Modules), einen NVAPI-Silicon-Tuner und eine erweiterete
slimit-GUI/Daemon-Kombination (Tuner-Knobs, Live-Telemetrie, NVVDD/MSVDD,
Fan-Kurven, OC-Profile).

Portabel: Repo anywhere klonen, `./install.sh` — keine hardcoded Pfade, keine
persönlichen System-Fakten im Weg (GPU-Werte werden zur Laufzeit detectet;
Referenz-Werte stehen als Beispiel in `CREDITS.md` / hier unten).

## Bausteine

- **Stage 2 — Power-Limit (VBIOS-Override):** `tdp-port/nv_tdp_unlocker_linux.py`
  (Port von `hawtmale-oss/nv-tdp-unlocker`): editiert die Power-Max-Tabelle der
  VBIOS (Beispiel: 450 W → 500 W), exportiert einen relocierten Payload
  (`ampere-relocated-v1`, < 512 KiB GSP-Limit), der VIX-Loader
  (`Panchovix/nvidia-linux-vbios-vix-loader`) bootet den GA102 mit dem
  Custom-VBIOS im Memory; eigener Boot-Eintrag + normaler Fallback.
- **Stage 3 — Silicon-Tuner:** `tuner-port/ga102_tuner_linux.py` (Port von
  `ga102_silicon_tuner.py`, NVAPI `nvapi64.dll` → `CDLL("libnvidia-api.so.1")`):
  XBAR-/MCLK-Offsets, Therm-Policy, NVVDD/MSVDD (inkl. Undervolt), Watchdog +
  SIGTERM-Auto-Revert, `--status --json`-Telemetrie. Bounded: `--no-watchdog`
  (apply once + exit) oder Watchdog-Loop; `--reset` = stock.
- **slimit GUI/Daemon:** `slimit-src/` (lokaler Patch auf `ssprea/slimit` 2.0.0):
  NVVDD/MSVDD-Knobs via NVAPI, Tuner-Knob-Bridge (`GpuApplyTunerKnobs` /
  `GpuGetTunerTelemetry`, Pfad via `SLIMIT_TUNER_SCRIPT`), Live-Telemetrie,
  Mem-Temp-Fan-Kurven, Experten-Modus, OC-Profile. Patch-Diff:
  `docs/patches/slimit-2.0.0-local-changes.diff`.

## Struktur

| Pfad | Inhalt |
|---|---|
| `install.sh` | Portabler Installer (Deps → nvbios → driver-source → slimit → tuner → VBIOS-Override) |
| `tdp-port/` | Stage-2-Port (`nv_tdp_unlocker_linux.py`) + Reports (`T7`–`T8c`, `STAGE2-FINAL`) + Test-Skripte |
| `tuner-port/` | Stage-3-Tuner-Port (`ga102_tuner_linux.py`) + Tests + `STAGE3-REPORT.md` |
| `slimit-src/` | slimit-Source (Daemon/GUI/CLI/Contracts) mit lokalen Enhancements (T12–T21) |
| `repo/` | Vendored-Upstream-Clone `hawtmale-oss/nv-tdp-unlocker` (GPL-2.0) |
| `loader/` | Vendored-Upstream-Clone `Panchovix/nvidia-linux-vbios-vix-loader` (GPL-3.0/MIT) — `nvbios`-CLI |
| `editor-src/` | Vendored-Upstream-Clone `Panchovix/nvidia-vbios-vix-editor` (GPL-3.0) — VBIOS-Editor |
| `tools/` | `nvbios`-Linux-Release-Binary (SHA-256-verifiziert) + `SHA256SUMS.nvbios` |
| `payloads/` | VBIOS-Payloads (Beispiel: MSI RTX 3090 Suprim X, 500 W) + Edit-Metadaten |
| `profiles/` | Loader-Profile (generiert von `nvbios system prepare`; gitignored) |
| `docs/` | Guides (`INSTALL-ubuntu.md`), Enhance-Reports, `GIT-PACKAGING.md`, `patches/` (lokale Diffs) |
| `TASKS.md` | Task-History T1–T21 |

Nicht getrackt (`.gitignore`): Build-Artefakte (`bin/`, `obj/`), Venvs,
`src-open-gpu-kernel-modules-620.85.02/` (Driver-Source, von `install.sh`
als Clone @ Tag 620.85.02 nachgezogen), `profiles/`, tdp-port-Artefakte
(ROM-Dumps, nvbios-Runs, `tdp-apply-output/`).

## Installation

```sh
git clone <repo-url>
cd nv-tdp-unlocker-linux
./install.sh            # portabel + idempotent; ./install.sh --help für Optionen
```

Dependencies: `python3` ≥ 3.11, `.NET-SDK` (für den slimit-Build; net10.0),
`git`, `make`, `pipx` (oder `pip`), `pkexec`/Polkit (Elevation für Tuner-Setter
+ Override). VBIOS-Override zusätzlich: NVIDIA-Treiber mit Open-Kernel-Modules
(615+/620.x) + DKMS-Quelle (wird von `install.sh` geklont).

Manuelle Schritte / Ubuntu-Details: `docs/INSTALL-ubuntu.md`. Packaging-Details:
`docs/GIT-PACKAGING.md`.

## Verwendung (Beispiele)

```sh
# Tuner-Status (read-only)
python3 tuner-port/ga102_tuner_linux.py --status

# Tuner apply (bounded; Setter brauchen root → pkexec)
pkexec python3 tuner-port/ga102_tuner_linux.py --profile daily --xbar 50 --mclk 500 --no-watchdog

# Tuner stock zurück
pkexec python3 tuner-port/ga102_tuner_linux.py --reset

# slimit-GUI
slimit-gui            # oder Desktop-Eintrag "SLimit"

# VBIOS-Override (500 W) — manuell, nach docs/INSTALL-ubuntu.md:
nvbios system prepare --device <BDF> payloads/<payload>.rom \
  --driver-source src-open-gpu-kernel-modules-620.85.02 --userspace deb --output profiles/override
nvbios system install --repository .
nvbios system enroll --profile profiles/override/profile.json
nvbios system reconcile --kernel "$(uname -r)"
nvbios system enable  --kernel "$(uname -r)"
# → Reboot nötig; danach: nvidia-smi -pl <limit>
```

## Referenz-Hardware (Beispiel — kein Requirement)

Entwickelt/verifiziert auf: RTX 3090 (GA102, Subsystem `1462:3882`,
BDF `0000:01:00.0`, MSI Suprim X), Ubuntu 26.04, Treiber 620.85.02 (open,
apt/DKMS), Secure Boot aus. Payload: `payloads/msi-rtx3090-suprim-x-ampere-relocated-v1-500w.rom`
(495 104 B, 500 W). Andere GPUs: eigenes Payload erzeugen; BDF/Payload werden
von `install.sh` detectet bzw. per `--payload` gewählt.

## Lizenz & Credits

- **Lizenz:** MIT + "No-Claude"-Clause → `LICENSE` (Interpretation in
  `docs/GIT-PACKAGING.md`).
- **Credits:** alle Sources + was adaptiert/genommen wurde → `CREDITS.md`.

## History / Doku

`TASKS.md` (T1–T21), `docs/` (Enhance-Reports, Guides), `tdp-port/*REPORT*.md`,
`tuner-port/STAGE3-REPORT.md`, `docs/patches/` (lokale Diffs gegen die
Vendored-Upstreams), `docs/GIT-PACKAGING.md` (Packaging-Report).
