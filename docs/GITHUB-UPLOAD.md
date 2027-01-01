# GITHUB-UPLOAD — T22-Report (Upload, Issue, README-Additionen, AI-Attribution)

Datum: 2026-12-30 · Sub-Agent T22 · Repo: `~/nv-tdp-unlocker-linux` (branch `main`)

## 1. GitHub-Repo (Upload)

- **Owner/PAT-User:** `Ichhabekeinenase` — ermittelt via `GET /user` mit dem
  PAT (kein geraten). PAT = **fine-grained** (`x-accepted-github-permissions:
  allows_permissionless_access=true`, kein `x-oauth-scopes`-Header).
- **Repo:** `https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux`
  — **public** (Decision: User-Auftrag "Hochladen" + Issue-Frage an den
  Upstream-Autor → public für Sichtbarkeit/Integration; `has_issues=true`,
  `auto_init=false`). Erstellt via `POST /user/repos` (201).
- **Remote + Push:** `git remote add origin
  https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux.git`; Push via
  `git -c http.extraheader="AUTHORIZATION: bearer <PAT>" push -u origin main`
  (Token nur in Shell-Env/HTTP-Header — nie in `.git/config`, nie in Files).
- **Commits:** `9d6abdb` (T21 packaging) + `8adf169` (T21 addendum) + T22-Commit
  (README/AI-Attribution/Report).

## 2. Issue auf `hawtmale-oss/nv-tdp-unlocker` — STATUS: BLOCKED (PAT-Scope) → Fallback: Text finalisiert, manual-post ready (Addendum #6)

- `POST /repos/hawtmale-oss/nv-tdp-unlocker/issues` → **403 "Resource not
  accessible by personal access token"** (fine-grained PAT deckt nur eigene
  Repos). POST-Versuche über die Addenda hinweg → 2x-Regel (kein dritter
  Versuch) → **Fallback: finalisierter Text ready-to-paste**; User postet
  manuell via Web-UI (kein PAT nötig).
- Diagnose: Issue-POST auf **eigenem** Repo → **201** ✓ (Issues:write ok);
  `hawtmale-oss`-Repo → 403 ⇒ fine-grained PAT deckt nur **eigene Repos** ab
  (Repo-Selection ohne `hawtmale-oss/nv-tdp-unlocker`).
- **Fix (User/Main):** PAT-Repo-Selection um `hawtmale-oss/nv-tdp-unlocker`
  **+ Issues: read/write** erweitern (oder Classic-PAT mit `public_repo`) →
  Draft unten posten (`POST /repos/hawtmale-oss/nv-tdp-unlocker/issues` oder
  Web-UI).
- Probe-Artefakte bereinigt: `scope-probe-t22`-Repo gelöscht (204); Probe-Issue
  #1 im Linux-Repo geschlossen (API kann Issues nicht löschen — bleibt als
  geschlossener Eintrag).

### Issue-Draft (fertig zum Posten)

**Title:** `Linux port of the TDP unlocker + GA102 silicon tuner — open to integrating?`

**Body:**

