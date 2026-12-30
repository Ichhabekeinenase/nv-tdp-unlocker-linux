#!/usr/bin/env python3
"""Read-only NVAPI ID-resolution + GET-chain test for ga102_tuner_linux.py (Linux port).

Chain: INITIALIZE -> ENUM -> ALL_CLOCKS_PRIV -> CLKDOM_GET_CONTROL -> CLIENT_VF_GET_STATUS
       -> VOLT_RAILS_GET_STATUS -> THERM_GET_STATUS. Optional volatile setter test at the end.
"""
import ctypes
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ga102_tuner_linux as T

ALL_IDS = [
    ("INITIALIZE",                T.NVAPI_INITIALIZE),
    ("ENUM_PHYSICAL_GPUS",        T.NVAPI_ENUM_PHYSICAL_GPUS),
    ("ALL_CLOCKS_PRIV",           T.NVAPI_ALL_CLOCKS_PRIV),
    ("CLK_MEASURE_FREQ (tuner)",  T.NVAPI_CLK_MEASURE_FREQ),
    ("CLKDOM_GET_CONTROL",        T.NVAPI_CLKDOM_GET_CONTROL),
    ("CLKDOM_SET_CONTROL",        T.NVAPI_CLKDOM_SET_CONTROL),
    ("CLK_PROP_RELS_GET (tuner)", T.NVAPI_CLK_PROP_RELS_GET_CONTROL),
    ("CLK_PROP_RELS_SET (tuner)", T.NVAPI_CLK_PROP_RELS_SET_CONTROL),
    ("CLIENT_VF_GET_INFO",        T.NVAPI_CLIENT_VF_GET_INFO),
    ("CLIENT_VF_GET_STATUS",      T.NVAPI_CLIENT_VF_GET_STATUS),
    ("CLIENT_VF_GET_CONTROL",     T.NVAPI_CLIENT_VF_GET_CONTROL),
    ("CLIENT_VF_SET_CONTROL",     T.NVAPI_CLIENT_VF_SET_CONTROL),
    ("VOLT_RAILS_GET (tuner)",    T.NVAPI_VOLT_RAILS_GET_STATUS),
    ("VOLT_RAILS_GET (LACT)",     T.LACT_VOLT_RAILS_GET_STATUS),
    ("VOLT_RAILS_GETCTL (tuner)", T.NVAPI_VOLT_RAILS_GET_CONTROL),
    ("VOLT_RAILS_GETCTL (LACT)",  T.LACT_VOLT_RAILS_GET_CONTROL),
    ("VOLT_RAILS_SET (tuner)",    T.NVAPI_VOLT_RAILS_SET_CONTROL),
    ("VOLT_RAILS_SET (LACT)",     T.LACT_VOLT_RAILS_SET_CONTROL),
    ("THERM_GET_STATUS (tuner)",  T.NVAPI_CLIENT_THERM_GET_STATUS),
    ("THERM_SET_STATUS (tuner)",  T.NVAPI_CLIENT_THERM_SET_STATUS),
    ("THERM_SENSORS_STATUS",      T.NVAPI_THERM_SENSORS_STATUS),
    ("PMON_GET_STATUS (tuner)",   T.NVAPI_PMON_GET_STATUS),
    ("CLIENT_VOLT_GET (tuner)",   T.NVAPI_CLIENT_VOLT_GET_STATUS),
    ("POWER_POLICY_INFO (tuner)", T.NVAPI_POWER_POLICY_GET_INFO),
]


