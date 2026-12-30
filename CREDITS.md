# Credits — Sources, Licenses, and What Was Taken

This project stands on the work of others. Every borrowed piece is listed here
with its origin, license, and what was adapted. The repo is a flat Git project:
the vendored clones' own `.git` directories were removed; their upstream
origins and licenses are recorded below. Local deltas against the vendored
upstreams are preserved as patch files in `docs/patches/`.

## Direct sources (code adapted)

### hawtmale-oss/nv-tdp-unlocker — GPL-2.0
- **Origin:** `repo/` (clean clone; upstream LICENSE = GPL-2.0). Windows
  TDP-Unlocker / VBIOS-editor suite (`nv_tdp_unlocker.py`,
  `ga102_silicon_tuner.py`, `nv_unlock_suite.py`, safety matrix/presets,
  `upstream_releases.json` release pinning).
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
  extensions, GUI bridge.

### ssprea/slimit (slimitd / slimit-gui / snvctl) — upstream license: see upstream repo
- **Origin:** `slimit-src/` (clone of `ssprea/slimit` @ tag 2.0.0; the clone
  ships no LICENSE file — license per the upstream repository). Avalonia GUI +
  gRPC daemon GPU manager (NVML-based), OC profiles, fan curves.
- **Taken/adapted (local enhancements, T12–T21):** full patch list as
  `docs/patches/slimit-2.0.0-local-changes.diff`. Highlights:
  - NEW `GpuSSharp/Libs/Nvapi/NvapiVoltRails.cs` — NVAPI VoltRails wrapper
    (6.25-mV snap, clamps, OCP guard, rail verify, readback).
  - NVVDD/MSVDD voltage knobs via NVAPI (NvmlGpu capability gating,
    StartupProfiles capability gate).
  - Tuner-knob bridge: proto `GpuApplyTunerKnobs`/`GpuGetTunerTelemetry`,
    daemon subprocess bridge to `ga102_tuner_linux.py` (path resolved via
    `SLIMIT_TUNER_SCRIPT` env / candidate paths — portable), 1 s telemetry
    cache, GUI knob rows + live readouts + startup sync from live values.
  - Fan: memory-temperature fan curves (curve points), fan reset, temp-source
    selector, fan-% readout.
  - GUI: opaque redesign, tab submenus (MSI Afterburner as style reference),
    expert mode, German labels, mem-clock reset via tuner bridge, XBAR ratio
    clamp fix, empty-numeric converter, responsive scaling.
- **What stays theirs:** daemon/GUI architecture, gRPC contracts shape,
  profile/OC machinery, build system.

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
  Linux) + NVML via slimit. License: NVIDIA driver/library terms. Used for
  tuner control IDs, voltage rails, telemetry.
- **ilya-zlobintsev/LACT — GPL-3.0** — verified Linux NVAPI interface IDs
  (`lact-daemon/src/server/gpu_controller/nvidia/nvapi.rs`) borrowed into the
  tuner for the IDs that differ from the Windows tuner (VOLT_RAILS control,
  CLK_PROP_RELS, CLK_MEASURE fallbacks). IDs only, no code.
- **MSI Afterburner (MSI)** — reference only, no code taken: UI style
  reference (slider+numeric pairs, tab layout) for the slimit-gui redesign.
- **CommunityToolkit.Mvvm — MIT** — MVVM toolkit (via slimit; RelayCommand
  naming behavior relevant to the GUI work).
- **.NET SDK / Avalonia / gRPC — MIT** — build + runtime (slimit daemon/GUI).
- **pkexec / Polkit — LGPL** — elevation for tuner setters (GUI prompt path).
- **Python 3 — PSF** — tuner/ports/test scripts; loader CLI runtime (≥3.11).
- **GNU make / git / dpkg-dkms / GRUB** — build + boot plumbing.

## What we added (ours)

- Linux ports: Stage-2 (`tdp-port/nv_tdp_unlocker_linux.py`), Stage-3
  (`tuner-port/ga102_tuner_linux.py` incl. MSVDD setter + undervolt path).
- slimit enhancements T12–T21 (see `docs/patches/`).
- Loader GRUB initrd fix (see `docs/patches/`).
- Payload workflow + 500 W payload (`payloads/`, example: MSI RTX 3090
  Suprim X, `ampere-relocated-v1`, 495 104 B).
- Packaging: portable `install.sh`, `.gitignore`, `LICENSE` (MIT +
  No-Claude clause), `CREDITS.md`, docs, stability test scripts
  (`tdp-port/testrun/api_load.py`, `bf16_stress.py`).

## Hardware/example data (not a requirement)

GPU-specific values in docs/reports (BDF `0000:01:00.0`, subsystem
`1462:3882`, VBIOS `94.02.42.00.F5`, payload SHA `c588daaa…`) are examples
from the reference board (RTX 3090 / GA102), detected at runtime otherwise.
See README "Referenz-Hardware (Beispiel)".