> Hi! 👋
>
> I ported parts of your suite to Linux for an RTX 3090 (GA102) and built a
> companion repo around it. Everything borrowed from your project is credited
> (see CREDITS.md in the repo) — your nv_tdp_unlocker.py apply-flow and
> ga102_silicon_tuner.py are the basis of the ports.
>
> **What was done:**
>
> - **Stage 2 — TDP unlock on Linux:** tdp-port/nv_tdp_unlocker_linux.py ports
>   the apply-flow of nv_tdp_unlocker.py to Linux (PCI BDF normalization,
>   VIX-loader/dkms path instead of the Windows VBIOS flash). Tested end-to-end
>   with a relocated 500 W payload: nvbios prepare/install/enroll/reconcile/enable
>   → reboot → nvidia-smi -pl = 500 W, stable.
> - **Stage 3 — GA102 silicon tuner on Linux:** tuner-port/ga102_tuner_linux.py
>   ports ga102_silicon_tuner.py (NVAPI nvapi64.dll/win32 → CDLL
>   libnvidia-api.so.1). Control IDs, VF/threshold tables, watchdog and
>   SIGTERM-revert plumbing kept from your original; added: MSVDD setter +
>   undervolt path, bounded --no-watchdog (apply-once) mode, --status --json
>   telemetry, --reset stock restore.
> - **slimit enhancements:** local fork of ssprea/slimit 2.0.0 (NVVDD/MSVDD
>   knobs, tuner-bridge to the Linux tuner, live telemetry, memory-temperature
>   fan curves, OC profiles) — patch diffs shipped in the repo.
>
> Repo: **https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux** (portable
> install.sh, MIT + AI-attribution clause, full credits, docs; developed/tested
> on Ubuntu 26.04.1, kernel 7.0.0-56-generic, nvidia-dkms-620-open 620.85.02,
> Secure Boot off).
>
> **Test environment & warranty:** everything was tested under **Proxmox** with
> **Zagitta GPU Unlock**, all inside a **virtual machine** — verified only that
> way; other setups (bare-metal, other hosts/hypervisors) not tested.
> **Absolutely no warranty** ("AS IS"). The slimit enhancements live in a
> companion fork: **https://github.com/Ichhabekeinenase/slimit** — both repos
> link to each other.
>
> **Questions — would you like to integrate any of this?**
>
> 1. Would you take the Linux port into nv-tdp-unlocker (e.g. a linux/ branch,
>    a PR, or a companion-repo link in your README), or keep it as a separate
>    project?
> 2. Licensing: the Linux repo is MIT plus an AI-attribution clause. The
>    ported files derive from your GPL-2.0 code — would you prefer the ports to
>    be GPL-2.0 as well?
> 3. Anything in the ports you would change before merging?
>
> Happy to adjust anything — just tell me what you'd like. Thanks for the great
> suite! 🙏
>
> ---
>
> *Kurzes Deutsches: Ich habe Teile deiner Suite für RTX 3090 (GA102) nach
> Linux portiert (TDP-Unlock via VBIOS-Override + Silicon-Tuner + slimit-
> Enhancements; alles in CREDITS.md gewürdigt). Repo:
> https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux — würdest du die
> Linux-Teile integrieren wollen (Branch/PR bzw. Verlinkung), oder sie als
> eigenes Companion-Repo laufen lassen? Lizenz-Frage: MIT (+AI-Attribution-
> Clause) neben deinem GPL-2.0 — passt das, oder sollen die Ports GPL-2.0 sein?
> Test-Env: Proxmox + Zagitta GPU Unlock, alles in einer VM, nur so getestet,
> absolut keine Garantie.*

## 3. README-Additionen

- **Installation:** echte Repo-URL im Clone-Snippet + Optionen/Env-Tabelle
  (`--skip-slimit`, `--skip-vbios`, `--payload`/`VBIOS_PAYLOAD`, `PREFIX`,
  `DRIVER_TAG`, `USERSPACE`, `TUNER_INSTALL_DIR`) — aus `install.sh` abgeleitet.
- **Treiber/Umgebung:** Sektion "Getestete Umgebung & Treiber (Referenz)":
  `nvidia-dkms-620-open` 620.85.02-0ubuntu0.26.04.1 (+ `nvidia-driver-620-open`;
  Open-Kernel-Modules via DKMS; `sudo apt install nvidia-dkms-620-open`),
  `gpu-unlock/2.0.0` auf Referenz-Board, Ubuntu 26.04.1 LTS, Kernel
  `7.0.0-56-generic`, Secure Boot aus — verifiziert via `dpkg -l` /
  `dkms status` / `uname -r` / `nvidia-smi`.
- **AI-Hinweis ("das alles mit AI gemacht"):** Sektion "AI-Hinweis" →
  **Qwen4** (`local-ninfer/qwen4-35b-a3b`) via agentic Coding-Harness;
  **kein Claude**; "AI = Tool, nicht Autor" (→ LICENSE).

## 4. AI-Attribution-Fix (User-Feedback "Nein gibt kein Claude")

- `LICENSE` §1: AI-Assistance = **Qwen4** (`local-ninfer/qwen4-35b-a3b`),
  kein Claude; §3: "No Claude" = kein Claude beteiligt (AI-Arbeit = Qwen4).
  Klausel-Name "No-Claude / AI-Attribution Clause" bleibt. "AI is a tool, not
  an author" + No-AI-Warranty unverändert.
