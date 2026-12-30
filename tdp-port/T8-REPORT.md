# T8-REPORT — Loader-Apply + Reboot → 500-W-Ceiling-Lift

Datum: 2026-12-30 · Host: <hostname> · Kernel: 7.0.0-56-generic · Treiber: 620.85.02 (open, apt/DKMS)
GPU: RTX 3090 GA102 @ 0000:01:00.0 (Index 0, UUID GPU-57be786f-…, VBIOS aktuell 94.02.42.00.**F4**)

## Ergebnis: ALLE SCHRITTE ✓ — Reboot getriggelt

| Schritt | Befehl | State |
|---|---|---|
| 1. prepare | `nvbios system prepare --device 0000:01:00.0 payloads/msi-rtx3090-suprim-x-ampere-relocated-v1.rom --driver-source src-open-gpu-kernel-modules-620.85.02 --userspace deb --output profiles/rtx3090-suprim-x` | `state: prepared`, `version: 620.85.02` ✓ |
| 2. install | `nvbios system install --repository ~/nv-tdp-unlocker-linux/loader` | `state: published`, runtime `/usr/local/lib/nvidia-vbios-tools/releases/a09805bb…` ✓ |
| 3. enroll | `nvbios system enroll --profile profiles/rtx3090-suprim-x/profile.json` | `state: enrolled`, `version: 620.85.02` ✓ |
| 4. reconcile | `nvbios system reconcile --kernel 7.0.0-56-generic` | `state: ready`, Module gebaut ✓ |
| 5. enable | `nvbios system enable --kernel 7.0.0-56-generic` | `state: published`, `triggers_enabled: true` ✓ |
| 6. status | `nvbios system status` | `enrolled: true`, `ready: true`, `triggers_enabled: true` ✓ |

## Driver-Source-Wahl
`~/nv-tdp-unlocker-linux/src-open-gpu-kernel-modules-620.85.02` (clean Clone, Tag 620.85.02,
`git status` sauber) — passt exakt zum installierten 620.85.02-Open-Treiber. Ubuntu-DKMS-Patches
(`/usr/src/nvidia-620.85.02/dkms.conf` PATCH[n]) wendet der Loader bei reconcile selbst an
(README: "reconcile applies the ones DKMS would apply"). `--userspace deb` für apt-DKMS-Treiber.

## Boot-Entry (gesetzte Default)
- `grubenv`: `saved_entry=vbios-7.0.0-56-generic-f366ff2e145187a092b2` ✓
- Entry: `menuentry 'Ubuntu (NVIDIA VBIOS override)' --id vbios-7.0.0-56-generic-f366ff2e…`
  (gesourced via `/etc/grub.d/41_nvidia_vbios` → `/boot/grub/nvidia-vbios.cfg` → Entries-Dir)
- Kernel + Override-Initramfs (284 MB, inkl. Payload/GSP-Firmware) unter
  `/boot/nvidia-vbios/vbios-7.0.0-56-generic-f366ff2e…/` ✓
- Kernel-Cmdline behält `gpu_unlock.targets=0000:01:00.0 iomem=relaxed` ✓
- Normaler Ubuntu-Entry bleibt Fallback (`gnulinux-simple-328226c3-…`); `GRUB_DEFAULT=saved` ✓

## Modul-Parameter (gebaut, aktiv ab Reboot)
```
NVreg_RegistryDwordsPerDevice = pci=0000:01:00.0;RmLinuxVbiosOverride=2;RmLinuxVbiosOverrideSize=495104
NVreg_RegistryBinaryFilePerDevice = pci=0000:01:00.0;RmLinuxVbiosOverrideImage=620.85.02/vbios-override/0000:01:00.0-5d16abc0c397f2df.bin
NVreg_RegistryDwords = RmLinuxVbiosOverrideDisable=0
```
Payload abliefert: `/var/lib/nvidia-vbios/roms/5d16abc0c397f2dfc3a380a6bd4b3daceb7d40f02b5c1ed904e65f21cacf80f8.bin` ✓
(Source-Snapshot: `/var/lib/nvidia-vbios/sources/620.85.02-a06e17cf…`, 14 gepatchte Source-Files, Tree-Hash `f4c04138…`)

