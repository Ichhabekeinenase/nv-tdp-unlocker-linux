# VBIOS-Quelle: MSI RTX 3090 Suprim X (GA102)

## ROM
- **Datei:** `tdp-port/msi-rtx3090-suprim-x.rom`
- **SHA256:** `79fad7c3219fa5784095e0e36f2c7d963fcd1ecc8d6acd328c6fd6fac45a14bd`
- **SHA1:** `3a463b9132b2f2c64144f08249db36ae9b03aad2`
- **Größe:** 999424 B (976 KiB)
- **VBIOS-Version:** 94.02.42.00.F5 (Build 2021-03-10), Board `MSINV388MH.162`, PG132 SKU 10
- **Subsystem:** 1462:3882 (= Suprim X 24G), Device 10DE:2204
- **Power-Limits im Board-Python:** Target 420 W / Limit 450 W (passend zur GPU: default 420, max 450)

## Quelle
- TechPowerUp-Eintrag: `https://www.techpowerup.com/vgabios/269566/269566` (ID 269566, „MSI RTX 3090 24 GB BIOS" / Suprim X 24G)
  - TPU-Download per curl/webfetch blockiert (Cloudflare „Automated bot check"; download.php → 404/Bot-Check-HTML).
- **Tatsächlicher Download (Mirror, identische BIOS-Daten):** MODBIOS
  `https://modbios.io/v2/vgabios/msi-rtx-3090-24576-1737790070/download`
  - MODBIOS listet SHA256 `79fad7c3…45a14bd` → **exact match** mit geladener Datei.
  - Hinweis: MODBIOS-Hash (SHA1 `3a463b…`) weicht vom TPU-Index (SHA1 `8aca6e…`) ab — gleicher Version-String 94.02.42.00.F5, anderer Upload-Build. Verwendet: MODBIOS-Build (verifiziert gegen MODBIOS-Listing).

## NPDS-Chain-Verify
- **NPDS-Data-Image: VORHANDEN** ✓ — `pci-bit-npds-v3x` Format (von `nvbios fields`).
- NPDS-Signaturen in ROM: 5× (`f=NPDSt` bei 0x18673, weitere bei 0x2f740, 0x34c20, 0x3bfe2, 0xc0e20).
- Im Gegensatz zum GA102-sysfs-Dump (156672 B, nur Legacy+EFI, `UNSUPPORTED_FORMAT`) → volle Chain vorhanden.

## nvbios-Verify (Editor 0.1.54, SHA 85b5ee36… verified)
- `nvbios inspect` → **ok=true**, family=ampere, in_scope=true, edit/inspect/normalize **supported**. (`tdp-port/inspect-suprim-x.json`)
- `nvbios verify` → **ok=true**. (`tdp-port/verify-suprim-x.json`)
- `nvbios fields` → **150 Fields** (126 editierbar, 24 read-only), format `pci-bit-npds-v3x`. (`tdp-port/fields-suprim-x.json`)
- Editierbare Power-Fields u.a.: `power_max_w`, `power_default_w`, `power_min_w` (+ VDD/OCP/Connector-Felder).

## Payload (T7-Blocker behoben)
- `nvbios normalize --representation ampere-relocated-v1` → **ok=true**:
  - `payloads/msi-rtx3090-suprim-x-ampere-relocated-v1.rom` (495104 B < 512 KiB GSP-Limit)
  - Payload-SHA256: `5d16abc0c397f2dfc3a380a6bd4b3daceb7d40f02b5c1ed904e65f21cacf80f8`
  - Manifest: `payloads/msi-rtx3090-suprim-x-ampere-relocated-v1.rom.json`
- → **T8-Apply machbar:** `system prepare --device 0000:01:00.0 payloads/msi-rtx3090-suprim-x-ampere-relocated-v1.rom --driver-source .kernel-src/linux-source-7.0.0`

## Editierbarkeit
**JA** — Editor akzeptiert die ROM (inspect/verify ok, 126 editierbare Fields, normalize-Export erfolgreich). `ampere-relocated-v1`-Payload ist gebaut und liegt in `payloads/`.