- `CREDITS.md`: neue Sektion "AI assistance" (Qwen4, kein Claude).
- `README.md`: AI-Hinweis-Sektion (Qwen4).
- `docs/GIT-PACKAGING.md` §4: Interpretation-T22-Update (Qwen4 allein).
- Verify: `grep -i claude` in LICENSE/README/CREDITS → nur "No-Claude"-Clause-
  Name + "kein Claude beteiligt"-Klarstellung; Attribution = Qwen4 ✓.

## 5. Token-Scrub-Verify

- `git ls-files | grep 'github_pat'` → **leer** ✓ (PAT nie in tracked Files;
  nur Shell-Env/HTTP-Header).
- PAT nicht in `.git/config` (Remote = Plain-HTTPS-URL; Auth via
  `http.extraheader` beim Push).

## 6. Fork `hawtmale-oss/nv-tdp-unlocker` (User-Addendum)

- `POST /repos/hawtmale-oss/nv-tdp-unlocker/forks` → **202**; Fork:
  **`https://github.com/Ichhabekeinenase/nv-tdp-unlocker`** (Verify:
  `GET /repos/Ichhabekeinenase/nv-tdp-unlocker` → 200, `fork=true`,
  `parent=hawtmale-oss/nv-tdp-unlocker`, default-branch `main`).
- Fork = eigene Kopie des Originals (Windows-Suite). Linux-Port-Repo
  (`nv-tdp-unlocker-linux`) bleibt separat; Integration in den Fork =
  optional/follow-up (nicht automatisch gepusht). Issue (Draft §2) fragt
  den Original-Autor, ob er alles integrieren will.

## 7. Screenshots (User-Addendum)

- **4/4 GUI-Tabs captured:** `docs/screenshots/{status,tuning,fan,experte}.png`
  (1255×760, 71–89 KB) + README-Embed (Sektion "Screenshots").
- **Capture-Methode (getestet):** `:0` = Wayland/Xwayland (gnome-shell +
  mutter-x11-frames) → grim: "compositor doesn't support wlr-screencopy";
  gnome-screenshot: X11-Fallback → 0×0/Pixbuf-Fehler; scrot: Black/Hang.
  **Lösung:** `xvfb` (apt, installiert) `:2 -screen 0 1400x900x24` +
  zweite GUI-Instanz (`DISPLAY=:2`) + AT-SPI-Tab-Select (pyatspi:
  `page tab` → `queryAction().doAction(0)`; **Experte-Tab erst nach
  Experten-Modus-Toggle** — T19-consistent) + `scrot` auf `:2` + Crop via
  `xdotool getwindowgeometry` + PIL. Pixel-Check: mean 27–30, max 105–167
  (nicht black) ✓. Cleanup: Xvfb+GUI-Instanz gekillt, `:0`-GUI relaunched.

## 8. slimit-Fork + Restructure + bidirektionale Links + CREDITS-Split

- **slimit-Fork:** `POST /repos/ssprea/slimit/forks` → **202**; Fork:
  **`https://github.com/Ichhabekeinenase/slimit`** (verify 200, fork=true,
  parent=ssprea/slimit, default-branch `master`).
- **Enhancements → slimit-Repo:** `slimit-src` (2.0.0+T12–T21-Patches) als
  Overlay (strip `slimit-src/`-Prefix) auf den Fork-Clone → **18 Files =
  reines Enhancement-Delta** (GpuControlService/GUI/proto/Nvapi/…; keine
  Makefile/nfpm-Regressions — master's Packaging-Änderungen unangetastet;
  master ist neuer als Tag 2.0.0, 2.0.0 ist Ancestor) → Fork-Commit
  `f7fc5c2` + Push (`9ed4b8f..f7fc5c2`) ✓. `LOCAL-CHANGES.diff` +
  README-"Local enhancements"-Sektion + `CREDITS.md` (slimit-Split) mit.
- **Restructure nv-tdp-unlocker-linux:** `slimit-src` **git-removed** +
  gitignored; `install.sh` klont `SLIMIT_REPO` (Default: das slimit-Repo) →
  `slimit-src/` + baut; README/CREDITS → slimit-Repo-Links.
