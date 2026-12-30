# SLIMIT-GUI-FIX — Diagnose + Fix (2026-12-30)

**User-Symptom:** "slimit-gui funktioniert nicht"
**Ergebnis:** slimit-gui läuft wieder: **JA** (Fenster gerendert, 0 Fehler, Daemon-Verbindung aktiv).

## Identität
- `/usr/local/bin/slimit-gui`: .NET-Avalonia-GUI (SLimit.Gui, self-contained, ~114 MB, stripped ELF; DLL-Bundle unter `~/.net/slimit-gui/C4sEFE66fe63/`).
- Daemon: `slimitd.service` (gRPC, `unix:/run/slimit-grpc.sock`), Config `~/.snvctl-gui/`.
- Display-Stack: GNOME **Wayland** (wayland-0) + **Xwayland :0** (BMC-Virtual-Display `card0-Virtual`); Avalonia läuft über X11-Backend → GLX.

## Symptom (exakt)
- Prozess **startet正常**: NVML-Init, Daemon-Verbindung, Profile-Load, GPU-Update-Thread (0.5s-Poll) — Logs sauber.
- Fenster wird **gemappt** (`sLimit`, 1255×660 bzw. 1305×747) aber ist **komplett schwarz** → "funktioniert nicht".
- Journal (User-Instanz via `sudo slimit-gui`): **5851×** `[Visual]Exception in render loop: Avalonia.OpenGL.OpenGlException: glXMakeContextCurrent failed` → Render-Loop durch GLX-Kontext-Fehler.
- Zusätzlich (transient, startup-only): 84 Binding-Errors `LatestGpuMetrics … Value is null` (vor erstem Poll — löst sich nach Metrics-Load).

## Diagnose-Schritte + Funde
1. `ldd /usr/local/bin/slimit-gui` → **alle Libs vorhanden** (libdl, librt, libgcc_s, libpthread, libm, libstdc++, libc) — keine fehlenden Libs.
2. `strings` → Avalonia/.NET-App (SLimit.Gui.dll, Avalonia.X11, Avalonia.OpenGL, GpuSSharp, Grpc, LiveCharts) → GPU-Power-Limit-GUI, spricht per gRPC mit `slimitd`.
3. Journal `journalctl -b | grep slimit` → Render-Loop-Exception-Spam (root: GLX).
4. Display-Analyse: Wayland-Session + Xwayland; GLX-Dispatch via glvnd wählt **`libGLX_nvidia.so.620.85.02`** (NVIDIA-GLX) → auf Xwayland fehlerhaft → `glXMakeContextCurrent failed`.
5. **Fix-Versuch 1** (`__GLX_VENDOR_LIBRARY_NAME=mesa`): Exceptions **weg** (0 statt 5851), aber Fenster ** continues schwarz** → `MESA: error: zink: couldn't allocate memory: heap=3 size=2097152` → mesa-GLX auf Xwayland nutzt **zink** (GL-over-Vulkan); Vulkan-Loader-Default wählt **nvidia-ICD** (`libGLX_nvidia.so`) → `vulkaninfo` zeigt `vkCreateDevice: Failed in ICD libGLX_nvidia.so.620.85.02` → zink-Vulkan-Kontext bricht → schwarz.
6. Pixel-Test (python-Xlib `GetImage`, verlässlich auf Xwayland — scrot/gnome-screenshot/grim liefern dort Schwarz/Artefakte):
   - Kontrollfenster `xmessage`: **8208/8208 Nicht-Schwarz** → Capture-Pfad OK.
   - `sLimit` (mesa-GLX, zink kaputt): **0/1104400 Nicht-Schwarz** → Fenster wirklich schwarz.
7. **Fix-Versuch 2** (`VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json` → zink auf llvmpipe): **0 zink-Fehler**, Fenster rendert (**116774/1299780 Nicht-Schwarz** im Test; final 1240492/1299780 = **95,4 %**).

## Root-Cause
Zweifach auf dem Xwayland-Weg:
1. **NVIDIA-GLX-Vendor-Lib** (`libGLX_nvidia.so.620.85.02`) bricht auf Xwayland → `glXMakeContextCurrent failed` (Render-Loop-Exception-Spam).
2. **NVIDIA-Vulkan-ICD** (`libGLX_nvidia.so`, via `nvidia_icd.json`) → `vkCreateDevice` fehlerhaft → mesa-GLX/zink (GL-over-Vulkan) alloziert nicht → **schwarzes Fenster** (trotz mesa-GLX-Vendor-Fix).

## Fix (aggewandt)
Wrapper um das Binary (root, `/usr/local/bin/`):
- Binary → `/usr/local/bin/slimit-gui.bin` (original, unverändert).
- `/usr/local/bin/slimit-gui` (755, sh-Wrapper):
  ```sh
  #!/bin/sh
  export __GLX_VENDOR_LIBRARY_NAME=mesa
  export VK_ICD_FILENAMES=/usr/share/vulkan/icd.d/lvp_icd.json
  exec /usr/local/bin/slimit-gui.bin "$@"
  ```
- Wirkt für `slimit-gui` UND `sudo slimit-gui` UND Desktop-Launcher (Wrapper exportiert vor exec).
- Reversibel: `mv slimit-gui.bin slimit-gui` + Wrapper löschen.
- Hinweis: nvidia-Vulkan-ICD ist systemweit defekt (`vulkaninfo` Default fehlerhaft); Wrapper wirkt nur auf slimit-gui (keine globalen Side-Effects).

## Verifikation
- Fenster `sLimit` 1305×747, **mapped**, **95,4 % Nicht-Schwarz-Pixel** (1240492/1299780) → gerendert.
- **0** Render-Loop-Exceptions, **0** Binding-Errors, **0** zink/MESA-Fehler.
- UI-Inhalt sichtbar: PROFILES-, APPLIED-&-MEMORY-Panels, Slider, Buttons (Screenshot `~/slimit-fixed.png`).
- Daemon gRPC aktiv (`slimitd.service` running), GUI-Update-Threadpoll 0.5s läuft.
- Alte kaputte Instanzen (User-sudo-Instanz + Test-Instanzen) gekillt; fixierte GUI läuft (PID 50074).

## Regeln eingehalten
- KEIN Reboot. Kein unbind/bind, kein rom-dump, kein diag-unlock.
- GPU nur read-only: GUI liest NVML/Metrics; Power-Limit-Apply erst per User-Button-Klick (Konsent beim Setzen).
- Treiber/VBIOS-Override unangetastet; Daten/Logs nach `$HOME`.

## Evidence-Dateien
- `~/slimit-fixed.png` — Fenster-Capture (gerenderte UI).
- `~/slimit-final.log`, `~/slimit-verify3.log` — saubere Runs; `~/slimit-verify.log`, `~/slimit-win.png` — Vorher-Zustand (schwarz).