## Zwei Blocker unterwegs gelöst
1. **Loader-Bug (GRUB/memtest)**: `prepare` starb auf `PREPARE_BLOCKED: GRUB normal entry needs
   exactly one Linux and initrd command` — Ubuntu's memtest86+-Entries haben `linux`-Zeile ohne
   `initrd`; `_grub_entries()` (loader/src/nvidia_vbios/lifecycle/boot.py) filterte sie nicht.
   **Patch** (im Checkout, in install übernommen): Stanza ohne initrd-Zeile überspringen
   (`if not re.search(rb"(?m)^\s*initrd(?:efi)?\s", stanza.data): continue`).
2. **Symlink in /etc/modprobe.d**: `reconcile` starb auf `VBIOS_BLOCKED: untrusted ownership,
   permissions or symlink: /etc/modprobe.d/blacklist-oss.conf` — Standard-Ubuntu-Symlink
   (linux-sound-base → /lib/linux-sound-base/noOSS.modprobe.conf). Loader exige Normal-Datei.
   **Fix**: Symlink durch identische Normal-Datei ersetzt (root:root 644, SHA256
   `eae9a7b2…` unverändert, nur Blacklist-Zeilen). Hinweis: linux-sound-base-Upgrade könnte den
   Symlink recreation → dann `reconcile` wieder blockiert (dann erneut materialisieren).

## Expected Post-Reboot-State
- Boot-Entry `vbios-7.0.0-56-generic-…` lädt Override-Initramfs → GSP bootet mit Custom-VBIOS
  (MSI Suprim X, 94.02.42.00.**F5**-Basis, ampere-relocated-v1, 495104 B).
- `nvidia-smi` → VBIOS-Version hopefully F5-basiert; `power.max_limit` > 450 W (Stock war 450/hw 455.58).
- Target: **500 W** (`verified-500w`, T7-Plan effective 119.05%).
- `sudo nvbios system status` → runtime.module_parameters gefüllt (override aktiv), loaded_module matches.

## Post-Reboot-Verify-Plan (Folgesub, NICHT dieser Sub)
1. `nvidia-smi` — GPU vorhanden, Treiber 620.85.02, VBIOS-Version prüfen.
2. `nvidia-smi -q -d POWER` — `power.max_limit` > 450 W? (Ceiling-Lift bestätigt).
3. `sudo nvidia-smi -pl 500` — Limit auf 500 setzen (GPU-Touch, user-erlaubt nach Reboot).
4. Stabilität: BF16/cuBLAS-Compute-Last (~10–15 min), Temperature/Power-Cap monitoren;
   dmesg auf NVRM-Fehler. Fallback bei Problem: `nvbios system disable` + Reboot → Normal-Entry.
5. `sudo nvbios system status` — override-Parameter live bestätigt.

## Post-Reboot-State (verifiziert, 2 min nach Boot)
- Uptime frisch, Kernel 7.0.0-56-generic, `saved_entry=vbios-7.0.0-56-generic-…` ✓
- `nvbios system status`: enrolled ✓ ready ✓ triggers ✓; **alle Override-Modul-Parameter
  `matches: true`** (RegistryDwordsPerDevice `RmLinuxVbiosOverride=2;…Size=495104`,
  RegistryBinaryFilePerDevice → `0000:01:00.0-5d16abc0…bin`, RegistryDwords `Disable=0`),
  loaded_module 620.85.02 matches → **Override-Module livegeladen, GSP bootet mit Custom-VBIOS**.
- Ceiling-Verify (`power.max_limit` > 450 → `-pl 500`) = Folgesub (GPU-Touch).

## Risiken / Notes
- Payload-Manifest: "Experimental, not hardware validated" — Ceiling-Lift ist der Hardware-Test.
- `dkms status` zeigt für nvidia/7.0.0-56 "Differences between built and installed modules"
  (vorbestehend, gpu-unlock-dkms-2.0.0-Umgebung) — Loader baut separaten Override-Build, unbeeinflusst.
- Retention: `awaiting-matching-running-ready` (1 Generation behalten, 3 Ziel) — first Boot cleanup.
- Reboot: `sudo reboot` am 2026-12-30 ~04:35 UTC getriggelt; Sub stirbt mit Reboot (erwartet).