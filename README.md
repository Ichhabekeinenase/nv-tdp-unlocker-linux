# nv-tdp-unlocker-linux

Linux-Port der TDP-Unlocker-/VBIOS-Suite für NVIDIA GA102 (RTX 3090):
Power-Limit über einen VBIOS-Override (VIX-Loader + Open-Kernel-Modules) +
ein NVAPI-Silicon-Tuner. Die slimit-GUI/Daemon-Enhancements leben in einem
**eigenen Repo**: [`github.com/Ichhabekeinenase/slimit`](https://github.com/Ichhabekeinenase/slimit)
(Fork von `ssprea/slimit` + T12–T21 Linux-Enhancements) — `install.sh` klont
und baut es; beide Repos verlinken sich bidirektional.

Portabel: Repo anywhere klonen, `./install.sh` — keine hardcoded Pfade, keine
persönlichen System-Fakten im Weg (GPU-Werte werden zur Laufzeit detectet;
Referenz-Werte stehen als Beispiel in `CREDITS.md` / hier unten).

## Notice — Test-Environment & Warranty (Disclaimer)

**DE — Test-Umgebung & Garantie:** Verifiziert unter **Proxmox** mit
**Zagitta GPU Unlock** — alles läuft in einer **Virtuellen Maschine** und wurde
**nur so getestet** (Proxmox + VM + Zagitta GPU Unlock). Andere Setups
(Bare-Metal, andere Hosts/Hypervisoren) wurden **nicht** getestet. **Absolut
keine Garantie** — "AS IS", ohne Mängelgewähr (→ `LICENSE`: MIT-Warranty-
Clausel + "No AI warranty").

**EN — Test environment & warranty:** Verified under **Proxmox** with **Zagitta
GPU Unlock** — everything runs in a **virtual machine** and was tested **only that way** (Proxmox + VM + Zagitta GPU Unlock). Other setups (bare-metal, other
hosts/hypervisors) were **not** tested. **Absolutely no warranty** — "AS IS",
without warranty of any kind (see `LICENSE`: MIT warranty clause + "No AI
warranty").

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
- **slimit GUI/Daemon — eigenes Repo:**
  [`github.com/Ichhabekeinenase/slimit`](https://github.com/Ichhabekeinenase/slimit)
  (Fork von `ssprea/slimit` + T12–T21 Linux-Enhancements: NVVDD/MSVDD-Knobs via
  NVAPI, Tuner-Knob-Bridge (`GpuApplyTunerKnobs`/`GpuGetTunerTelemetry`, Pfad via
  `SLIMIT_TUNER_SCRIPT`), Live-Telemetrie, Fan-Features (Mem-Temp-Kurven add/remove/apply/reset, temp-source-selector, Fan-%-Readout, Fan-Tab, Auto-Reset), Experten-Modus,
  OC-Profile). `install.sh` klont dieses Repo (`SLIMIT_REPO`) → `slimit-src/`
  (gitignored) und baut Daemon+GUI. Bidirektionaler Link: das slimit-Repo
  verlinkt zurück hierher. Patch-Diff (Referenz):
  `docs/patches/slimit-2.0.0-local-changes.diff`.

## Struktur

| Pfad | Inhalt |
|---|---|
| `install.sh` | Portabler Installer (Deps → nvbios → driver-source → slimit-Clone+Build → tuner → VBIOS-Override) |
| `tdp-port/` | Stage-2-Port (`nv_tdp_unlocker_linux.py`) + Reports (`T7`–`T8c`, `STAGE2-FINAL`) + Test-Skripte |
| `tuner-port/` | Stage-3-Tuner-Port (`ga102_tuner_linux.py`) + Tests + `STAGE3-REPORT.md` |
| slimit (Repo) | **eigenes Repo:** `github.com/Ichhabekeinenase/slimit` (Fork `ssprea/slimit` + T12–T21 Enhancements); `install.sh` klont `SLIMIT_REPO` → `slimit-src/` (gitignored) |
| `repo/` | Vendored-Upstream-Clone `hawtmale-oss/nv-tdp-unlocker` (GPL-2.0) |
| `loader/` | Vendored-Upstream-Clone `Panchovix/nvidia-linux-vbios-vix-loader` (GPL-3.0/MIT) — `nvbios`-CLI |
| `editor-src/` | Vendored-Upstream-Clone `Panchovix/nvidia-vbios-vix-editor` (GPL-3.0) — VBIOS-Editor |
| `tools/` | `nvbios`-Linux-Release-Binary (SHA-256-verifiziert) + `SHA256SUMS.nvbios` |
| `payloads/` | VBIOS-Payloads (Beispiel: MSI RTX 3090 Suprim X, 500 W) + Edit-Metadaten |
| `profiles/` | Loader-Profile (generiert von `nvbios system prepare`; gitignored) |
| `docs/` | Guides (`INSTALL-ubuntu.md`), Enhance-Reports, `GIT-PACKAGING.md`, `GITHUB-UPLOAD.md`, `screenshots/`, `patches/` (lokale Diffs) |
| `TASKS.md` | Task-History T1–T22 |

Nicht getrackt (`.gitignore`): Build-Artefakte (`bin/`, `obj/`), Venvs,
`src-open-gpu-kernel-modules-620.85.02/` (Driver-Source, von `install.sh`
als Clone @ Tag 620.85.02 nachgezogen), `slimit-src/` (slimit-Quelle, von
`install.sh` aus dem slimit-Repo geklont), `profiles/`, tdp-port-Artefakte
(ROM-Dumps, nvbios-Runs, `tdp-apply-output/`).

## Installation

```sh
git clone https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux.git
cd nv-tdp-unlocker-linux
./install.sh            # portabel + idempotent; ./install.sh --help für Optionen
```

Optionen / Env-Overrides (Details: `./install.sh --help`):

| Flag / Env | Effekt |
|---|---|
| `--skip-slimit` | slimit-Daemon+GUI-Build überspringen |
| `--skip-vbios` | VBIOS-Override-Step (prepare/enroll/reconcile/enable) überspringen |
| `--payload FILE` / `VBIOS_PAYLOAD` | VBIOS-Payload für den Override (Default: erstes `payloads/*relocated*.rom`) |
| `PREFIX` | Install-Prefix (Default `/usr/local`) |
| `DRIVER_TAG` | open-gpu-kernel-modules-Tag (Default `620.85.02`) |
| `SLIMIT_REPO` | slimit-Repo zum Klonen+Bauen (Default `https://github.com/Ichhabekeinenase/slimit.git`) |
| `USERSPACE` | `deb` \| `rpm` \| `pacman` \| `manual` (auto-detect) |
| `TUNER_INSTALL_DIR` | Tuner-Install-Verzeichnis (Default `$PREFIX/lib/nv-tdp-unlocker/tuner-port`) |

Dependencies: `python3` ≥ 3.11, `.NET-SDK` (für den slimit-Build; net10.0),
`git`, `make`, `pipx` (oder `pip`), `pkexec`/Polkit (Elevation für Tuner-Setter
+ Override). slimit-Quelle: `install.sh` klont `SLIMIT_REPO` (das slimit-Repo)
→ `slimit-src/`. VBIOS-Override zusätzlich: NVIDIA-Treiber mit
Open-Kernel-Modules (615+/620.x) + DKMS-Quelle (wird von `install.sh` geklont).

Manuelle Schritte / Ubuntu-Details: `docs/INSTALL-ubuntu.md`. Packaging-Details:
`docs/GIT-PACKAGING.md`. Upload/Issue/Fork/Restructure: `docs/GITHUB-UPLOAD.md`.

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

## Screenshots

slimit-GUI (Avalonia, Linux — aus dem slimit-Repo) — 4 Tabs: **Status**,
**Tuning**, **Fan**, **Experte** (Experte erst nach Toggle „Experten-Modus AN"):

![Status](docs/screenshots/status.png)
![Tuning](docs/screenshots/tuning.png)
![Fan](docs/screenshots/fan.png)
![Experte](docs/screenshots/experte.png)

Capture-Methode: GUI-Instanz auf **Xvfb :2** + AT-SPI-Tab-Select
(`page tab` → `select`) + `scrot` + Crop via `xdotool`-Geometrie. Auf
`:0` (Wayland/Xwayland) liefern grim (kein wlr-screencopy),
gnome-screenshot (X11-Fallback 0×0) und scrot nur Black-Artefakte →
Xvfb (echter X-Server) gibt echte Pixels.

## Getestete Umgebung & Treiber (Referenz — kein Requirement)

- **Treiber:** `nvidia-dkms-620-open` (620.85.02-0ubuntu0.26.04.1) +
  `nvidia-driver-620-open` — NVIDIA-**Open-Kernel-Modules** via DKMS
  (Ubuntu: `sudo apt install nvidia-dkms-620-open`). Open-Kernel-Modules
  (615+/620.x) sind Voraussetzung für VIX-Loader/VBIOS-Override.
  Zusätzlich auf der Referenz-Board: DKMS `gpu-unlock/2.0.0` (BF16-Unlock
  vor Treiberload — Stufe-1-Äquivalent).
- **OS/Kernel:** Ubuntu 26.04.1 LTS — **in Virtueller Maschine (Proxmox-Host,
  `Zagitta GPU Unlock`; siehe Notice)**; Kernel `7.0.0-56-generic`, Secure Boot aus.
- **GPU:** RTX 3090 (GA102, Subsystem `1462:3882`, BDF `0000:01:00.0`,
  MSI Suprim X). Payload: `payloads/msi-rtx3090-suprim-x-ampere-relocated-v1-500w.rom`
  (495 104 B, 500 W). Andere GPUs: eigenes Payload erzeugen; BDF/Payload werden
  von `install.sh` detectet bzw. per `--payload` gewählt.
- **GUI-Stabilität:** slimit-GUI auf Wayland/Xwayland — NVIDIA-GLcore
  segfaultet auf Xwayland-GLX (`libnvidia-glcore.so.620.85.02`) → Desktop-Entry
  setzt `Env=__GLX_VENDOR_LIBRARY_NAME=mesa` (Mesa-GLX/llvmpipe) → stabil.

## AI-Hinweis — "das alles mit AI gemacht"

Das Projekt wurde — abgesehen von den vendored Upstreams — **komplett mit
AI-Unterstützung erstellt**: die Linux-Ports, slimit-Enhancements, `install.sh`,
Doku und das Packaging came von **Qwen4** (`local-ninfer/qwen4-35b-a3b`)
durch ein agentic Coding-Harness. **Kein Claude beteiligt.** AI = Tool, nicht
Autor (→ `LICENSE`, "MIT No Claude"-Clause; Interpretation in
`docs/GIT-PACKAGING.md`). Ehrlich dokumentiert: Adaptiertes → `CREDITS.md`,
Task-History → `TASKS.md`.

## Lizenz & Credits

- **Lizenz:** MIT + "No-Claude"-Clause → `LICENSE` (Interpretation in
  `docs/GIT-PACKAGING.md`).
- **Credits:** Sources dieses Repos (TDP/Tuner/Loader/Editor) → `CREDITS.md`;
  slimit-Sources → `CREDITS.md` im slimit-Repo (Split, je Repo creditet seine
  Sources).

## History / Doku

`TASKS.md` (T1–T22), `docs/` (Enhance-Reports, Guides, `GITHUB-UPLOAD.md`),
`tdp-port/*REPORT*.md`, `tuner-port/STAGE3-REPORT.md`, `docs/patches/` (lokale
Diffs gegen die Vendored-Upstreams), `docs/GIT-PACKAGING.md` (Packaging-Report).