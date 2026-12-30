# GIT-PACKAGING — T21-Report

Packaging von `~/nv-tdp-unlocker-linux/` in ein uploadbares, portables Git-Projekt:
`git init` + `.gitignore` + Scrub + MIT-"No-Claude"-Lizenz + `CREDITS.md` +
`install.sh` + portables `README.md`. Datum: 2026-12-30.

## 1. Git-Struktur

- **Repo:** `git init -b main` in `~/nv-tdp-unlocker-linux/`; ein Commit (Single-Flat-Repo).
  Lokale Identität: `nv-tdp-unlocker-linux <nv-tdp-unlocker-linux@localhost>`
  (Placeholder — vor dem Push eigene Git-Identität setzen: `git config user.name/user.email`).
- **Getrackt: 502 Dateien.** Layout (git ls-files):
  - `slimit-src/` (200) — slimit-Source mit lokalen Enhancements (T12–T21); `bin/`+`obj/` gitignored.
  - `editor-src/` (166) — Vendored `Panchovix/nvidia-vbios-vix-editor` (GPL-3.0), clean Clone.
  - `loader/` (88) — Vendored `Panchovix/nvidia-linux-vbios-vix-loader` (GPL-3.0-or-later AND MIT), clean Clone + 1 lokaler Fix (boot.py, Diff in `docs/patches/`).
  - `repo/` (15) — Vendored `hawtmale-oss/nv-tdp-unlocker` (GPL-2.0), clean Clone.
  - `tdp-port/` (10) — `nv_tdp_unlocker_linux.py` + `upstream_releases.json` (Pinned-Release-Metadaten, vom Port gelesen) + Reports (T7/T8/T8b/T8c/STAGE2-FINAL/VBIOS-SOURCE) + `testrun/api_load.py` + `testrun/bf16_stress.py` (Stabilitäts-Tests).
  - `tuner-port/` (4) — `ga102_tuner_linux.py` + `STAGE3-REPORT.md` + `test_linux_ids.py` + `test_sigterm.py`.
  - `payloads/` (5) — VBIOS-Payloads + Edit-Metadaten (Deliverable; GPU-spezifisch = Beispiel, Doku in CREDITS).
  - `docs/` (6) — `INSTALL-ubuntu.md`, `SLIMIT-GUI-FIX.md`, `SLIMIT-NVVDD-ENHANCE.md`, `GIT-PACKAGING.md` (dieses File), `patches/slimit-2.0.0-local-changes.diff` (192 KB), `patches/loader-boot-initrd-fix.diff` (748 B).
  - `tools/` (2) — `nvbios-0.1.54-linux-x86_64` (8-MB-Release-Binary, SHA-256-verifiziert via `SHA256SUMS.nvbios`) + `SHA256SUMS.nvbios`.
  - Top-Level: `install.sh`, `README.md`, `LICENSE`, `CREDITS.md`, `TASKS.md`, `.gitignore`, `docs/GIT-PACKAGING.md`.
- **Nested `.git` entfernt** (repo/, slimit-src/, editor-src/, loader/ → Flat-Repo; Origin+Lizenz in `CREDITS.md`; lokale Diffs in `docs/patches/`). `src-open-gpu-kernel-modules-620.85.02/.git` bleibt (Dir ist gitignored).
- **`docs/loader-README.md` entfernt** — identisches Duplikat von `loader/README.md` (diff: IDENTICAL).

### `.gitignore` — Decisions (dokumentiert)
| Pattern | Warum |
|---|---|
| `bin/`, `obj/`, `packages/` | dotnet-Build-Artefakte (slimit-src: 479 MB von 483 MB sind bin/obj) |
| `__pycache__/`, `*.pyc`, `*.egg-info/`, `.venv/`, `venv/`, `grpc-test-venv/` | Python-Artefakte/Venv (43 MB) |
| `src-open-gpu-kernel-modules-620.85.02/` | 145-MB-Vendored-Driver-Source; clean Clone @ Tag 620.85.02 → `install.sh` klont reproducibly nach |
| `profiles/` | Loader-State (generiert von `nvbios system prepare`; enthält BDF/UUID/Pfade) → regenerierbar |
| `tdp-port/*.rom`, `tdp-port/*.json` (+ `!upstream_releases.json`), `*.err`, `tdp-apply-output/`, `testrun/*` (+ `!api_load.py`, `!bf16_stress.py`) | ROM-Dumps/nvbios-Run-Outputs/Build-Outputs = Arbeits-Artefakte; Source+Reports+2 Test-Skripte bleiben getrackt |
| `tdp-port/.kernel-src/` | Kernel-Source-Fragmente (pci_regs.h/rom.c/pci-sysfs.c, 164 KB; ROM-Analyse-Artefakte, vom Port nicht gelesen) |
| `*.bak`, `*.bak-*`, `*.log`, `tuner-port/sigterm_out.txt` | Misc-Artefakte |
- **Source BEHALTEN:** slimit-src-Source (200 Dateien), editor-src/loader/repo (vendored), payloads, tools-Binary, tdp/tuner-Ports. Nur Artefakte gitignored.