def main():
    tuner = T.GA102SiliconTuner()  # full ported init path: lib load, ID fallback, INITIALIZE, ENUM
    print(f"NVAPI lib loaded : {getattr(tuner.dll, '_name', '?')}")
    print(f"GPU handle       : {tuner.gpu}")

    print("\n=== ID resolution table (nvapi_QueryInterface, NULL = not exported) ===")
    for name, fid in ALL_IDS:
        p = tuner.qi(fid)
        print(f"  {'OK  ' if p else 'NULL'} 0x{fid:08X}  {name}")
    print(f"Resolved by port : {sorted(f'0x{f:08X}' for f in tuner._resolved)}")

    print("\n=== GET chain (rc + echoed struct version) ===")
    b = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
    struct.pack_into("<I", b, 0, 0x00020484)
    rc = tuner._f_allclk(tuner.gpu, b)
    ver_e = struct.unpack_from("<I", b, 0)[0]
    print(f"ALL_CLOCKS_PRIV v2      : rc={rc}, echo ver=0x{ver_e:08X}")
    if rc == 0:
        w = struct.unpack_from("<288I", b, 4)
        for name, dom in T.PRIV_DOMAINS:
            print(f"    {name:5s} prog={w[dom*2]/1000.0:8.1f} MHz  meas={w[64+dom*7]/1000.0:8.1f} MHz")

    if tuner._f_meas:
        mb = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
        struct.pack_into("<III", mb, 0, 0x0001000C, 1, 0)
        rc = tuner._f_meas(tuner.gpu, mb)
        khz = struct.unpack_from("<I", mb, 8)[0]
        print(f"CLK_MEASURE_FREQ dom=1 : rc={rc}, khz={khz}")
    else:
        print("CLK_MEASURE_FREQ dom=1 : unavailable (opt degradation)")

    for idx, label in ((T.CLKDOM_XBAR_IDX, "XBAR"), (T.CLKDOM_DRAM_IDX, "DRAM")):
        b = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
        struct.pack_into("<I", b, 0, T.CLKDOM_VER)
        struct.pack_into("<I", b, T.CLKDOM_MASK_OFF, 1 << idx)
        rc = tuner._f_cd_get(tuner.gpu, b)
        ver_e = struct.unpack_from("<I", b, 0)[0]
        msk_e = struct.unpack_from("<I", b, T.CLKDOM_MASK_OFF)[0]
        print(f"CLKDOM_GET {label:4s}       : rc={rc}, echo ver=0x{ver_e:08X} mask=0x{msk_e:X}")
        if rc == 0:
            base = T.CLKDOM_HDR + idx * T.CLKDOM_STRIDE
            mode = struct.unpack_from("<I", b, base + T.CLKDOM_MODE_OFF)[0]
            freq = struct.unpack_from("<i", b, base + T.CLKDOM_FREQ_OFF)[0]
            print(f"    mode={mode} (AMPERE={T.CLKDOM_MODE_AMPERE}), freq_khz={freq}")

    m = tuner._client_vf_mask()
    bs = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
    struct.pack_into("<I", bs, 0, 0x00011C28)
    for k in range(32):
        bs[4 + k] = m[k]
    rc = tuner._f_vfs(tuner.gpu, bs)
    ver_e = struct.unpack_from("<I", bs, 0)[0]
    print(f"CLIENT_VF_GET_STATUS    : rc={rc}, echo ver=0x{ver_e:08X}")

    for tag, fid in (("tuner 0x5D0634EE", T.NVAPI_VOLT_RAILS_GET_STATUS),
                     ("LACT  0x465F9BCF", T.LACT_VOLT_RAILS_GET_STATUS)):
        p = tuner.qi(fid)
        if not p:
            print(f"VOLT_RAILS_GET {tag} : NULL (not exported)")
            continue
        fn = ctypes.CFUNCTYPE(ctypes.c_int32, ctypes.c_void_p, ctypes.c_void_p)(p)
        b = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
        struct.pack_into("<II", b, 0, 0x00021620, 0x3)
        rc = fn(tuner.gpu, b)
        ver_e = struct.unpack_from("<I", b, 0)[0]
        print(f"VOLT_RAILS_GET {tag} : rc={rc}, echo ver=0x{ver_e:08X}")
        if rc == 0:
            for idx, name in ((0, "NVVDD"), (1, "MSVDD")):
                w = struct.unpack_from("<9I", b, 0xA0 + idx * 0xAC)
                print(f"    {name}: curr={w[1]/1000.0:.2f} rel={w[2]/1000.0:.2f} max={w[5]/1000.0:.2f} mV")

    bt = ctypes.create_string_buffer(T.SAFE_BUF_SZ)
    struct.pack_into("<II", bt, 0, 0x000200A8, 0xFF)
    rc = tuner._f_tsens(tuner.gpu, bt)
    ver_e = struct.unpack_from("<I", bt, 0)[0]
    print(f"THERM_SENSORS_STATUS    : rc={rc}, echo ver=0x{ver_e:08X}")
    if rc == 0:
        tv = struct.unpack_from("<16i", bt, 0x28)
        print(f"    core={tv[0]/256.0:.2f}C hotspot={tv[1]/256.0:.2f}C gddr6x={max(tv[6], tv[7])/256.0:.2f}C")

    xp = tuner.get_xbar_prop_ratio()
    print(f"CLK_PROP_RELS_GET       : {'unavailable (opt degradation)' if xp is None else xp}")

    print("\n=== get_full_status() end-to-end (read-only) ===")
    try:
        st = tuner.get_full_status()
        T.print_status(st)
    except Exception as exc:
        print(f"FULL STATUS FAILED: {exc}")

    print("\n=== volatile setter test: XBAR clkdom +5 MHz -> revert 0 ===")
    try:
        r1 = tuner.set_xbar_offset_mhz(5)
        print(f"SET +5 MHz: {r1}")
        r2 = tuner.set_xbar_offset_mhz(0)
        print(f"REVERT 0  : {r2}")
    except Exception as exc:
        print(f"SETTER FAILED: {exc}")

    return 0


if __name__ == "__main__":
    sys.exit(main())