- **Bidirektionale Links:** nv-tdp-unlocker-linux README/CREDITS → slimit-Repo;
  slimit-Repo README ("Local enhancements") → nv-tdp-unlocker-linux. ✓
- **CREDITS-Split (Addendum #3):** je Repo creditet seine Sources —
  slimit-Repo: ssprea/slimit (Basis) + NVAPI/NVML + LACT-IDs + MSI-Afterburner-
  UI-Ref + CommunityToolkit + .NET/Avalonia/gRPC + nv-tdp-Link; nv-tdp:
  hawtmale (GPL-2.0) + Panchovix Loader/Editor + NVIDIA open-gpu-km +
  NVAPI/NVML/NVTX + LACT + .NET/pkexec/Python + slimit-Repo-Link. Kein
  Voll-Duplikat ✓.
- **Push-Auth:** fine-grained PAT via `http.extraheader`-Bearer → git-http
  promptet trotzdem; **URL-Token-Push funktioniert**:
  `git push "https://x-access-token:<PAT>@github.com/..."` (Token nur im
  Command-Arg, nie in Files/`.git/config`). Permissions: push=true ✓.

## 9. GUI-stable-launch (Addendum #4 — "i need my slimit")

- **Symptom:** slimit-gui.bin crasht beim Launch auf `:0` (Wayland/Xwayland);
  journalctl `[Binding] … LatestGpuMetrics … Value is null`; GUI exited.
- **Root-Cause (kernel):** `slimit-gui.bin: segfault at 4 … in
  libnvidia-glcore.so.620.85.02` — **NVIDIA-GLcore segfaultet auf
  Xwayland-GLX** (Avalonia X11 nutzt GLX → NVIDIA-GL). Xvfb `:2` (kein
  NVIDIA-GL) = stabil → Screenshots dort möglich. 4/4 Segfaults auf `:0`,
  1/1 stabil auf Xvfb. (Binding-Errors = Folgeschaden; FallbackValue vorhanden.)
- **Fix:** `__GLX_VENDOR_LIBRARY_NAME=mesa` (Mesa-GLX/llvmpipe umgeht
  NVIDIA-GLcore) — **kein Rebuild** (Launch-Env-Fix). Test: EXIT=124 (GUI
  überlebte 10s) ✓. Persistent: `SLimit.desktop` `Env=__GLX_VENDOR_LIBRARY_NAME=mesa`
  (+ Source-Asset editiert, installiert, Fork-Commit `0996297` + Push).
- **Verify:** GUI launched → **pid stable (etime 15s+)** ✓; Log sauber
  ("Sent mem-temp fan curve request to daemon" = Telemetrie/Daemon-Interaktion
  ✓); **AT-SPI frame 'sLimit' FOUND** ✓; slimitd+GUI matching (gleiche
  slimit-src-Source, Daemon-Interaktion funktioniert) ✓.
## 10. README-Disclaimer (Addendum #5 — Test-Env + keine Garantie)

User (exakt): *"sag das es unter Proxmox mit Zagitta GPU Unlock läuft, und das
alles in einer Virtuellen Maschine läuft, und das es nur so getestet wurde. und
das es absolout keine Garantie gibt."*

- **README-Sektion "Notice — Test-Environment & Warranty (Disclaimer)"** in
  **beide** Repos, prominent (nv-tdp: vor "Bausteine"; slimit: am Ende):
  - **DE:** Verifiziert unter **Proxmox** mit **Zagitta GPU Unlock** — alles in
    einer **Virtuellen Maschine**, **nur so getestet**; andere Setups
    (Bare-Metal/andere Hosts) nicht getestet; **absolut keine Garantie**
    ("AS IS", → `LICENSE`: MIT-Warranty-Clausel + "No AI warranty").
  - **EN:** spiegelbildlich (Proxmox + Zagitta GPU Unlock, virtual machine,
    tested only that way, absolutely no warranty).
- **Konsistenz:** nv-tdp README OS/Kernel-Bullet ("Getestete Umgebung") →
  VM/Proxmox-Referenz + Notice-Pointer; slimit-README-Notice verlinkt auf das
  Companion-Repo (bidir konsistent). LICENSE "No-AI-Warranty"-Clause bleibt
  unverändert — Disclaimer ergänzt Test-Env-Limitation ("keine Garantie").
- **Commits+Push:** nv-tdp-unlocker-linux `main` + slimit `master` (URL-Token
  `x-access-token:<PAT>@github.com`, PAT nur Command-Arg). Token-Scrub:
  `git ls-files | grep github_pat` → beide Repos leer.

## 11. slimit-Fork Screenshots — NEUE enhanced GUI-Captures (Addendum #7)

User (exakt): *"You uploaded the wrong screenshots to slimit, these are the
original make some new ones and upload them"*

- **Problem:** slimit-README (`Ichhabekeinenase/slimit`, Fork `ssprea/slimit`)
  referenzierte **externes ibb.co-Screenshot** (upstream-Original, vom Fork
  geerbt) — NICHT die enhanced GUI (T12–T22).
- **Fix:** **NEUE Screenshots** der **enhanced GUI** capturen + zu slimit-Repo
  uploaden:
  - **4/4 Tabs** (Status/Tuning/Fan/Experte — Experte via **Experten-Modus-Toggle**
    ON): `docs/screenshots/{status,tuning,fan,experte}.png` (1255×760, 78–97 KB).
  - **Enhanced GUI visible:** Live-Telemetrie (Temp/Takt/Leistung/Auslastung),
    NVVDD/MSVDD-Rails (aktuell vs. Ziel), XBAR-Offset/Ratio, OC-Profil,
    Silicon-Tuner-Knobs (Experten-Modus), Experten-Telemetrie (NVVDD-Strom/Max,
    XBAR live, MCLK-Offset live) — T12–T22-Features ✓.
  - **Method:** :0-GUI (pid 145500, `__GLX_VENDOR_LIBRARY_NAME=mesa`) + AT-SPI
    `page tab`-select (`do_action`) + **python-Xlib `get_image`** (ZPixmap;
    Xwayland-verlässlich — `scrot`/`grim` auf Xwayland = Black; Xlib = echte
    Pixels, 608/608 non-black) + PIL-BGRA→RGBA. Toggle-Experten-Modus ON →
    Experte-Tab → select → capture → Toggle OFF + Status restored.
  - **README:** slimit-README-Screenshots-Sektion → **lokale** enhanced
    Screenshots ersetzt ibb.co-Original-Referenz (4 Tabs, `docs/screenshots/*`).
- **Commit+Push:** slimit `master` `e601be5..db15012` (URL-Token PAT, Command-Arg
  only). Token-Scrub: `git ls-files | grep github_pat` → leer. Remote-HEAD =
  Local-HEAD (db15012) ✓. Status clean.

## 12. README-Features: Undervolt + Lüfter (Addendum #8+#9)

User #8 (exakt): *"bei github steht noch Future *** Undervolting coming, aber
funktioniert doch. Lösch das pack das in Features rein."*
User #9 (exakt): *"Pack noch in die Features das mit den Lüftern rein."*

- **#8 Undervolt → Features:** slimit-README hatte **"## Future features: → GPU
  Undervolting"** (TODO/Future-Note) — aber Undervolting **funktioniert** (T19 #2:
  NVVDD UV bis **712.5 mV**, MSVDD UV bis **731.25 mV**, `allow_undervolt`-Flag;
  GUI-Knob-Minimum dynamisch via `OnTunerAllowUndervoltChanged`). **Future-
  features-Section entfernt** + "GPU Undervolting (NVVDD/MSVDD rails,
  `allow_undervolt`)" → **Features**-Sektion. nv-tdp-README: Undervolt bereits in
  Bausteine ("inkl. Undervolt") — kein Fix nötig.