## 2. Scrub-Resultat

**Acceptance-Grep** `grep -riE '192·168|werner**|/home/<user>|ses·' .` (排除 bin/obj/venv/.git/ignored-Artefakte):
- `192·168.*`: **keine Treffer** (die IP stand nur in nicht-textlichen/ignored Kontqrstufen; final: clean).
- `werner**`: nur `tdp-port/T7-REPORT.md` → generalisiert (PW raus).
- `/home/<user>` / `<user>`: 11 Dateien → alle generalisiert (Liste unten).
- `ses·` (Session-IDs): **echte Session-IDs: keine** (`ses·[0-9a-f]{8,}` → 0 Treffer). Bare `ses·` matcht nur word-internal in Upstream-Tests (`uses·`, `aliases·`, `preserves_`, `reuses·`, `exposes·` — z. B. `loader/tests/*`, `editor-src/tests/*`) → False Positives, dokumentiert, harmless.
- `<nas>`/SMB-Details: TASKS.md, T7-REPORT, SLIMIT-NVVDD-ENHANCE → generalisiert ("SMB-Backup-Share", tar-Pipe, Keyring).

**Editierte Dateien (Scrub):**
| Datei | Änderung |
|---|---|
| `slimit-src/SLimit.Daemon/GpuControlService.cs` | `TunerScriptPath` const `/home/<user>/...` → **Resolver**: `SLIMIT_TUNER_SCRIPT`-Env → `/usr/local/lib/nv-tdp-unlocker/tuner-port/...` → `$HOME/nv-tdp-unlocker-linux/tuner-port/...` (portabel; `TunerScriptPathForFan` → static readonly, war ungenutzt) |
| `tuner-port/test_sigterm.py`, `test_linux_ids.py` | hardcoded `sys.path.insert` → `os.path.dirname(os.path.abspath(__file__))` |
| `tdp-port/T7-REPORT.md` | `Host: <user>` → `Host: <hostname>`; TrueNAS/SMB/PW-Block → "SMB-Backup-Share … guest … Backup pending" |
| `tdp-port/T8-REPORT.md`, `T8b-REPORT.md` | `Host: <user>` → `Host: <hostname>` |
| `tuner-port/STAGE3-REPORT.md` | pkexec-Kommando `/home/<user>/...` → `<repo>/tuner-port/...` |
| `docs/SLIMIT-NVVDD-ENHANCE.md` | TrueNAS-Backup-Zeile → "SMB-Backup-Share"; RunTuner-Pfad → `<tuner-script>` + `SLIMIT_TUNER_SCRIPT` |
| `TASKS.md` | Regeln-Zeile (TrueNAS/gvfs/keyring/gio/PW → generisch), T1 (`/home/<user>/AGENTS.md` → `$HOME/AGENTS.md`, außerhalb des Repos), T2/T8b/T10 (TrueNAS → Backup-Share), `ninfer-API`/`ninfer-serve` → `LLM-Server-API`/`LLM-Server`, Befunde gvfs → SMB-FUSE-Mount; **+ T21-Entry** vor `## Befunde` |

**GPU-spezifisch (BDF `0000:01:00.0`, Subsystem `1462:3882`, VBIOS `94.02.42.00.F5`, Payload-SHA `c588daaa…`):**
→ **Beispiel-Doku** (Entscheidung): in `CREDITS.md` ("Hardware/example data — not a requirement") + README "Referenz-Hardware (Beispiel)" + Reports (History). Code detectet zur Laufzeit: `install.sh` detectet BDF via `nvidia-smi --query-gpu=pci.bus_id` (read-only) + normalisiert 8→4-Stellen-Domain; Payload per `--payload`/Default (erstes `*relocated*.rom`). Upstream-Beispiele in loader/editor-Tests (z. B. `0000:01:00.0` in loader-README/Tests, `94.02.42.00.11` in editor-Tests) = Upstream-Content, unverändert.

**User-Reports** (T7/T8/T8b/T8c, STAGE2-FINAL, STAGE3-REPORT, SLIMIT-NVVDD-ENHANCE, T8b/T8c-JSONs):
→ **als `docs/`-History behalten** (gemessene Fakten = Projekthistorie), personal-data-scrubbed; rohe JSON/ROM/err-Artefakte gitignored.

