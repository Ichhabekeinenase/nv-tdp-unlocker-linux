# Credits — Sources, Licenses, and What Was Taken

This project stands on the work of others. Every borrowed piece is listed here
with its origin, license, and what was adapted. **Credits are split per repo:**
this repo credits the sources relevant to *its* content (TDP/Tuner/Loader/
Editor); the slimit enhancements live in the separate slimit repo, whose
`CREDITS.md` credits ssprea/slimit + the enhancement sources. The repo is a
flat Git project: the vendored clones' own `.git` directories were removed;
their upstream origins and licenses are recorded below. Local deltas against
the vendored upstreams are preserved as patch files in `docs/patches/`.

## Companion repos

- **slimit repo** — https://github.com/Ichhabekeinenase/slimit — fork of
  `ssprea/slimit` + the T12–T21 Linux enhancements (NVVDD/MSVDD knobs,
  tuner-knob bridge, fan curves, live telemetry, GUI redesign). Built by
  `install.sh` (clones `SLIMIT_REPO`). Its `CREDITS.md` credits ssprea/slimit
  and links back here. Patch-Diff reference: `docs/patches/slimit-2.0.0-local-changes.diff`.
- **hawtmale-oss/nv-tdp-unlocker fork** — https://github.com/Ichhabekeinenase/nv-tdp-unlocker
  — fork of the original Windows suite (GPL-2.0).

## Direct sources (code adapted)

### hawtmale-oss/nv-tdp-unlocker — GPL-2.0
- **Origin:** `repo/` (clean clone; upstream LICENSE = GPL-2.0). Windows
  TDP-Unlocker / VBIOS-editor suite (`nv_tdp_unlocker.py`,
  `ga102_silicon_tuner.py`, `nv_unlock_suite.py`, safety matrix/presets,
  `upstream_releases.json` release pinning). Fork:
  https://github.com/Ichhabekeinenase/nv-tdp-unlocker.
- **Taken/adapted:**
  - Stage-2 Linux port `tdp-port/nv_tdp_unlocker_linux.py`: apply-flow
    Linux branch (VIX-loader/dkms path instead of Windows VBIOS flash), PCI
    BDF normalization, loader re-apply ordering, Linux live-fallback profiles.
  - Stage-3 tuner port basis `tuner-port/ga102_tuner_linux.py`: the Windows
    GA102 silicon tuner ported NVAPI(`nvapi64.dll`/win32) → `CDLL`
    (`libnvidia-api.so.1`); control IDs, VF/threshold tables, watchdog and
    SIGTERM-revert plumbing kept from the original.
  - `upstream_releases.json` pinning philosophy (SHA-verified release pins,
    zero binaries committed) — kept and reused.
- **What stays ours:** Linux branch, loader integration, undervolt/MSVDD
  extensions, tuner-knob bridge wiring.

### ssprea/slimit (via the slimit repo) — upstream license: see upstream repo
- **Origin:** separate repo https://github.com/Ichhabekeinenase/slimit (fork of
  `ssprea/slimit` + T12–T21 Linux enhancements). Avalonia GUI + gRPC daemon
  GPU manager (NVML-based), OC profiles, fan curves. `install.sh` clones it
  (`SLIMIT_REPO`) → `slimit-src/` and builds Daemon+GUI.
- **Credit detail:** lives in the slimit repo's `CREDITS.md` (split — this repo
  credits only what *it* takes: the tuner-knob bridge contract the daemon
  exposes, plus the build/install wiring here).

### Panchovix/nvidia-linux-vbios-vix-loader — GPL-3.0-or-later AND MIT
- **Origin:** `loader/` (clean clone). Linux VIX loader: loads a modified
  VBIOS per GPU at boot in memory through the open kernel modules; separate
  boot entry + normal fallback; auto-rebuild after driver updates. Provides
  the `nvbios` CLI (`nvidia_vbios.cli:main`).
- **Taken/adapted:** installed as the `nvbios` CLI (via pipx by
  `install.sh`). One local fix kept as `docs/patches/loader-boot-initrd-fix.diff`
  (GRUB entries without an initrd — e.g. memtest86+ — are not boot images).
- **Note:** Ubuntu 26.04 + apt driver path is user-reported/experimental
  upstream (loader README); GA102 `ampere-relocated-v1` documented.