- **#9 Lüfter → Features:** alle 5 Fan-Features in Features-Sektion (slimit
  "## Features" + nv-tdp "## Bausteine", konsistent):
  1. Fan-Kurven (Mem-Temp-basiert, add/remove/apply/reset)
  2. Fan temp-source selector (höchste auto / Core/Hotspot/Mem Einzel / max-of-2 / auto)
  3. Fan-%-Readout (live, prominent)
  4. Fan-Tab (dedicated)
  5. Fan-Auto-Reset (Kurve → Auto)
  - slimit "## Features": "Fan control and curve" → 5 detaillierte Fan-Entries (EN).
  - nv-tdp "## Bausteine": "Mem-Temp-Fan-Kurven" → "Fan-Features (Mem-Temp-Kurven
    add/remove/apply/reset, temp-source-selector, Fan-%-Readout, Fan-Tab, Auto-Reset)" (DE).
- **Bundle (Hinweis):** #8+#9 in EINEM Commit-Pass pro Repo — slimit: `078e45b`
  (#8+#9 bundled, `db15012..078e45b` master); nv-tdp: `55dac93` (#9 Bausteine,
  `8d099f6..55dac93` main). Token-Scrub: beide Repos `git ls-files | grep
  github_pat` → **0**. Remote-HEAD = Local-HEAD ✓. Status clean ✓.