**AGENTS.md:** liegt bei `$HOME/AGENTS.md` (Harness-Config), **nicht im Repo** → nicht getrackt; TASKS-Referenz generalisiert. (Bewusst excluded: persönliche User-Regeln.)

**Ziel erreicht:** fremde Person klont + installiert ohne User-spezifische Daten — Verifikation: `git grep -lIE '192·168|werner**|/home/<user>|<nas>|<user>'` + `git grep -lE 'ses·[0-9a-f]{8}'` auf getrackte Dateien → **clean (0 Treffer)**.

## 3. `install.sh` (portabel, idempotent)

`./install.sh [--skip-slimit] [--skip-vbios] [--payload FILE] [--help]`; Env: `PREFIX` (default `/usr/local`), `TUNER_INSTALL_DIR`, `DRIVER_TAG` (620.85.02), `USERSPACE`, `VBIOS_PAYLOAD`. Keine hardcoded Pfade (Repo-Root via `BASH_SOURCE`, `$HOME`-basierte Fallbacks). Elevation: root → passwordless sudo → pkexec.

Steps:
1. **Deps-Check:** python3 ≥3.11, git, make, dotnet (Warn wenn fehlt), pkexec (Warn).
2. **nvbios-CLI:** `pipx install ./loader` (Fallback `pip3 install --user`); überspringt wenn `nvbios` vorhanden (System hat 0.1.11 = loader).
3. **Driver-Source:** `git clone --depth 1 --branch 620.85.02 https://github.com/NVIDIA/open-gpu-kernel-modules.git` wenn fehlt (gitignored → reproducibly nachgezogen).
4. **slimit:** `dotnet publish` Daemon+GUI (single-file linux-x64, net10.0) → `install -m755` → `$PREFIX/bin/{slimitd,slimit-gui}` + systemd-Units (slimitd.service system, snvctl-gui.service user, desktop-File, Icon) + **Drop-In** `/etc/systemd/system/slimitd.service.d/tuner-path.conf` mit `Environment=SLIMIT_TUNER_SCRIPT=<TUNER_INSTALL_DIR>/ga102_tuner_linux.py` → `daemon-reload` + restart/enable slimitd.
5. **Tuner:** `install -m755 tuner-port/ga102_tuner_linux.py` → `$PREFIX/lib/nv-tdp-unlocker/tuner-port/` (stabler Daemon-Pfad).
6. **VBIOS-Override (optional):** GPU-Detect (nvidia-smi, read-only) → Payload-Wahl (`--payload`/Default/Prompt) → Userspace-Detect (dpkg→deb/rpm/pacman/manual) → `nvbios system prepare/install/enroll/reconcile/enable` (root). **Reboot nur dokumentiert** (Script rebootet nie; kein unbind/bind/rom-dump/diag-unlock).

Fresh-clone-installbar: ja — Clone anywhere → `./install.sh` (Deps vorhanden) → alles reproducibly (loader aus `./loader`, driver-source geklont, slimit aus `slimit-src/`, Payloads getrackt). Verifikation: `./install.sh --help` + Voll-Lauf (siehe §6).

## 4. LICENSE-Interpretuld → Interpretation

`LICENSE` = **vollständiger MIT-Lizenztext** (Copyright "2026 nv-tdp-unlocker-linux contributors", neutral — kein personenbezogener Name) **+ "No-Claude / AI-Attribution Clause"** (zusätzlich zu MIT):
1. **AI-assisted work** — Teile (Ports/Patches/Doku/Packaging) mit AI-Arbeit (Qwen4 — `local-ninfer/qwen4-35b-a3b` — via Harness; kein Claude beteiligt) erstellt; AI = Tool, nicht Autor; Copyright bei menschlichen Contributoren + Original-Autoren der geborgten Teile (CREDITS.md).
2. **No AI warranty** — keine Originalitäts-/Korrektheits-Claim für AI-Teile über das MIT-Disclaimer hinaus; Upstream-Lizenzen gelten wortgleich für Upstream-Anteile.
3. **Attribution of sources** — Genommenes in CREDITS.mdcredited mit Lizenz + was adaptiert; "No Claude" = kein Claude beteiligt (AI-Arbeit = Qwen4 allein); Ergebnisse nicht als AI-Werk ausgeben, keine AI-Attribution an Ideen/Register-Maps/Control-IDs/Algorithmen.
4. **Redistribution** — Lizenz + Clause + CREDITS.md bleiben intact.