### Panchovix/nvidia-vbios-vix-editor — GPL-3.0
- **Origin:** `editor-src/` (clean clone) + `tools/nvbios-0.1.54-linux-x86_64`
  (Linux release binary, SHA-256 verified via `tools/SHA256SUMS.nvbios`).
  Offline NVIDIA VBIOS power/OCP table editor, verifier, normalizer.
- **Taken/adapted:** the `nvbios` editing/normalizing workflow used to build
  the 500 W payload (normalize → edit → export). Binary pinned by SHA; source
  vendored as reference.

### NVIDIA/open-gpu-kernel-modules — MIT / GPLv2 (dual; kernel-open = GPLv2)
- **Origin:** `src-open-gpu-kernel-modules-620.85.02/` (clean clone @ tag
  620.85.02; gitignored, re-cloned by `install.sh`).
- **Taken/adapted:** driver source tree the loader builds its DKMS override
  against (`--driver-source`). Nothing modified upstream-side.

## Libraries / interfaces used (no code taken, or IDs borrowed)

- **NVAPI / NVML / NVTX (NVIDIA)** — `libnvidia-api.so.1` (NVAPI RM client on
  Linux) + NVML. License: NVIDIA driver/library terms. Used for tuner control
  IDs, voltage rails, telemetry.
- **ilya-zlobintsev/LACT — GPL-3.0** — verified Linux NVAPI interface IDs
  (`lact-daemon/src/server/gpu_controller/nvidia/nvapi.rs`) borrowed into the
  tuner for the IDs that differ from the Windows tuner (VOLT_RAILS control,
  CLK_PROP_RELS, CLK_MEASURE fallbacks). IDs only, no code.
- **.NET SDK — MIT** — build toolchain (slimit Daemon/GUI build via
  `install.sh`; net10.0). Runtime of the slimit daemon/GUI (slimit repo).
- **pkexec / Polkit — LGPL** — elevation for tuner setters (GUI prompt path).
- **Python 3 — PSF** — tuner/ports/test scripts; loader CLI runtime (≥3.11).
- **GNU make / git / dpkg-dkms / GRUB** — build + boot plumbing.

(Slimeit-GUI-UI-Referenz [MSI Afterburner] + CommunityToolkit.Mvvm +
Avalonia/gRPC werden im slimit-Repo's `CREDITS.md` creditet — dortige GUI-Arbeit.)

## What we added (ours)

- Linux ports: Stage-2 (`tdp-port/nv_tdp_unlocker_linux.py`), Stage-3
  (`tuner-port/ga102_tuner_linux.py` incl. MSVDD setter + undervolt path).
- slimit enhancements T12–T21 → **slimit repo** (github.com/Ichhabekeinenase/slimit).
- Loader GRUB initrd fix (see `docs/patches/`).
- Payload workflow + 500 W payload (`payloads/`, example: MSI RTX 3090
  Suprim X, `ampere-relocated-v1`, 495 104 B).
- Packaging: portable `install.sh`, `.gitignore`, `LICENSE` (MIT +
  No-Claude clause), `CREDITS.md`, docs, stability test scripts
  (`tdp-port/testrun/api_load.py`, `bf16_stress.py`).
- GUI-Stabilitäts-Fix: `__GLX_VENDOR_LIBRARY_NAME=mesa` Desktop-Entry Env
  (NVIDIA-GLcore-Segfault auf Xwayland-GLX → Mesa-GLX; im slimit-Repo).

## AI assistance

All original local work in this repo (Stage-2/Stage-3 ports, packaging, docs)
and the slimit enhancements (slimit repo) were produced with AI assistance:
**Qwen4** (`local-ninfer/qwen4-35b-a3b`) through an agentic coding harness.
No Claude was involved. The AI is a tool, not an author — see `LICENSE`
(AI-attribution clause) and `docs/GIT-PACKAGING.md`.

## Hardware/example data (not a requirement)

GPU-specific values in docs/reports (BDF `0000:01:00.0`, subsystem
`1462:3882`, VBIOS `94.02.42.00.F5`, payload SHA `c588daaa…`) are examples
from the reference board (RTX 3090 / GA102), detected at runtime otherwise.
See README "Getestete Umgebung & Treiber".