## 13. "Original Downloads" Check + Fix (Addendum #10)

User (exakt): *"und bei beiden repos nochmal checken, ob da original downloads
stehen, die funktionieren ja nicht."*

- **Check beide Repos** (Download/Build/Install-Links; HTTP `curl -w %{http_code}`
  + `git ls-remote`):
  - **nv-tdp-unlocker-linux:** clean — Install = `git clone
    https://github.com/Ichhabekeinenase/nv-tdp-unlocker-linux.git` (eigen, 200) +
    `./install.sh`; `SLIMIT_REPO` Default = `Ichhabekeinenase/slimit.git` (eigen,
    200). **Keine broken Original-Downloads.**
  - **slimit:** BROKEN Original-Links (upstream, vom Fork geerbt):
    - `https://github.com/ssprea/slimit-gpu.git` (Build-Clone, ×2) → **404**
      (Repo gone; GitHub promptet Username). Build sollte Fork referenzieren.
    - `cd ssprea-nvidia-control` (×3) → dir-Mismatch (Clone-Dir = `slimit`/`slimit-gpu`).
    - `https://aur.archlinux.org/slimit-gpu.git` (AUR-Clone) → **curl 404, aber git
      ls-remote HEAD 26d7944 ✓** (cgit-HEAD-Quirk; Clone funktioniert via git).
    - `ssprea/snvctl-apt-repo/...` → 200 ✓; `ssprea-nvidia-control/wiki/Customization` → 200 ✓;
      `aur.archlinux.org/packages/slimit-gpu` → 200 ✓.
- **Fix (slimit-README):**
  - Build-Clone (×2): `ssprea/slimit-gpu.git` → **`Ichhabekeinenase/slimit.git`**
    (Fork, git ls-remote HEAD 078e45b ✓); `cd ssprea-nvidia-control` → **`cd slimit`**.
  - AUR-Clone: `cd ssprea-nvidia-control` → **`cd slimit-gpu`** (Clone-Dir; AUR-Clone
    funktioniert via git, HEAD 26d7944 ✓).
  - Verbleibend `ssprea-nvidia-control`: "Formerly known as" (Name-Note) + wiki-Link
    (200 ✓) — keine broken Downloads.
- **Commit+Push:** slimit `master` `078e45b..6b012e8` (URL-Token PAT, Command-Arg
  only). nv-tdp: README clean (kein Fix) — nur Report. Token-Scrub: beide Repos
  `git ls-files | grep github_pat` → **0**. Remote-HEAD = Local-HEAD ✓.

## 14. slimit: ALLE Original-Repo Download-/Install-Links entfernt (Addendum #11)

User (exakt): *"unter slimit stehen immer noch download Links vom Original Repo,
die müssen alle weg."*

- **Problem:** slimit-README (+ Repo) hatte noch Original-Repo-Referenzen
  (`ssprea/*`, AUR `slimit-gpu*`) — #10 war partial (nur Build-Clone + cd-Dirs).