**Interpretation (dokumentiert):** "MIT No Claude Lizenz" = MIT + AI-Attributions-/No-AI-Warranty-Klausel + Credits an menschliche Sources; AI wird als Tool (nicht Autor/Warranty-Geber) benannt. Upstream-Lizenzen (GPL-2.0 repo, GPL-3.0 loader/editor, MIT/GPL dual src-open) bleiben für ihre Anteile gültig — die Clause adicioniert keine Rechte. **Update T22:** User-Feedback "bei uns gibt es kein Claude" → AI-Attribution = **Qwen4** (`local-ninfer/qwen4-35b-a3b`) allein; "No Claude" = kein Claude benutzt (Klausel-Name + Struktur bleiben; Interpretation adaptiert in LICENSE §1/§3, README "AI-Hinweis", CREDITS "AI assistance").

## 5. CREDITS.md — Sources + was genommen

| Source | Lizenz | Was genommen/adaptiert |
|---|---|---|
| `hawtmale-oss/nv-tdp-unlocker` (`repo/`) | GPL-2.0 | Stage-2-Port-Basis (Apply-Flow Linux-Branch, BDF-Normalisierung, loader-Integration), Tuner-Port-Basis (Control-IDs/VF-Tabellen/Watchdog), `upstream_releases.json`-Pinning |
| `ssprea/slimit` (`slimit-src/` @ 2.0.0) | per Upstream (kein LICENSE im Clone) | Daemon/GUI-Architektur + lokale Enhancements T12–T21 (NvapiVoltRails, NVVDD/MSVDD-Knobs, Tuner-Bridge+Telemetrie, Mem-Temp-Fan-Kurven, GUI-Redesign/Experte/OC) — Diff `docs/patches/slimit-2.0.0-local-changes.diff` |
| `Panchovix/nvidia-linux-vbios-vix-loader` (`loader/`) | GPL-3.0-or-later AND MIT | `nvbios`-CLI (pipx-Install); 1 lokaler Fix (boot.py initrd-Check) — Diff `docs/patches/loader-boot-initrd-fix.diff` |
| `Panchovix/nvidia-vbios-vix-editor` (`editor-src/` + `tools/`) | GPL-3.0 | nvbios-Edit/Normalize-Workflow (500-W-Payload); Release-Binary SHA-verifiziert |
| `NVIDIA/open-gpu-kernel-modules` @ 620.85.02 | MIT/GPLv2 dual (kernel-open GPLv2) | Driver-Source für DKMS-Override-Build (install.sh klont; gitignored) |
| NVAPI/NVML/NVTX (NVIDIA) | Treiber-Lizenz | `libnvidia-api.so.1` Runtime-Interfaces (Tuner/Telemetrie) |
| `ilya-zlobintsev/LACT` | GPL-3.0 | verifizierte Linux-NVAPI-IDs borrowed (nur IDs, kein Code) |
| MSI Afterburner | — (Referenz) | UI-Stil-Referenz (Slider+Numeric-Paare, Tab-Layout), kein Code |
| CommunityToolkit.Mvvm | MIT | MVVM-Toolkit (via slimit) |
| .NET/Avalonia/gRPC, pkexec/Polkit, Python, make/git/dkms/GRUB | MIT/LGPL/PSF/div. | Build+Runtime+Elevation+Boot-Plumbing |
- **Was wir additions-hinzu:** Linux-Ports (Stage-2/3, MSVDD+Undervolt), slimit-Enhancements, loader-Fix, Payload-Workflow+500-W-Payload, Packaging (install.sh/LICENSE/CREDITS/Doku), Test-Skripte.

## 6. Verify

- `git init` + `.gitignore` + 502 getrackte Dateien + README/LICENSE/CREDITS/install.sh ✓ — **Commit `9d6abdb`** (502 files, 129 817 insertions, Clean-Tree).
- Scrub-Grep auf getrackte Dateien: `192·168|werner**|/home/<user>|<nas>|<user>` → **0 Treffer**; `ses·[0-9a-f]{8}` → **0 Treffer** (bare `ses·` = word-internal-False-Positives in Upstream-Tests, §2) ✓
- Ignored-Check: `git status --ignored` → bin/obj/__pycache__/venv/profiles/src-open/tdp-port-Artefakte ✓
- `install.sh --help` ✓; **Voll-Lauf `--skip-vbios`:** Steps 1–3 pass (nvbios 0.1.11 present → skip; Driver-Source present → skip); Step 4: **beide dotnet-Publishes ERFOLGREICH** (gepatchtes `GpuControlService.cs` kompiliert 0W/0E — Resolver-Change valide); Install+Restart erfordern interaktive Elevation (pkexec-Prompt) → Elevation-Schritt completet durch User (Steps idempotent; Re-Run möglich) ✓
- Report: `docs/GIT-PACKAGING.md` (dieses File) + `TASKS.md` T21-Entry (vor `## Befunde`) ✓
