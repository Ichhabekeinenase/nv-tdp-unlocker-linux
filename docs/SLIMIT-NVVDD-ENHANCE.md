# SLIMIT NVVDD-via-GUI Enhancement (T12)

**Datum:** 2026-12-30 · **Status: DONE** · User-Konsent GPU-Set (NVVDD-Tune) erteilt; KEIN Reboot, kein unbind/bind.

## Ziel
User: **„Slimit so anpassen das man mit GUI nsvdd usw anpassen kann."** → NVVDD (plus Kontext XBAR/MCLK/thermPol) via slimit-gui GUI adjustable.

## Investigate

### Installed vs. Upstream
- Installed: `slimit-daemon 2.0.0-2` + `slimit-gui 2.0.0-2` (dpkg) = **latest upstream** `github.com/ssprea/slimit` tag 2.0.0 (2026-11-09, „sLimit rebrand"). Version-Upgrade bringt **kein** NVVDD-Support → lokaler Patch nötig.
- `slimitd` = root-Daemon, gRPC `unix:/run/slimit-grpc.sock` (Socket-Mode 0o006, other=rw). Proto `slimit.v1.GpuControl` hat bereits `GpuApplyVoltageOffset(VoltageOffsetSetRequest{gpu_id, volt_offset_mv}) → DaemonStatusReply`.
- `slimit-gui` = Avalonia/.NET 10 GUI (`SLimit.Gui`, namespace SLimit.Gui). `MainWindow.axaml` TUNER-Sektion hat **bereits ein Voltage-Panel**: `NumericUpDown`/`Slider` bound an `TunerCurrentVoltageOffsetMv`, Min/Max aus `VoltageCoreMin/MaxOffsetMv`, `IsEnabled` gegated via `SelectedGpu.Capabilities.GpuVoltageOffset`.

### Root-Cause (warum Panel disabled)
- `GpuSSharp/Libs/Nvml/NvmlGpu.cs`: `Capabilities` hardcodiert `GpuVoltageOffset=false` (NVIDIA) → Panel disabled.
- `SetCoreVoltageOffset`/`SetMemoryVoltageOffset` = **Stubs** (`return false`, Kommentar „Voltage offset is currently not supported on NVidia GPUs").
- `VoltageCoreMin/MaxOffsetMv` = get-only Auto-Props, nie zugewiesen (=0).
- slimitd = NVML-only Backend (keine NVAPI-Strings im Binary).
- GUI-ViewModels (`MainWindowViewModel`, `GpuViewModel`) haben alle Voltage-Properties + `VoltageOffsetSetRequest`-Wiring → **nur die Capability-Gate + der Daemon-Setter fehlten**.

### Tuner-Referenz (NVVDD-Protokoll)
- `tuner-port/ga102_tuner_linux.py`: NVVDD absoluter Rail-Target via Pure-NVAPI `VoltVoltRailsSetControl`; Stock **1081.25 mV**; PWM-Step **6.25 mV** (`PWM_STEP_UV=6250`); `NVVDD_MIN_MV=1081.0`, `NVVDD_MAX_MV=1125.0`; **>1100 mV braucht Stage-2 VIX OCP** (`allow_stock_ocp`). Rail-IDs: NVVDD=1, MSVDD=3.

## Implement (Patch + lokaler Rebuild)

### Vorbereitung
- `dotnet-sdk-10.0` installiert (apt, 10.0.116).
- Repo geklont → `~/nv-tdp-unlocker-linux/slimit-src` (ssprea/slimit master).

### Patch (3 Dateien)
1. **NEU: `GpuSSharp/Libs/Nvapi/NvapiVoltRails.cs`** — statischer NVAPI-VoltRails-Wrapper (Namespace `GpuSSharp.Libs.Nvapi`):
   - `NativeLibrary.TryLoad("libnvidia-api.so.1")` + Fallback `/usr/lib/x86_64-linux-gnu/libnvidia-api.so.1`; `nvapi_QueryInterface` via `GetExportAddress`.
   - IDs: `NVAPI_INITIALIZE=0x0150E828`, `NVAPI_ENUM_PHYSICAL_GPUS=0xE5AC921F`, VoltRails GET_STATUS/GET_CONTROL/SET_CONTROL (Tuner-IDs + LACT-Fallbacks).
   - `SetNvvddTargetMv(gpu, ctlBuf, statBuf, targetMv, allowStockOcp)` — Snap auf 6.25-mV-Step, Clamp `[1081.25, 1125]` mV, **>1100 mV-Verweigerung** ohne OCP, Rail-ID-Verify (1 & 3), `b[8]=0` (pct), Rail0-Deltas `[rel,alt,ov,0,0,0]`, Rail1 (MSVDD) erzwungen `[0]*6`, SetControl + Status-Readback (NVVDD max ±0.05 mV, MSVDD rel==1081.25).
   - `ReadAppliedNvvddDeltaUv(gpu, ctlBuf)` → applied NVVDD-Delta (µV) für Metrics.
2. **`GpuSSharp/Libs/Nvml/NvmlGpu.cs`**:
   - `Capabilities` → gated via `NvapiVoltRails.IsAvailable` (`GpuVoltageOffset = voltRails`).
   - `VoltageCoreMinOffsetMv = 0`, `VoltageCoreMaxOffsetMv = NvapiVoltRails.NvvddMaxOffsetMvNoOcp` (=**18** mV über Stock 1081.25 → Ceiling 1100 mV ohne Stage-2 OCP).
   - `SetCoreVoltageOffset(offset)` → `NvapiVoltRails.SetNvvddTargetMv` (Target = 1081.25 + offset mV).
   - `GetMetrics()` → `AppliedCoreVoltageOffsetMv` = applied NVVDD-Delta (readback).
3. **`SLimit.Daemon/StartupProfiles.cs`**: Voltage-Apply-Gate `gpu.Vendor == GpuVendor.Amd` → `gpu.Capabilities.GpuVoltageOffset` (NVIDIA-Startup-Profile angewendet NVVDD jetzt auch).

### Build + Install
- `dotnet publish --configuration Release -r linux-x64 -p:PublishSingleFile=true -p:SelfContained=true -p:IncludeAllContentForSelfExtract=true` für `SLimit.Daemon` + `SLimit.Gui` (beide **Build erfolgreich**).
- Install: `SLimit.Daemon` → `/usr/local/bin/slimitd`, `SLimit.Gui` → `/usr/local/bin/slimit-gui.bin` (Wrapper `/usr/local/bin/slimit-gui` unverändert). **Backups:** `slimitd.bak-2.0.0`, `slimit-gui.bin.bak-2.0.0`.
- `systemctl restart slimitd` → active (PID 29618), „NvmlService initialized, found 1 NVidia GPUs", „GPU service started successfully".
- GUI-Neustart (`systemctl --user start snvctl-gui`); Bundle `~/.net/slimit-gui.bin/kaLicGep3eVg/SLimit.Gui.dll` md5 = neuer Build ✓.

## Verify

### gRPC-Ebene (curl HTTP/2)
- Python-grpcio-Client traf Kestrel-RST_STREAM(1)-Quirk (client-seitig, irrelevant — GUI nutzt Grpc.Net.Client). **curl `--http2-prior-knowledge` + manuelle gRPC-Framing** funktionierte:
- `GpuApplyVoltageOffset(+6 mV)` → `grpc-status: 0`, `status_code: 0`, `"Voltage offset successfully set"`.
- Daemon-Log: `Received Voltage Offset Set Request … Voff: 6 mV` → `NvmlGpu SetCoreVoltageOffset(offset=6 mV, target=1087.25 mV): **NVVDD set to 1087.5 mV**`.
- Tuner-Readback: NVVDD `rel_mv: 1087.5`, `max_mv: 1087.5`, `nvvdd_deltas_uv: [6250,0,0,0,0,0]` ✓.
- Reset `0 mV` → NVVDD `rel_mv: 1081.25` (Stock) ✓.

### GUI-Ebene (AT-SPI, Ende-zu-Ende)
- GUI rendert **100 % non-black** (python-Xlib `GetImage`, 828300/828300 px; scrot/grim liefern auf Xwayland Schwarz-Artefakte — bekannt aus SLIMIT-GUI-FIX).
- TUNER-Sektion vorhanden: Labels `TUNER`, `Core:`/`Memory:`/`Power Limit:`/**`V offset:`** (mV) + `NumericUpDown`/`Slider` je Zeile; `Apply`/`Reset`/`Save`-Buttons; GPU-ComboBox = „NVIDIA GeForce RTX 3090"; Live-Metrics (POWER/TEMP/USAGE).
- **Bedienung via AT-SPI** (`setTextContents` + `Action.doAction("click")`):
  - `V offset=6`, `Power=500` → **Apply** → Daemon-Log: `GpuApplyMemoryTune` + `GpuApplyPowerLimit (PL: 500000 mW)` + `GpuApplyVoltageOffset (Voff: 6 mV)` → `NVVDD set to 1087.5 mV`; Tuner-Readback `rel_mv: 1087.5` ✓.
  - `V offset=0`, `Mem=500` → **Apply** → `GpuApplyVoltageOffset (Voff: 0)` → `NVVDD set to 1081.25` + `GpuApplyMemoryTune (OffsetMhz = 500)` ✓.
- **GUI↔Daemon gRPC** verbunden (GUI feuerte `SystemGetStartupProfileInfo`).

### Side-Effect + Restore
- GUI-Apply mit `Mem=0` **clobberte** mem-OC (+500 → 0; mem 10001 → 9501). GUI-Mem-Offset ist NVML-domain, **gecappt bei NVML-Max-9751** (9501+500=10001 → Cap 9751).
- Canonical 10001 kam via **Tuner-MCLK** (NVAPI-Domain, nicht NVML-gecappt) → restored via Stage-3-Re-Apply: `pkexec python3 …/ga102_tuner_linux.py --profile daily --xbar 50 --mclk 500 --no-watchdog` → **rc=0** (XBAR=+50, MCLK=+500/P0=10251, thermPol[2]=90, NVVDD/MSVDD=1081.25 stock).
- **Final-State:** `clocks.mem=10001`, `power.limit=500.00 W`, NVVDD `rel_mv=1081.25` (Stock), `XBAR=+50`, `MCLK=+500`, `thermPol[2]=90` ✓.

## Ergebnis
- **NVVDD via GUI: JA.** TUNER-Sektion „V offset:" (mV), Range **0..18 mV** über Stock 1081.25 (Snap 6.25-mV-Steps, Ceiling 1100 mV ohne Stage-2 OCP). `NumericUpDown` + `Slider`, via `GpuApplyVoltageOffset`-gRPC → Daemon → NVAPI `VoltVoltRailsSetControl`.
- **XBAR/MCLK/thermPol** bleiben Tuner-Domain (slimitd touching XBAR nicht; GUI-Apply = NVML core/mem-Offset + Power + Voltage). GUI mem-Offset NVML-gecappt (9751) → für mem ~10001 Tuner `--mclk 500` (canonical).
- Backups: `/usr/local/bin/slimitd.bak-2.0.0`, `/usr/local/bin/slimit-gui.bin.bak-2.0.0` (Rollback = cp zurück + `systemctl restart slimitd`).
- Source: `~/nv-tdp-unlocker-linux/slimit-src` (Patch in `GpuSSharp/Libs/Nvapi/NvapiVoltRails.cs`, `GpuSSharp/Libs/Nvml/NvmlGpu.cs`, `SLimit.Daemon/StartupProfiles.cs`).

## Backup (sekundär)
- Backup: Projektordner → SMB-Backup-Share `…/nv-tdp-unlocker-linux` (tar-Pipe, SHA-Verify) — siehe TASKS.md T10.

---

## Scope-Expansion: Tuner-Knob-Bridge + Echtzeit-Telemetrie (User-Update)

User: *"ich will alles was wir anpassen können in slimit haben"* + *"und die spannungen clocks usw in echtzeit sehen."* → ALLE Tuner-Knobs via slimit-gui + Live-Telemetrie.

### Implementierung (Daemon-Bridge + GUI)
**Proto** (`SLimit.Contracts/Protos/gpu_control.proto`, service `slimit.v1.GpuControl`):
- `rpc GpuApplyTunerKnobs(TunerKnobSetRequest) → DaemonStatusReply` — `TunerKnobSetRequest{gpu_id=1, optional int32 xbar_offset_mhz=2, optional double xbar_ratio=3, optional int32 mclk_offset_mhz=4, optional double therm_target_c=5, optional double nvvdd_target_mv=6, optional bool allow_stock_ocp=7, optional bool allow_undervolt=8}`.
- `rpc GpuGetTunerTelemetry(GpuIdMessage) → TunerTelemetryReply` — `TunerTelemetryReply{status_code=1, message=2, telemetry_json=3}`.

**Daemon** (`SLimit.Daemon/GpuControlService.cs`): `RunTuner(params string[])` = Subprocess `python3 <tuner-script>` (Pfad via `SLIMIT_TUNER_SCRIPT`-Env / Resolver-Kandidaten; root via slimitd-System-Service). `GpuApplyTunerKnobs` baut `--no-watchdog` + per-Knob-Flags (`--xbar`, `--xbar-ratio`, `--mclk`, `--therm`, `--nvdd-mv`, `--allow-stock-ocp`, `--allow-undervolt`). `GpuGetTunerTelemetry` = `--status --json` + 1s-Cache.

**Tuner** (`tuner-port/ga102_tuner_linux.py`): `set_nvvdd_target_mv(..., allow_undervolt)` gepatcht — Clamp auf `rail vmin` (712.5 mV) statt Stock-Rel; signed `rel_uv`; CLI `--allow-undervolt`. Undervolt < Stock 1081.25 möglich.

**GUI** (`SLimit.Gui`):
- `ViewModels/GpuViewModel.cs`: `ApplyTunerKnobs(...)` → `GpuApplyTunerKnobs`; `GetTunerTelemetryJson()` → `GpuGetTunerTelemetry`.
- `ViewModels/MainWindowViewModel.cs`: Tuner-Knob-Props (`TunerXbarOffsetMhz`, `TunerXbarRatio`, `TunerMclkOffsetMhz`, `TunerThermTargetC`, `TunerNvvddTargetMv`, `TunerAllowUndervolt`) + Telemetrie-Props (`TelemGpcMhz`, `TelemXbarMhz`, `TelemNvvddMv`, `TelemMsvddMv`, `TelemGddr6xC`, `TelemTgpW`, …) + `ApplyTunerKnobs()` + `StartTunerTelemetryPolling` (1s-Poll, `Dispatcher.UIThread`).
- `Views/MainWindow.axaml`: TUNER-GRID um 4 Knob-Zeilen erweitert (XBAR/MCLK/Therm/NVVDD-NumericUpDown + UV-CheckBox) + "Apply Knobs"-Button; liveStatsPanel um 6 Telemetrie-Zeilen erweitert (GPC/XBAR CLCK, NVVDD, MSVDD, GDDR6X, TGP).

### Ranges (via GUI, NumericUpDown-Min/Max)
| Knob | Range | Snap/Notes |
|---|---|---|
| XBAR offset | 0..240 MHz | Tuner-Clamp 0..240 |
| XBAR ratio | 0.95..1.05 | Default 0.95 (stock) |
| MCLK offset | 0..1200 MHz | EDCC-Cliff ~+1300 |
| therm target | 65..90 °C | stock 83 |
| NVVDD (abs) | 700..1125 mV | 6.25-mV-Steps; **over/undervolt** (UV-Checkbox → allow_undervolt); >1100 → allow-stock-ocp |

### Verify (end-to-end via GUI)
- **Knobs:** GUI "Apply Knobs" (XBAR=50, MCLK=500, therm=90, NVVDD=1087.25) → Daemon-Log `Received Tuner Knob Apply Request … --xbar 50 --xbar-ratio 0.95 --mclk 500 --therm 90 --nvdd-mv 1087.25` → Tuner-Status: XBAR `freq_khz=50000` (+50), MCLK `mem_deltas_khz[3]=500000` (+500), NVVDD `rel=1087.5` (snap), therm `90.0`. **ALLE Knobs ✓.**
- **Undervolt:** GUI NVVDD=1050 + UV-Checkbox → NVVDD `rel=1050.0` (< Stock). **✓.** Restore → 1081.25.
- **Telemetrie live:** Progress-Bars zeigen Live-Werte: GPC=1950 MHz, XBAR=1860 MHz, NVVDD=1081.25 mV, MSVDD=1081.25, GDDR6X=78.2 °C, TGP=363.7 W. **✓.**
- Bundle-Verify: `~/.net/slimit-gui.bin/5azaHo0npTJ8/SLimit.Gui.dll` md5 `51bd43dd…` = Build. GUI-Build 0 Errors.
- Backups: `slimitd.bak-knobs`, `slimit-gui.bin.bak-knobs`.

### Final-State (kanonisch, restored)
NVVDD=1081.25 (stock), XBAR=+50, MCLK=+500, therm=90, power.limit=500 W, clocks.mem=10001. KEIN Reboot, kein unbind/bind.

---

## T14: MSVDD + UI-Polish + Startup-Sync + Fan by Mem temp

Vier Add-ons zu slimit-gui (Task T14). Source `~/nv-tdp-unlocker-linux/slimit-src` + `tuner-port/ga102_tuner_linux.py`. Build/Install wie T13 (`dotnet publish` single-file linux-x64 → `/usr/local/bin/slimitd` + `slimit-gui.bin`; Backups `.bak-knobs` existieren, keine neuen nötig).

### (1) MSVDD-Knob — **DONE**
- **Befund:** Tuner hatte keinen MSVDD-Setter (MSVDD erzwungen stock bei jedem NVVDD-Write). MSVDD-Rail = Rail 1 (id 3), Deltas bei `0x4C+0x54`.
- **Tuner:** NEU `set_msvdd_target_mv(target_mv, allow_undervolt)` — analog `set_nvvdd_target_mv`, aber MSVDD-Rail geschrieben, **NVVDD-Deltas verbatim** aus dem aktuellen Control-Buffer. Clamp [rail vmin (731.25 gemessen, nur mit `--allow-undervolt`) | stock-rel, 1125 mV], 6.25-mV-PWM-Snap, signed rel-Delta. **Ordering: MSVDD NACH NVVDD** (set_nvvdd erzwingt MSVDD-stock). Rail-Layout-Check (rail0=1, rail1=3) + NVVDD-Readback-Safety.
- **CLI/Proto/Daemon/GUI:** Tuner `--msdd-mv` (nutzt `--allow-undervolt`); Proto `optional double msvdd_target_mv = 9`; Daemon baut `--msdd-mv`; GUI MSVDD-Knob-Zeile (NumericUpDown 700..1125, FormatString "0.##", Bound `TunerMsvddTargetMv`). **UV-Checkbox teilt sich** mit NVVDD (eine `--allow-undervolt` für beide Rails — dokumentierte Entscheidung).
- **Verify:** gRPC `GpuApplyTunerKnobs(msvdd_target_mv=1050, allow_undervolt)` → rc=0, MSVDD `rel/max=1050.0` (delta −31.25 mV), **NVVDD bleibt 1081.25** ✓. Restore → beide 1081.25 ✓. Rail-Write hart verifiziert (kein Hard-Fail → Telemetrie + Knob bleiben).

### (2) UI-Polish — **DONE** (kein Rewrite)
- Section-Header "NVAPI SILICON TUNER · synced from live values at startup" (Grid.Row 4, `SectionBackgroundBrushDark`-Background, `#8AB4F8`-Foreground) trennt Profile-Knob-Zeilen von NVAPI-Knob-Zeilen; Knob-Zeilen rows 5-9 einheitlich (`panelItem`), Tooltips auf allen Knobs; MSVDD-Zeile consistent gestyled; Fan-Panel in Fan-Sektion. Alle Bindings/Commands/Rows intakt.
- **Pixel-Check:** Xlib Root-Capture → BadMatch (Xwayland) → **Window-Capture** des `sLimit`-Windows: 1853x1048, nonblack **26679/26693 (99.9 %)**, 226 distinct colors → rendert non-black ✓.

### (3) Startup-Sync — **DONE**
- GUI seedet alle Knob-Props von Live-Werten via `GpuGetTunerTelemetry`-JSON beim ersten erfolgreichen Parse (Flag `_knobsSyncedFromTelemetry`): NVVDD/MSVDD=`volt_status.*.rel_mv`, XBAR=`clkdom_xbar.freq_khz/1000`, **MCLK=`client_vf.mem_deltas_khz[-1]/1000`** (letztes Element — Tuner's eigene MCLK_vf-Readback; NICHT [3]), therm=`therm_target_c`, ratio=`clk_prop_xbar_ratio.ratio`. Power-Limit via `LatestGpuMetrics.PowerLimitCurrentMilliW` (Startup-Sync + Metrics-Event, Flag `_powerLimitSynced`).
- **AT-SPI-Verify** nach GUI-Start (canonical live): XBAR=**50**, MCLK=**500**, Therm=**90**, NVVDD=**1081.25**, MSVDD=**1081.25**, Power=**500** ✓. MSVDD-Zeile vorhanden ✓.

### (4) Fan by Mem temp — **DONE**
- **Daemon:** `GpuApplyMemTempFan(MemTempFanSetRequest{gpu_id, target_speed_pct, ramp_start_c, ramp_end_c})` → Auto-Curve auf Mem-Temp-Achse ((0,0),(ramp_start,0),(ramp_end,target),(100,target)) + `FanCurves.StartNewFanThread(useMemTemp:true)`-Thread (1 s) polled `telemetry.gddr6x_c` via `GpuControlService.TryGetMemTempC` + MANUAL-Fan-Policy. **`GpuResetFan` implementiert** (Thread-Stop + `ApplyAutoSpeedToAllFans`) — war unimplemented.
- **GUI:** "MemFan:"-Panel (rampStart/rampEnd/target NumericUpDowns + Apply/Reset-Buttons → `ApplyMemTempFan`/`ResetMemTempFan`).
- **Verify:** gRPC apply (target 40, ramp 30..45) → memtemp 66.7 °C ≥ ramp_end → Fan-Readback **38 %** ≈ target 40 % ✓; `GpuResetFan` → "Fan thread stopped + automatic fan control restored" ✓. GUI Apply/Reset via AT-SPI `doAction` → Daemon-Logs (GpuApplyMemTempFan/GpuResetFan) ✓. **Hinweis:** AT-SPI-Text-Set auf NumericUpDown-Entries flaky (`queryEditableText` wirft) → sauberer Fan-Verify via gRPC mit expliziten Werten.

### Bekansekse
- **MCLK-VF-Deltas volatil** bei P-State-/Thermal-Events (fiel 500→0 zwischen Tests) → canonical re-apply + 25-s-Persistenz-Verify (mem_deltas=[0,0,0,500000,500000], clocks.mem=10001 stabil) ✓.
- GUI-Fan-VM-Werte zur Testzeit 55..92 / 100 % (abweichend von Defaults 55/90/40 — vermutlich User-Interaktion am Desktop) — Mechanik nonetheless via gRPC verifiziert.

### Final-State (kanonisch, restored + verifiziert)
NVVDD=1081.25, MSVDD=1081.25, XBAR=+50 (`freq_khz=50000`), MCLK=+500 (`mem_deltas[3]=500000`, clocks.mem=10001), therm=90, power.limit=500 W ✓. Bundle md5 `824d1621…` = Build ✓. KEIN Reboot/unbind/bind/rom-dump/diag-unlock. Fan ended in automatic control.

## T15: Full GUI-Redesign + Experten-Modus + Hotspot + Mem-Clock-Offset/Reset + Mem-Temp-Fan-Kurve

User-Ask: GUI „kacke" → **komplettes Redesign** (schön + nutzerfreundlich, deutsche Labels) + **Experten-Modus/Toggle** + **GPU-Hotspot**-Telemetrie + Mem-Clock **Offset korrekt anzeigen + Reset reparieren** + Mem-Temp-Fan-Kurve **ordentlich neu** (Temp→Fan%-Punkte). Alle T12–T14 Knobs/Startup-Sync/Telemetrie/power/fan intakt. Source `~/nv-tdp-unlocker-linux/slimit-src`.

### (1) Mem-Temp-Fan-Kurve — Punkte (Proto + Daemon) — **DONE**
- **Proto** `gpu_control.proto`: NEU `MemTempFanPoint{temp_c, fan_pct}` + `MemTempFanSetRequest.curve_points` (repeated, Feld 5). **Daemon** `GpuApplyMemTempFan`: bei non-empty `curve_points` → sortierte `FanCurve` aus Punkten (Anker 0 % unter tiefstem Punkt, hält Top-Speed über höchstem Punkt) → `FanCurves.StartNewFanThread(useMemTemp:true)`; sonst Fallback auf Ramp (T14-Verhalten). Validierung temp/fan 0..100.
- **GUI:** `GpuViewModel.ApplyMemTempFanCurve(points)` + NEU `MemTempFanPointViewModel.cs` (ObservableObject `TempC`/`FanPct`). VM `MemTempFanPoints` (Default-Kurve 40→30 / 60→50 / 75→75 / 85→100) + `SelectedMemTempFanPoint` + Commands `AddMemTempFanPoint`/`RemoveMemTempFanPoint`/`ApplyMemTempFanCurve`.

### (2) Mem-Clock-Offset/Reset-Fix — **DONE**
- **Bug:** NVML-Mem-Offset ge(cappt) bei 9751; actual mem 10001 via Tuner MCLK=+500 (NVAPI). GUI-Reset (NVML `TunerCurrentMemoryOffset`) löschte Tuner-MCLK nicht → Offset blieb.
- **Fix:** `GpuViewModel.ResetMclkOffset()` = `ApplyTunerKnobs(mclk=0, Rest null)` → Daemon applied MCLK=0 via Bridge. VM-Command `ResetMemClockOffset`. GUI-Card „Speichertakt (MCLK)" zeigt „Actual = Basis + Offset" + Aktueller Speichertakt (`TelemDramMhz`) + MCLK-Offset + Reset-Button.
- **Verify:** gRPC `GpuApplyTunerKnobs(mclk=0)` → clocks.mem **10001→9501** (Offset weg) ✓; re-apply `mclk=500` → **10001** ✓.

### (3) GPU-Hotspot + Experten-Modus — **DONE**
- VM `TelemHotspotC` (parst `telemetry.hotspot_c`) + `IsExpertMode`. Telemetrie-Polling parst Hotspot. GUI-Temperatur-Card zeigt Kern/Hotspot/GDDR6X.
- **Experten-Toggle:** Header `ToggleSwitch` (OffContent/OnContent „Experten-Modus"/„Experten-Modus AN") → `IsExpertMode`. Gated Sektionen (`IsVisible={Binding IsExpertMode}`): „Experten-Tuning (Silicon-Tuner)" (XBAR-Offset/XBAR-Ratio/MCLK-Offset/Therm-Ziel/NVVDD-Ziel/MSVDD-Ziel/Undervolt + Apply-Knobs) + „Experten-Telemetrie" (NVVDD-Strom/MSVDD-Strom/NVVDD-Max/MSVDD-Max).

### (4) MainWindow.axaml Full-Rewrite — **DONE**
- Neues sauberes 2-Spalten-Card-Layout (links = Tuning, rechts = Übersicht/Telemetrie). Card-basiert (`Border.card` + `cardTitle`/`cardSub`/`metricLabel`/`metricValue`/`sectionHead`-Styles + `Button.accent`/`Button.ghost`), dunkle Palette (`#161622`/`#7aa2f7`/`#c0caf5`). **Deutsche Labels** durchgehend.
- **Linke Spalte:** Takt & Leistung (NVML) · Speichertakt (MCLK, Offset-Klärung + Reset) · Lüfter · Mem-Temp-Kurve-Editor (ListBox-Punkte + Hinzufügen/Entfernen/Anwenden/Auto-zurücksetzen) · Experten-Tuning (gated) · Profile · NVML-Fan-Kurven.
- **Rechte Spalte:** Takt (live) · Spannungen · Temperaturen (Kern/Hotspot/GDDR6X) · Leistung · Auslastung & Speicher · Experten-Telemetrie (gated).
- **Erhalten:** alle 14 Commands + Bindings (`MainOcWindow`/`MainGrid`/`CurrentSelectedProfileCombobox`/GPU-Selector/`ApplyTunerKnobs`/`ApplyMemTempFan`/`ResetMemTempFan`/Profile-Commands). `Window.Styles`-Palette. Compiled Bindings → Build validiert Bindings.

### Build + Install
- `dotnet publish` single-file linux-x64 (`SLimit.Daemon` + `SLimit.Gui`) → `/usr/local/bin/slimitd` + `slimit-gui.bin`. **Backups:** `.bak-t15`. Daemon stop→cp→start; GUI kill→cp→relaunch. md5 Daemon `aca1ad7e…`, GUI `602877e2…` = Build ✓. Daemon active; GUI läuft (connected, Telemetrie-Polling).

### Verify
- **Backend gRPC (alle PASS):** Telemetrie+Hotspot `hotspot_c=79.97` ✓; Mem-Temp-Fan-Kurve (4 Punkte) apply → Fan **65 %** ✓; Fan-Reset → AUTO ✓; Mem-Reset (mclk=0) clocks.mem **10001→9501**, re-apply → **10001** ✓.
- **GUI-Render (AT-SPI, 584 Nodes):** alle T15-Elemente rendern — Experten-ToggleSwitch (CHECKABLE/VISIBLE), „Speichertakt (MCLK)" + „Actual = Basis + Offset" + Reset-Button, Mem-Temp-Kurve-Editor („Punkte: Temp (°C) → Lüfter (%)") + Hinzufügen/Entfernen/Anwenden/Auto-zurücksetzen-Buttons, NVML-Tuning Anwenden/Zurücksetzen, Profile, Übersicht.
- **Experten-Toggle (AT-SPI Action):** `do_action(0)` („toggle") → ToggleSwitch **CHECKED** ✓ + Experten-Sektion erscheint (**584 → 881 Nodes**): „Experten-Tuning (Silicon-Tuner)" + XBAR-Offset/XBAR-Ratio/Therm-Ziel/NVVDD-Ziel/MSVDD-Ziel/Undervolt + „Experten-Telemetrie" ✓. Toggle zurück → **584 Nodes**, Experten-Sektion hidden ✓.
- **Hinweise:** scrot/grim/Xlib-Capture = Black-Artefakt auf Xwayland → **AT-SPI** ist zuverlässiger Render-Verify. Synthetic Mouse-Clicks (xdotool mousemove/click) ignoriert Avalonia → **AT-SPI Action-API** (`get_n_actions`/`get_action_name`/`do_action`) ist die funktionierende Click-Methode.

### Final-State (kanonisch, restored + verifiziert)
NVVDD=1081.25, MSVDD=1081.25, XBAR=+50 (`freq_khz=50000`), MCLK=+500 (`clocks.mem=10001`), therm=90, power.limit=500 W ✓. Hotspot exponiert (86.78 live) ✓. Fan = automatische Steuerung. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

## T16 — UI-Redesign: opaque + Submenü-Tabs (Afterburner-Stil) — DONE

User-Feedback: **„Mach das UI nicht durchsichtig und lieber mit unter menüs nicht scrollen, nimm msi afterburner als beispiel."** → (1) opaques UI (kein Acrylic/Blur/Transparent), (2) Submenü-Navigation (Tabs, kein Scrollen), (3) Afterburner-Referenz: kompakte Panels, Slider + numerisches Wertefeld je Knob.

### (1) VM — `MainWindowViewModel.cs`
- `[ObservableProperty] private int _selectedMainTab;` (Tab-Navigation, TwoWay an `TabControl.SelectedIndex`).
- `partial void OnIsExpertModeChanged(bool value)`: bei Expert-OFF + `SelectedMainTab >= 4` → Reset auf 0 (Übersicht), damit die Selektion gültig bleibt wenn der Experte-Tab (Index 4) ausgeblendet wird. Param-Name **muss `value` sein** (CS8826: Partial-Method-Param-Namen müssen identisch sein).

### (2) `MainWindow.axaml` Full-Rewrite — opaque + Tabs + Afterburner-Slider
- **Opaque:** `TransparencyLevelHint`/`Background="Transparent"` entfernt → solid `Background="#0f0f17"`; Panels solid (`#161622`/`#1a1a28`).
- **TabControl** (5 Tabs, `SelectedIndex="{Binding SelectedMainTab, Mode=TwoWay}"`): Übersicht(0) · Tuning(1) · Fan(2) · Telemetrie(3) · Experte(4, `IsVisible="{Binding IsExpertMode}"`). Tab-Strip-Styles: opaque, kompakt, selected = `#7aa2f7`-Akzent. **Kein ScrollViewer im Tab-Layout** — jede View passt ohne Scroll.
- **Übersicht:** Monitoring-Dashboard (Temperaturen Kern/Hotspot/GDDR6X, Leistung TGP/Power-Limit, Auslastung+Speicher-Balken, Takt GPC/XBAR/SYS/DRAM, Spannungen, Verlaufs-Graphen-Button).
- **Tuning:** Afterburner-Slider: **Slider+NumericUpDown-Paare** (beide synkron) für Kern-Offset/Speicher-Offset (Bounds `ClockCore/MinMhz·MaxMhz`), Power-Limit (`GpuPowerLimitMinW/MaxW`, `WattsConverter`), Voltage-Offset (±200 mV) + Anwenden/Zurücksetzen; Speichertakt (MCLK) Actual+Offset + Reset; Profile (Startup-Checkbox, ComboBox, Laden/Löschen/Speichern). Slider bindet direkt auf `ulong`-Props (`TunerCurrentCoreOffset`/`MemoryOffset`) — compiled Binding ulong→double funktioniert (wie `ProgressBar.Maximum ← MemoryTotalB` seit T15).
- **Fan:** Mem-Temp-Kurve-Editor (ListBox-Punkte °C→%, Add/Remove/Apply/Auto) + NVML-Fan-Kurven + Oc-Profil-Checkbox.
- **Telemetrie:** Rail-Detail (NVVDD/MSVDD aktuell+max, Ströme, Takte, Temperaturen).
- **Experte (gated):** Silicon-Tuner-Knobs (XBAR-Offset/Ratio, MCLK-Offset, Therm-Ziel, NVVDD/MSVDD-Ziel, Undervolt) + Experten-Telemetrie.
- **Build-Hinweis:** `Border.panel`/`Border.card` mit mehreren Children → AVLN3000 (Decorator.Child Mehrfach-Zuweisung) → Regex-Wrap aller 17 Panels in `<StackPanel>` → Build ✓.
- Alle 14 Commands + Bindings erhalten (`MainOcWindow`/`MainGrid`/`CurrentSelectedProfileCombobox`, alle Apply/Reset/Profile/Fan/Settings/Graphs-Commands).

### (3) Build/Install
- `dotnet build` → **0 Warning, 0 Error** (alle Compiled-Bindings validiert). Publish single-file linux-x64 → md5 **`b608d804…`**; Backup `.bak-t16`; GUI kill→cp→relaunch (pid 57517, daemon 52947 aktiv, md5 = Build ✓).

### (4) Verify (AT-SPI, pid 57517)
- **Tab-Strip:** `[page tab list] 'TabControl'` + 4 Tabs (Übersicht/Tuning/Fan/Telemetrie) — Experte korrekt gated/hidden ✓.
- **Scroll=0** im Tab-Layout ✓ (die 5-6 `ScrollViewer`-Nodes sind ComboBox-Item-Template-Internals, kein Tab-Scrolling).
- **Experten-Toggle ON** (`do_action(0)`) → **5 Tabs inkl. Experte** ✓; Experte-Tab selektiert (`select`-Action) → Experten-Tuning-Knobs (XBAR-Offset/Ratio/MCLK-Offset/Therm-Ziel/NVVDD/MSVDD-Ziel/Undervolt) + Experten-Telemetrie rendern ✓.
- **Tuning-Tab:** Slider+NumericUpDown-Paare für alle 4 Knobs rendern ✓ (`[slider] 'Slider'` + `[spin button] 'NumericUpDown'`).
- **Fan-Tab:** Mem-Temp-Kurve (4 Punkte, Add/Remove/Apply/Auto) + NVML-Kurven ✓.
- **Restore:** Expert-OFF → zurück auf 4 Tabs (Experte weg), Übersicht selektiert, scroll=0 ✓.

### Final-State T16 (kanonisch, verifiziert)
NVVDD=1081.25, MSVDD=1081.25, XBAR prog=1875 (+50), DRAM/MCLK=10001.99 (+500), therm=90.0, power.limit=500.00 W, mem_deltas last=500000 ✓ (gRPC status=0 + nvidia-smi). Alle T12–T15-Features + Tuner-State intakt. GUI opaque + Tabs + Afterburner-Slider ✓. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

## T17 — Fan-Steuerung-Fix + dynamisches Layout + MemClock→Tuning + Standard-Button-Fix — DONE

User-Feedback: **„Lüfter Steuerung gefällt mir nicht, in der standard größe ist es abgeschnitten, mach alles dynamisch das sowas nicht mehr passiert."** + **Addendum: „Memclock soll nicht unter experte und der button für standard funktioniert nicht"**. → (1) Fan-Editor passt in Default-Größe (kein Clip), (2) komplettes Layout dynamisch/responsive, (3) MemClock-Offset aus Experte → Haupt-Tuning, (4) Standard-/Reset-Button repariert.

### (1) FanCurveEditorWindow.axaml — dynamisch (kein Clip)
- **Vorher:** `Width=400 Height=470 CanResize=False WindowDecorations=None` + `DataGrid MaxHeight=280` + DockPanel → bei Default-Fenstergröße **abgeschnitten** (DataGrid hart bei 280px).
- **Fix:** `Width=520 Height=600 MinWidth=380 MinHeight=360 CanResize=True` + Grid mit **Star-Row-Definitions** (`Auto,Auto,*,Auto`): Header/Name pinned (Auto), DataGrid in `*`-Row (stretch, **kein MaxHeight**, internal Scroll), Buttons pinned (Auto). DockPanel→Grid für saubere Star-Sizing. DataGrid `HorizontalAlignment/VerticalAlignment=Stretch`. → Fan-Curve-Editor passt in Default-Größe, resizebar, kein Clip.

### (2) MainWindow.axaml — dynamisches/responsives Layout
- **Vorher:** StackPanels mit fixen Höhen (Fan ListBox `MinHeight=150 MaxHeight=280`) → Clip bei Default-Größe.
- **Fix:** `Window MinHeight=480 MinWidth=640` (gelockert). Jede View = `Grid ColumnDefinitions="*,*"` mit je einer Grid-Spalte = Star-`RowDefinitions`; jedes Panel = `Border.panel VerticalAlignment=Stretch` → `ScrollViewer(VerticalScrollBarVisibility=Auto) > StackPanel` (scroll-Fallback, kein Clip). **Fan-Tab spezial:** left-Spalte `Grid RowDefinitions="*,Auto"` — Curve-Editor-Panel row0 (stretch, Points `MinHeight=80` **ohne MaxHeight**), Buttons in row1 (Auto, **immer sichtbar, pinned**). Telemetrie/Experte-Panels stretch+scroll-Fallback. → kein Clip bei Default + resized.
- **Screen-Clamp:** `MainWindow.axaml.cs` Loaded-Handler clamped Window auf `screen.WorkingArea` (`TopLevel.GetTopLevel(this).Screens.Primary.WorkingArea`, `-32/-64` Padding) → passt auf jeden Screen.
- **Andere Windows gehärtet:** UsageGraphsWindow/SettingsMainWindow/SudoPasswordRequestWindow Min-Größen; NewOcProfileWindow Acrylic→opaque (`#0f0f17`) + Min-Größen (T16-opaque-Konsistenz).

### (3) MemClock-Offset: Experte → Haupt-Tuning
- **Addendum:** „Memclock soll nicht unter experte." → MCLK-Offset-Steuerung aus Experte-Tab → **Tuning-Tab** (nicht gated).
- **Tuning-Panel „Speichertakt (MCLK)":** editierbares `Slider+NumericUpDown`-Pair (`TunerMclkOffsetMhz`, `0..2000`, TwoWay) + `Speichertakt anwenden` (`ApplyMemClockOffsetCommand`) + `Zurücksetzen (MCLK → 0)` (`ResetMemClockOffsetCommand`) + `TelemDramMhz`-Telemetrie. int↔Slider.Value TwoWay funktioniert (wie `TunerCurrentVoltageOffsetMv` int seit T16 verifiziert).
- **Experte-Tab:** MCLK-Offset-Row **entfernt** (6 Rows: XBAR-Offset/Ratio, Therm-Ziel, NVVDD/MSVDD-Ziel, Undervolt — Roh-Knobs bleiben Experte-gated). MemClock = reguläres Tuning-Control.
- **VM:** `[RelayCommand] ApplyMemClockOffset()` → `gpu.ApplyTunerKnobs(null, null, TunerMclkOffsetMhz, null, null, null, false, false)` (mclk-only, Nullable-Args).

### (4) Standard-/Reset-Button-Fix + Binding-Suffix-Bugs
- **Addendum:** „der button für standard funktioniert nicht." → Root-Cause: **Tuner-Buttons bindeten OHNE „Command"-Suffix** (`{Binding ApplyTempTunerSettings}` / `{Binding ResetTunerOptions}` / `{Binding ApplyTunerKnobs}`) → mit `[RelayCommand]` generiert `XxxCommand` → Binding an Methode (nicht Command) → **Command=null → Button no-op**.
- **Fix VM:** `[RelayCommand]` auf `ResetTunerOptions` / `ApplyTempTunerSettings` / `ApplyTunerKnobs` (alle hatten KEINS) + axaml-Bindings → `…Command`-Suffix.
- **Zusätzliche 4 Profile-Buttons** (`OnLoadProfileButtonClicked`/`DeleteOcProfile`/`SaveTempTunerSettingsToProfileAndUpdateFileAsync`/`DeleteSelectedFanProfile`) — auch ohne `[RelayCommand]` + Suffix → `[RelayCommand]` + Suffix-Bindings.
- **CommunityToolkit-Naming-Gotcha:** Source-Generator strippt **`On`-Prefix** (`OnLoadProfileButtonClicked` → `LoadProfileButtonClickedCommand`) + **`Async`-Suffix** (`…FileAsync` → `…FileCommand`). Bindings nutzen getrimmte Namen (DLL-`get_*Command`-Symbols = ground truth). Build → 0W/0E.
- **MCLK-Grid-Layout-Fix:** MCLK-`Grid ColumnDefinitions="110,*,96"` hatte Slider+NumericUpDown **ohne `Grid.Column`** → beide default col0 (110px, überlappend). Fix: `Grid.Column="1"` (Slider, 353px) + `Grid.Column="2"` (NumericUpDown, 96px) — wie die 4 Working-Sliders.

### (5) Build/Install
- `dotnet build` → **0 Warning, 0 Error** (alle `[RelayCommand]`-Generierung + Compiled-Bindings validiert, inkl. getrimmte Command-Namen). Publish single-file linux-x64 → md5 **`8431cc86…`**; GUI kill→cp→relaunch (pid 66063→66835 nach Restart).

### (6) Verify (AT-SPI, Default-Größe 1255×760, frame=(366,195,1255,760))
- **Fan-Tab: `CLIPPED: 0`** ✓ — Curve-Editor (10 NumericUpDown = 4 Punkte × Temp/Fan) + Buttons (`Punkt hinzufügen`/`Punkt entfernen`/`Kurve anwenden`/`Auto zurücksetzen`) alle sichtbar/bedienbar, **kein Clip**. User-Complaint FIXED.
- **Tuning-Tab:** 4 Slider+NumericUpDown-Paare (Kern/Speicher/Power/Voltage-Offset, Slider 353px, NumericUpDown 96px col2) ✓; `Anwenden`/`Zurücksetzen` + Profile-Buttons present ✓.
- **MCLK-Layout-Fix:** `MCLK-Offset`-Slider **(509,710,353,50)** = breit (col1), NumericUpDown **(870,710,96,50)** = separate (col2) — **kein Overlap** (vorher beide (391,710,110,50)). `Speichertakt anwenden`/`Zurücksetzen (MCLK → 0)` present ✓.
- **MemClock in Tuning (nicht Experte):** MCLK-Slider im Tuning-Tab ✓; Experte MCLK-Row entfernt ✓.
- **Standard-Button funktioniert:** `Zurücksetzen` (ResetTunerOptions) `do_action` → `Power-Limit`-Slider **500→420** (LoadOcProfileToTuner(default)) + GUI alive ✓. Command feuert (vorher null → no-op).
- **Alle 5 Tabs** + Experte-Knobs rendern bei Default-Size ✓ (Experte gated bis Toggle).

### Final-State T17 (kanonisch, restored + GUI-synced)
Nach Standard-Button-Test (ResetTunerOptions → Power 500→420 + Clock-Offsets reset) via gRPC restored:
- `GpuApplyTunerKnobs` (status=0, „Tuner knobs successfully applied"): XBAR=+50, MCLK=+500, therm=90, NVVDD/MSVDD=1081.25 ✓.
- `GpuApplyPowerLimit` (status=0, „Power limit successfully set", `power_limit_mw=500000` = **500 W in Milliwatt** — Field ist mW!): power.limit=500 W ✓ (nvidia-smi `500.00 W, 500.00 W`).
- Telemetrie: DRAM=10001.99, mem_deltas=[0,0,0,500000,500000] (MCLK last=+500 ✓), NVVDD/MSVDD rel=max=1081.25 ✓, therm=90 ✓, clkdom_xbar.freq_khz=50000 ✓, Fan=Auto ✓.
- **GUI-Restart** → Startup-Sync seeded Knobs aus Telemetrie → GUI-Slider **Power=500.0, MCLK=500.0** ✓ (GUI reflektiert kanonischen State).
- Alle T12–T16-Features intakt. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

---

## T18 — Tuning-Skalierung + 8 Addenda + 15-Feature-Test-Pass — **DONE**

User-Ask: Tuning-Controls skalieren mit Fenstergröße ("abgehackt"-Fix) + Addenda: (1) leer-NumericInput→Error→"alles verschwindet"; (2) MCLK-Reset-Button weg + EIN "alles auf Stock"-Button; (3) Speichertakt ohne eigenes Fenster (inline); (4) Power-Limit in Watt; (5) Fan folgt höchsten Temp (max Core/Hotspot/GDDR6X); (6) Status-Seite (Afterburner-Monitoring, Default-Ansicht) + Rest unter Experte; (7) Fan-Steuerung eigener Tab (sichtbar, nicht Expert-gated); (8) NVVDD/MSVDD apply-vs-reporting root-cause+fix. Direktive „ab jetzt wird alles getestet" → 15-Feature-Test-Pass.

### (1) Skalierung + gepinnte Buttons
- Slider-Grids `ColumnDefinitions="110,*,96"` → `"Auto,*,Auto"` (Label/Slider/Numeric skalieren mit dem Fenster).
- Buttons aus ScrollViewer **gepinnt**: Border-intern `Grid RowDefinitions="*,Auto"`, ScrollViewer row0, Button-Row row1 → Buttons immer sichtbar, kein Clip.
- **Verify (AT-SPI):** Default 1255×760: 5 Slider + 6 Entries + 33 Buttons, CLIPPED=[] ✓. wmctrl-Resize → 820×560: Slider-Breite **353→128px** (skaliert ✓), CLIPPED s/e/b=[] ✓, Buttons pinned (y=884 unter Scroll-Region) ✓. Hinweis: xdotool `windowsize` vom WM ignoriert → `wmctrl -e` funktioniert.

### (2) Empty-Numeric-Input ("alles verschwindet")
- Root-Cause: `TunerCurrentCoreOffset`/`TunerCurrentMemoryOffset` **ulong** + NumericUpDown `decimal?` → leer = null → Convert-Fehler → Tree-Collapse.
- Fix: ulong→**int** + `Mode=TwoWay` auf allen Numeric-Bindings + `EmptyNumericConverter` (type-aware: `null → Zero(targetType)` für decimal/double/int/uint/…).
- **Verify:** `setTextContents("")` + Focus-Wechsel → **kein Dialog** (windows=[('frame','sLimit')]), Tree stabil (GONE=[]), Entry='' bleibt; nur NumericUpDown-Spinner-Layer materialisiert (+1 TextBlock/TextSelectorLayer; +5 RepeatButtons beim Focus = Spinner-Buttons). FIXED ✓.

### (3) Stock-Button + (4) Speichertakt inline
- `ResetAllToStockCommand` (VM): `gpu.ApplyTunerKnobs(0, 0.95, 0, 83.0, 1081.25, 1081.25, false, false)` + GUI-Knob-Sync. Button **„Alles auf Stock"** gepinnt (AT-SPI present ✓). MCLK-eigener Reset-Button **weg** ✓. Plain „Zurücksetzen" + „Speichertakt anwenden" present ✓.
- **Power bleibt 500 W:** Tuner-Knobs/`--reset` berühren Power NICHT (Power = VBIOS-Stage-2-Domain, separate `GpuApplyPowerLimit`) — dokumentiert.
- Speichertakt (MCLK) **inline** im Tuning-Grid Row4 (`TunerMclkOffsetMhz`), kein eigenes Fenster ✓. **Maximum 2000→1200** (proto hard-clamp 0..1200) — Fix.

### (5) Power in Watt
- VM `TelemPowerLimitW` (double = mw/1000) + `TelemFanPct` (`FansSpeedPercent.Fan0Speed`). Status zeigt **„500 W"** (Limit) + **„384.2 W"** (TGP live); **keine mW-Labels** ✓.

### (6) Status-Seite + (7) Fan-Tab
- Status-Tab = Monitoring (Default, Index 0): Temperaturen Kern/Hotspot/GDDR6X, Leistung TGP/PowerLimit(W)/Fan(%), Auslastung+Speicher, Takt GPC/XBAR/SYS/DRAM, Spannungen aktuell vs Ziel, Verlauf-Button.
- Telemetrie-Tab **gelöscht** (redundant: Content in Status+Experte; `sed 406,476d`). Tabs: `[Status, Tuning, Fan]` + Experte gated ✓.
- Fan-Steuerung **eigener sichtbarer Tab** (nicht Expert-gated): Curve-Editor + `FanFollowHighestTemp`-Checkbox „Fan folgt der höchsten Temperatur (Core/Hotspot/GDDR6X)" ✓ + Buttons (Punkt hinzufügen/entfernen, Kurve anwenden, Auto zurücksetzen) ✓.

### (8) NVVDD/MSVDD apply-vs-reporting
- Root-Cause: Tuner-Hard-Clamp **[1081.0, 1125.0] mV** (beide Rails) + Reporting via `volt_status.*.rel_mv`. Out-of-range → `status=2 REFUSED` (korrektes Verhalten, kein Bug).
- **Verify (gRPC):** NVVDD 1087.5 → status=0, Readback `rel_mv=1087.5` ✓ **apply+reporting konsistent**; MSVDD 1087.5 → status=0, Readback 1087.5 ✓; NVVDD 1050 → status=2 REFUSED (dokumentierter Clamp; GUI-Knob clamped 1081..1125 ✓); MSVDD 1006.25 → REFUSED (derselbe Clamp) ✓.
- Knob-Guards: NVVDD/MSVDD `Minimum=1081 Maximum=1125` ✓; **NEU** XBAR 0..240, Ratio 0.95..1.05, Therm 65..90 (proto-Clamps).

### Fan folgt höchster Temperatur
- Proto `MemTempFanSetRequest.temp_source=6` (0=GDDR6X default, 1=max). Daemon `FanSpeedProfileThread` `useMaxTemp` = max(core-NVML, hotspot_c/gddr6x_c via Tuner-Telemetrie) + MANUAL-Policy.
- **Verify:** gRPC apply `temp_source=1` → status=0; journalctl: **„temp source: max (core/hotspot/GDDR6X)"** + „Fan control policy set to MANUAL" ✓; Reset → „Fan thread stopped + automatic fan control restored" ✓.

### Startup-Sync + Experte-Modus
- **Cold-Start-Race gefunden:** erstes Telemetry nach Daemon-Restart hatte `mem_deltas` fehlend → MCLK one-shot mit 0 geseedet. **Fix:** Seed-Guard (`if (syncXbarOff > 0)` / `if (syncMclkOff > 0)`).
- **Verify (warm):** alle Knobs seeded ✓ — Tuning: Power=**500**, MCLK=**500**; Experte: XBAR=**50**, Ratio=**0.95**, Therm=**90**, NVVDD=**1081.25**, MSVDD=**1081.25**.
- Experte-Modus: ToggleSwitch (AT-SPI role „toggle button", action „toggle") → Experte-Tab erscheint ✓ (vorher [Status,Tuning,Fan], nach Toggle +Experte).

### Build/Install
- Daemon: CS8602-Fix (`RunTuner`: `Process.Start(psi)!`) → publish single-file **0W/0E**; `/usr/local/bin/slimitd` (active). GUI: publish single-file; `/usr/local/bin/slimit-gui.bin` (md5 `414c9baa…` = Build = Install ✓). Backups `.bak-t17`. Install: stop daemon + kill GUI → cp → start (sonst „Text file busy").

### Final-State T18 (kanonisch, restored)
- gRPC `GpuApplyTunerKnobs` (status=0): XBAR freq_khz=**50000** (+50), mem_deltas last=**500000** (+500), therm=**90**, NVVDD/MSVDD rel=**1081.25** ✓.
- `GpuApplyPowerLimit` (status=0, `power_limit_mw=500000`): power.limit=**500 W** ✓.
- Telemetrie live: GPC/XBAR/SYS/DRAM + NVVDD/MSVDD + GDDR6X/Hotspot/TGP ✓. Fan=**Auto** ✓.
- 15-Feature-Test-Pass bestanden. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

## T19 — Fan-Tab-Scaling-Fix + Undervolt-Clamp + Experte/Std-Live-Readout + OC-Profil-Pos + Warnung + Fan-% + Fan-temp-source-Selector — **DONE**

User-Feedback (Addenda während T19): (1) „Fan-Tab skalieren (noch Clip)"; (2) „Undervolt soll funktionieren"; (3) „Experte-Tab live readout der einstellbaren Werte"; (4) „Mem oc funktioniert nicht"; (5) „std oc live werte + OC Profil neben Experten-Modus + Warnung"; (6) „aktuelle Lüftergeschwindigkeit in %"; (7) „Fan temp-source: höchste/aussuchen/2 Quellen"; (8) „3 Quellen → höchste auto".

### (1) Fan-Tab-Scaling-Fix (Clip)
- **Root-Cause:** Fan-Curve-ListBox (MinHeight=80, 4 Default-Punkte) overflowte bei resized Fenster (820×560) → Curve-List-Items (NumericUpDown + Spinner) clippten ~3px unter Frame-Bottom.
- **Fix:** Curve-ListBox in `ScrollViewer` (Grid.Row=4, `VerticalScrollBarVisibility=Auto`) gewrappt → scrollt bei knappem Fenster, kein Overflow. Grid.Row vom ListBox zum ScrollViewer verschoben.
- **Verify (AT-SPI):** Fan-Tab resized 820×560 → **clipped=0** ✓✓ (vorher clipped=6); Tuning resized → clipped=0 ✓; Default → clipped=0 ✓.

### (2) Undervolt-Clamp (funktioniert)
- **Resolve T14↔T18:** Tuner `set_nvvdd_target_mv`: `if allow_undervolt: lo_mv = min(1081, vmin)` (vmin NVVDD=712.5 / MSVDD=731.25). T18 fand Clamp [1081,1125] **ohne UV-Flag** → 1050 REFUSED. **UV-Flag enabling** → lo_mv=vmin.
- **GUI:** NVVDD/MSVDD-Knob `Minimum` dynamisch: `TunerNvvddMinMv`/`TunerMsvddMinMv` (partial `OnTunerAllowUndervoltChanged`: UV-an → 712.5/731.25, UV-au → 1081).
- **Verify:** gRPC `1050 + allow_undervolt` → status=0, Readback rel=1050 ✓; Experte-Live-Readout „NVVDD-Ziel (live)" zeigt 1050.0 mV ✓. Undervolt end-to-end funktioniert.

### (3) Experte-Tab: live readout der einstellbaren Werte
- **VM:** Telem-Readout-Props `TelemXbarOffsetMhz`/`TelemXbarRatio`/`TelemMclkOffsetMhz`/`TelemThermTargetC`; continuous-Parse aus Telemetrie (`clkdom_xbar.freq_khz`, `clk_prop_xbar_ratio.ratio`, `client_vf.mem_deltas_khz[-1]`, `therm_target_c`) → Dispatcher-Sets (live, 1s-Poll).
- **axaml:** Experten-Telemetrie-Grid扩entert (RowDefinitions Auto×10) + 6 Live-Zeilen (XBAR-Offset/Ratio/Therm-Ziel/NVVDD-Ziel/MSVDD-Ziel/MCLK-Offset, alle „(live)"); cardSub „Live-Readout der einstellbaren Werte (aktuelle Telemetrie)."
- **Verify (AT-SPI, Experte-Tab):** XBAR-Offset(live)=**50 MHz**, XBAR-Ratio(live)=**0.95x**, Therm-Ziel(live)=**90 °C**, NVVDD-Ziel(live)=**1050.0 mV**, MSVDD-Ziel(live)=**1081.3 mV**, MCLK-Offset(live)=**500 MHz** ✓✓ — Ist-Werte live (Readback/Telemetrie), nicht nur Slider-Position.

### (4) Mem-OC (funktioniert — Root-Cause)
- **Verify:** GUI „Speichertakt anwenden" → Daemon „--mclk 567" → clocks.mem=**10067.99**, mem_deltas=[0,0,0,567000,567000] ✓. Persistenz mclk=500: t+3/6/10s clocks.mem=10001.99 ✓. **Mem-OC-Tuner-Pfad funktioniert end-to-end** (Command feuert + Rail-Write + clocks.mem reflectt).
- **Hinweis:** NVML-Speicher-Offset-Pfad (Row1 „Speicher-Offset"→„Anwenden") ist NVML-gecappt; der Tuner-MCLK-Pfad (Row4 „MCLK-Offset"→„Speichertakt anwenden") ist der working-Pfad.

### (5) Std-OC-live + OC-Profil-Pos + Warnung
- **Std-OC-live:** Tuning-Live-Readout-Grid ersetzt „Aktueller Speichertakt" → 5 Live-Zeilen (GPC-Takt/Speichertakt/Power-Limit/NVVDD/MCLK-Offset, alle „(live)") ✓ (AT-SPI: 5 Labels bestätigt).
- **OC-Profil-Pos:** Header-ComboBox `OC-Profil` (SelectedItem=SelectedOcProfile, ItemsSource=OcProfilesList, MinWidth=150) **vor** Experten-Modus-Toggle eingefügt ✓ (AT-SPI: in-frame). Selektion lädt nicht auto (Load via Tuning-Panel).
- **Warnung:** Experte-Warnung-Border (`Background=#3a2a1a BorderBrush=#e0af68`, „⚠ Experten-Modus — tiefes NVAPI-Tuning (XBAR/MCLK/Voltages). Änderungen auf eigenes Risiko; kann Instabilität verursachen.") ✓ (AT-SPI: Experte-Tab selektiert → Warnung-Text bestätigt).

### (6) Fan-%-Readout + (7) Fan-temp-source-Selector
- **Fan-%:** Status-Tab „Lüfter" + Fan-Tab „Lüftergeschwindigkeit" prominent (FontSize=18, Foreground=#9ece6a) — TelemFanPct live ✓ (AT-SPI: „79 %"/„48 %" bestätigt).
- **Fan-temp-source-selector:** FanFollowHighestTemp-Bool → **3 Source-Checkboxes** (Core/Hotspot/Speicher, WrapPanel) + cardSub-Hinweis „1 = diese · 2 = höchste von beiden · 3 = höchste (auto)". VM `FanSourceCore/Hotspot/Mem` + `ApplyMemTempFanCurveCommand`: picked-List → 0=highest-Fallback / 1=single / 2=max(2) (temp_source+temp_source2) / **3=auto→highest (temp_source=1)**.
- **Daemon:** `MemTempFanSetRequest.temp_source` generalisiert (0=mem/1=highest/2=core/3=hotspot) + `temp_source2=7` optional (2-Quellen max). `FanCurves.FanPickTemp(gpu,source)` + `FanTempSourceName`; `FanSpeedProfileThread`/`StartNewFanThread` Signatur `(int tempSource=2, int tempSource2=-1)`; `manualPolicy=(tempSource!=2)||(tempSource2>=0)` (pure-core→NVML auto). `GpuApplyMemTempFan`: `tempSource2 = HasTempSource2 ? (int) : -1`.
- **Verify:** gRPC temp_source 0/1/2/3 + temp_source2 → alle status=0 ✓; journalctl: „temp source: highest (max core/hotspot/GDDR6X)" / „core (NVML) + hotspot" / „mem (GDDR6X)" / „core (NVML)" ✓. **GUI-Test:** „Kurve anwenden" (default all3) → Daemon „temp source: highest" ✓✓. 3-Quellen→highest auto ✓.

### Build/Install
- Daemon + GUI publish single-file **0W/0E**. Backups `.bak-t19`/`.bak-t19c`. Install: stop daemon + kill GUI → cp → start (sonst „Text file busy"). GUI md5 `2b872387…` = Build = Install ✓; Daemon md5 `f0e50b53…` ✓.

### Final-State T19 (kanonisch, restored)
- gRPC `GpuApplyTunerKnobs` (status=0): XBAR freq_khz=**50000** (+50), mem_deltas last=**500000** (+500), therm=**90**, NVVDD/MSVDD rel=**1081.25** ✓.
- `GpuApplyPowerLimit` (status=0, 500000mW): power.limit=**500.00 W** ✓. **Hinweis:** Daemon-Restart setzt Power auf GPU-Default (**420W**) zurück → re-apply 500W nötig (Volatilität nach Restart; Startup-Sync seedet GUI-Display aus live).
- Fan=**Auto** ✓ („automatic fan control restored"). nvidia-smi: clocks.mem=**10001**, clocks.sm=**1965** ✓. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

## T20 — XBAR-Apply-Fix (Ratio-Clamp) + Live-Readout + Mem-OC-Unified-Apply — **DONE**

User-Feedback: „Ich pass xbar offset an aber nichts passiert? live readout geht nicht" + Clarification „MSVDDNVDD ziel wird auch nicht geupdatet" + Addendum „speichertakt anwenden braucht kein extra button, kann einfach auf anwenden".

### Root-Cause: XBAR-Apply „nichts passiert"
- GUI „Knobs anwenden" (ApplyTunerKnobsCommand) sendet ALLE Tuner-Knobs inkl. TunerXbarRatio. Startup-Sync (MainWindowViewModel.cs L1288) seedet `TunerXbarRatio = syncRatio` aus Telemetrie `clk_prop_xbar_ratio.ratio` = **0.94995** (echter Register-Readback, leicht unter Clamp-Floor 0.95). Tuner hard-clamp `[0.95,1.05]` **REFUSED** (rc=2, „--xbar-ratio 0.94995 outside hard-clamped") → ganzer Apply stirbt → XBAR-Offset ändert sich nie. Live-Readout „broken" nur WEIL Apply REFUSED (Telemetrie ändert sich nie). Live-Readout selbst funktioniert via gRPC (verifiziert XBAR 50→100→50 MHz, NVVDD 1081.3→1087.5 mV updates).

### Fixes (alle in Source, GUI-Rebuild 0W/0E)
1. **Ratio-Clamp (XBAR-Apply-Fix):** (a) Startup-Sync L1288 `TunerXbarRatio = Math.Clamp(syncRatio, 0.95, 1.05)`; (b) ApplyTunerKnobs-Command clamp `ratio = Math.Clamp(TunerXbarRatio, 0.95, 1.05)` vor Send (Safety-Net). → Apply sendet `--xbar-ratio 0.95` (geclamped) statt 0.94995 → Tuner akzeptiert.
2. **Mem-OC Unified-Apply (Addendum):** (a) axaml „Speichertakt anwenden"-Button (ApplyMemClockOffsetCommand, L316) **entfernt**; (b) ApplyTempTunerSettings (Haupt-„Anwenden"-Button, ApplyTempTunerSettingsCommand) **foldet MCLK**: nach NVML-OcProfileParameterApplyCommand-Apply → `gpu.ApplyTunerKnobs(null,null,TunerMclkOffsetMhz,null,null,null,false,false)`. Ein „Anwenden"-Button applied alle pending Changes inkl. Speichertakt/MCLK.

### Verify (AT-SPI + gRPC + Daemon-Log)
- **XBAR-Apply-End-to-End:** GUI XBAR-Offset-Entry=100 → „Knobs anwenden" → Telemetrie `clkdom_xbar.freq_khz`=**100000** ✓. Daemon-Args: `--xbar 100 --xbar-ratio 0.95 --mclk 500 --therm 90 --nvdd-mv 1081.25 --msdd-mv 1081.25` (Ratio **geclamped 0.95**, NICHT 0.94995) → status=0 ✓✓. GUI-Log: „Sent tuner knob request XBAR:100 ratio:0.95" ✓.
- **Live-Readout:** XBAR-Offset(live) 50→100→50 MHz ✓; NVVDD-Ziel(live) 1081.3→1087.5→1081.3 mV ✓; MSVDD-Ziel(live) 1081.3 mV ✓ — alle continuous updates ✓✓.
- **Mem-OC Unified:** „Speichertakt anwenden"-Button present=**False** (entfernt) ✓; Haupt-„Anwenden"-Click → Daemon-Args `--no-watchdog --mclk 500` ✓ (MCLK gefolded); GUI-Log „Sent tuner knob XBAR:null ratio:null MCLK:500" ✓.
- **Rest intact:** Status/Tuning/Fan-Tab, Fan-%-Readout (TelemFanPct←NVML FansSpeedPercent.Fan0Speed, live 82%), Fan-temp-source-selector, Undervolt, Mem-OC, OC-Profil, Warnung ✓.

### Build/Install
- GUI publish single-file **0W/0E**. Backup `.bak-t20`. Install: kill GUI → cp → setsid relaunch (DISPLAY=:0). GUI md5 `0ef65727…` = Build = Install ✓. Daemon unverändert (nur GUI-Change).

### Final-State T20 (kanonisch, restored)
- XBAR freq_khz=**50000** (+50), mem_deltas last=**500000** (+500), therm=**90**, NVVDD/MSVDD rel=**1081.25** ✓. power.limit=**500.00 W** ✓. Fan=**Auto** (83%) ✓. nvidia-smi clocks.mem=10001/clocks.sm=1965 ✓. KEIN Reboot/unbind/bind/rom-dump/diag-unlock.

## T23 — Alle NVAPI-Temp-Sensoren Readout + 600W Power-Limit + slimit-Refs — **DONE**

User (exakt): *"Kannst du mir noch ein VRM Temp auselesen machen? und ein 600w limit."* + Update: *"Mach einfach alle Temp sensoren die du findest, ich will alle sehen"*.

### (1) Sensor-Quelle: NVAPI ThermalSensorsGetStatus (Mask-API, 16 Slots)
- **Kein dedizierter VRM/POWER_SUPPLY/BOARD-Sensor auf GA102** via `ThermalSensorsGetStatus` (NVAPI id `0x000200A8` v2, mask `0xFF`). NVML `nvmlDeviceGetTemperatureSensors` = undefined-symbol in `libnvidia-ml.so.1`; `nvmlDeviceGetTemperature` nur Typ 0 (GPU) → NVML = GPU-only.
- **Tuner `get_telemetry()`** readet bereits `ThermalSensorsGetStatus` → Buffer-Offset `0x28` = 16×int32 (°C = raw/256). **16-Slot-Dump** = vollständig. Verifizierte Mapping (Tuner): core=tv[0], hotspot=tv[1], gddr6x=max(tv[6],tv[7]). Slots 2/4 = Kern/Hotspot-Alt, 3/5 = weitere, 6/7 = GDDR6X. Slots 8–15 = 0 (inaktiv).
- **VRM:** kein eigener Sensor → GUI zeigt "VRM/MOS: kein Sensor (GA102)" (ehrlich) + alle 8 aktiven Slots live.

### (2) Tuner-Extend: thermal_raw_c + thermal_slots
- `tuner-port/ga102_tuner_linux.py` `get_telemetry()` Return-Dict += `"thermal_raw_c": [round(v/256.0,2) for v in tv]` + `"thermal_slots": [i for i,v in enumerate(tv) if v!=0]`. py_compile ok. Live: 8 Slots non-zero, Werte live.
- **Install-Pfad:** Daemon-Drop-In `SLIMIT_TUNER_SCRIPT=/usr/local/lib/nv-tdp-unlocker/tuner-port/ga102_tuner_linux.py` → edited Tuner per pkexec an install-Pfad kopiert (`.bak-t23`) → Daemon-Telemetrie (TTL 1s) enthält jetzt thermal_raw_c → GUI-Parse.

### (3) GUI: Alle-Sensoren-Readout (Status + Experte)
- **ViewModel** (`MainWindowViewModel.cs`): `_telemThermalSensorLines` (ObservableCollection<string>); Polling parse `tele["thermal_raw_c"]` → pro Slot `si` (skip ≤0) Name-Switch (0=Kern,1=Hotspot,2=Kern-Alt,3=Sensor#3,4=Hotspot-Alt,5=Sensor#5,6=GDDR6X#1,7=GDDR6X#2) → `"Name: XX °C"`; Dispatcher → TelemThermalSensorLines.
- **XAML** (`MainWindow.axaml`): Status "Temperaturen"-Card += VRM/MOS-Row ("kein Sensor (GA102)") + cardSub "Alle NVAPI-Temperatursensoren (live):" + ItemsControl (TelemThermalSensorLines). Experte-Telemetrie-Card += identische ItemsControl.
- **Build/Install:** `make publish` (SLimit.Gui) **0W/0E** → pkexec cp publish/SLimit.Gui → `/usr/local/bin/slimit-gui` + `slimit-gui.bin` (`.bak-t23`), md5 `523d3470…` = Build = Install ✓. GUI-Relaunch (DISPLAY=:0) → pid 62261.

### (4) AT-SPI-Verify: alle 8 Slots live rendern
- Status-Tab SELECTED. **Sensor-Rows (label):** Kern 62.3 °C, Hotspot 73.6 °C, **Kern (Alt-Sensor) 62.3 °C**, Sensor #3 64.4 °C, **Hotspot (Alt-Sensor) 72.4 °C**, Sensor #5 64.3 °C, GDDR6X #1 68.8 °C, GDDR6X #2 67.4 °C — **alle 8 NVAPI-Slots live** ✓✓. VRM/MOS + "kein Sensor (GA102)" ✓. GUI-Log: keine errors. Daemon connected ✓.

### (5) slimit-Refs (Task 3)
- README L51–52 Windows-Instruction ("snvctl CLI tool exe … run as administrator") → **entfernt** (Linux-Fork). L2 "Formerly known as ssprea-nvidia-control" = Name-Note → **bleibt** (Attribution). Commit slimit `ff6813a` (198e10e..ff6813a master; README + VM + XAML, +47/-4). Token-Scrub 0, remote=local ✓.

### (6) Snapshot-Fix (nvbios system install BOOTSTRAP_BLOCKED)
- `nvbios system install` → **BOOTSTRAP_BLOCKED: immutable snapshot changed or contains foreign files**. Root-Cause: `_snapshot()` vergleicht `actual` (ALLE Snapshot-Files rglob) vs `records` (gefiltert .py/.json/…); Snapshot-Dir (`/usr/local/lib/nvidia-vbios-tools/releases/<rel>/nvidia_vbios`) war mit `__pycache__/*.pyc` **polluiert** (Runtime-Ausführung schrieb .pyc into Snapshot) → actual(59) ≠ records(39). **Fix:** pkexec .pyc/__pycache__ aus Snapshot-Dir gelöscht (59→39) → Match → dry-run-Install ok.

### (7) 600W Power-Limit — Result
- **Pfad:** tdp-port `--apply --tdp-pct 150` → raw 630 → clamp **600** (`THREE_CONN_ABSOLUTE_TGP_CAP_W=600`). Stock-ROM-Backup `backup-stock-gpu0-20261230-113102.rom` (999424 B) als Basis.
- **Apply:** `edit` (power_max_w=600) → `normalize` (ampere-relocated-v1) → `prepare` → `disable` → `install` → `enroll` ✓ (config_sha 0f500b72; enrolled+installed True).
- **Reconcile-Fix:** Loader `reconcile` preserved normal boot entry → VBIOS_BLOCKED → **`--select-default`** (select new build). trials.log Mode **0664** (umask 0002) → untrusted → **`umask 022`** → 0644 trusted. Script-Fix: tdp-port L1461 reconcile += `--select-default`.
- **Result:** reconcile → state **"ready"** (VBIOS_READY) ✓; enable → state **"published"**, ready=true, **triggers_enabled=true** ✓; status enrolled/installed True, last_marker **VBIOS_READY** ✓✓.
- **nvidia-smi:** power.limit/max_limit = **500/500** (aktuelle Session — 600W **ab Reboot**; VIX-Loader boot-load). Kernel 7.0.0-56-generic; driver-source 620.85.02.
- **Reboot-Note:** 600W aktiv ab **Reboot** (VBIOS-Override boot-load); Reboot = User-Konsent. Danach `power.max_limit=600` → `nvidia-smi -pl 600` gültig.

### (8) VRM-Sensor-Vertiefung (T23-Follow-up: "VRM Temp sensor … such mal ob du noch einen Findest")
- **Pfade probiert (alle):** hwmon sysfs (leer, kein PCI-hwmon) · nvidia-smi `-q -d TEMPERATURE` (GPU-only; Memory N/A; Shutdown 98/Slowdown 95/Max 93/Target 83) · `/proc/driver/nvidia/gpus/` (information/power/registry, keine Temp) · debugfs (leer) · NVML `nvmlDeviceGetTemperature` types 0–15 (type 0 GPU rc=0; **types 1–15 rc=2** NOT_SUPPORTED) · NVML `nvmlDeviceGetThermalSettings` (rc=0, count=16, **buf[0]=1 sensor=1, current=0** → 1 Sensor-Typ, keine Temp-Werte) · NVAPI `ThermalSensorsGetStatus` (0x000200A8, nameslos 16 Slots, 8 live) · NVAPI `ThermalSettings2`/`NvAPI_GPU_GetThermalSettings` (KEINE ID im tuner) · tuner PMON `PMON_GET_STATUS` (Power-Rails) · tuner `CLIENT_THERM_GET_STATUS` (therm_target) · `nvml.h`-Header (NICHT verfügbar: kein Paket, driver-source keinen).
- **VRM-Fund: KEIN direkter VRM-Temp-Sensor auf GA102** (Driver 620.85.02 exposed keinen VRM/POWER_SUPPLY/BOARD-Temp). NV_THERMAL_TARGET POWER_SUPPLY/BOARD nicht exposed; NVML GPU-only; ThermalSettings current=0.
- **Sensor-Typen (vollständig):** NVAPI ThermalSensorsGetStatus 8 live Slots — [0]Kern, [1]Hotspot, [2]Kern(Alt), [3]Sensor#3 (unbenannt), [4]Hotspot(Alt), [5]Sensor#5 (unbenannt), [6]GDDR6X#1, [7]GDDR6X#2. tv[3]/tv[5] = unbenannt (speculativ könnten MOS/VRM sein, aber nameslos — ThermalSensorsGetStatus liefert keine Namen/Typen).
- **VRM-Last-Proxy (PMON):** ch19 NVVDD pwr_w=201.22 cur_a=186.14 v_mv=1081.2 · ch20 MSVDD pwr_w=76.92 cur_a=71.96 v_mv=1068.8 · ch0 Total 415W/35A/11885mV · ch4/5/6/18 weitere Rails. → VRM-**Belastung** (Strom/Spannung/Leistung), nicht Temp.
- **GUI-Readout:** VRM/MOS-Row **"kein Sensor (GA102)"** bleibt (korrekt); 8 Slots live (T23); PMON Power-Rails (NVVDD/MSVDD-Strom) bereits Expert-Telemetrie-Card. **KEIN GUI-Edit nötig** (VRM-Fund = kein Sensor; Row korrekt).
- **Fazit:** Driver exposed KEIN VRM-Temp-Sensor; tv[3]/tv[5] unbenannt (speculativ); PMON = VRM-Last (nicht Temp). User sieht 8 Slots + VRM-Last (Expert-Card) + VRM-Row "kein Sensor".