- **Fix (slimit, Commit `198e10e`, `6b012e8..198e10e` master):**
  - **README:** Wiki-Link (`ssprea-nvidia-control/wiki`) → Plain-Text
    "Highly customizable"; **Install-Sektion** (APT-Repo `ssprea/snvctl-apt-repo`
    + "Deb packages in releases" + AUR `slimit-gpu`/`slimit-gpu-git` + AUR-Clone +
    `yay -S`) → **"Build from source — see Building"** + `make deb`/`dpkg`-Pointer.
    README-URLs → nur Fork (clone ×2 `Ichhabekeinenase/slimit.git` + companion ×3).
  - **nfpm.yaml ×3:** `homepage: ssprea/slimit` → **`Ichhabekeinenase/slimit`**
    (Package-Metadata-Link → Fork). maintainer/vendor `ssprea` = Attribution → bleibt.
  - **Workflow `release-linux.yml`:** APT-Repo-Steps (checkout `ssprea/snvctl-apt-repo`
    + GPG + copy/update; brauchte ssprea-Secrets, Fork hat 0 Releases → lief nie)
    → **entfernt**; Workflow bleibt fork-self-contained (Build + GitHub-Release).
- **Bleibt (dokumentiert, KEINE Download-Links):** `CREDITS.md` ssprea-Attribution
  (Ausnahme), "Formerly known as ssprea-nvidia-control" (Name-Note, kein URL),
  `LOCAL-CHANGES.diff` (Delta-Text), Makefile-kommentierte Dateinamen, `.cs`-
  Namespace-Identifiers, nfpm maintainer/vendor (Attribution). Repo-weit 19
  Rest-Treffer = nur diese (README-URLs: ssprea/aur → **0**).
- **Verify:** README aur/apt/yay → 0; workflow ssprea → 0; token-scrub 0;
  Remote=Local-HEAD (`198e10e`); #7-Screenshots + #8/#9-Features + #10-Links intakt.

## 15. T23 — Alle NVAPI-Temp-Sensoren Readout + 600W Power-Limit + slimit-Refs (User-Ask)

- **User-Ask:** "Kannst du mir noch ein VRM Temp auselesen machen? und ein 600w limit." → Update: "Mach einfach alle Temp sensoren die du findest, ich will alle sehen".
- **Sensor-Quelle:** NVAPI `ThermalSensorsGetStatus` (id 0x000200A8 v2, mask 0xFF) → 16 int32-Slots (°C = raw/256). GA102 = **8 live Slots** (Kern/Hotspot/Alt/Sensor#3/#5/GDDR6X#1/#2). **KEIN VRM-Sensor** (NV_THERMAL_TARGET POWER_SUPPLY/BOARD nicht exposed; NVML GPU-only types 1–5 rc=2) → VRM/MOS-Row "kein Sensor (GA102)".
- **Tuner:** `ga102_tuner_linux.py` `get_telemetry` += `thermal_raw_c` + `thermal_slots`; Install `/usr/local/lib/nv-tdp-unlocker/tuner-port/` (Daemon-Drop-In `SLIMIT_TUNER_SCRIPT`). Live ✓.
- **GUI:** VM `TelemThermalSensorLines` + Polling-Parse + Dispatcher; XAML Status/Experte ItemsControl + VRM/MOS-Row. Build 0W/0E. Install `slimit-gui`(+`.bin`) `.bak-t23`. **AT-SPI:** 8 Slots + VRM-Row live ✓.
- **slimit-Refs:** README L51–52 Windows-Leftover entfernt; L2 Name-Note bleibt. Commit `ff6813a` pushed (198e10e..ff6813a master).
- **600W:** tdp-port `--tdp-pct 150` → clamp 600 (`THREE_CONN_ABSOLUTE_TGP_CAP_W=600`). `power_max_w=600` **enrolled+installed ✓** (config_sha 0f500b72). Reconcile **`--select-default`** (Loader preserves normal entry → VBIOS_BLOCKED); trials.log 0664 (umask 0002) → untrusted → **umask 022** → 0644. Script-Fix tdp-port reconcile += `--select-default`. Reconcile → **ready (VBIOS_READY)**; enable → **published, triggers_enabled=true** ✓. **600W ab Reboot** (VIX boot-load); power 500/500 bis Reboot. Reboot = User-Konsent.
- **Verify:** Sensoren live (8 Slots) ✓; 600W enrolled+installed ✓ (Reboot pending); slimit remote=local `ff6813a` ✓; token-scrub 0; AT-SPI 8-Slots+VRM-Row ✓.
