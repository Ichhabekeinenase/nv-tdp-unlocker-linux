#!/usr/bin/env python3
"""BF16/cuBLAS stability stress: repeated large matmuls for ~90s."""
import time
import cupy as cp

DURATION_S = 90
N = 2048  # GPU memory nearly full (ninfer-serve holds model); keep footprint small

def main():
    a = cp.ones((N, N), dtype=cp.bfloat16)
    b = cp.ones((N, N), dtype=cp.bfloat16)
    print(f"device: {cp.cuda.runtime.getDeviceProperties(0)['name']}")
    print(f"bf16 matmul {N}x{N}, duration {DURATION_S}s")
    t0 = time.monotonic()
    iters = 0
    # warmup (also proves bf16 path works)
    c = a @ b
    cp.cuda.stream.get_current_stream().synchronize()
    while time.monotonic() - t0 < DURATION_S:
        c = a @ b
        iters += 1
        if iters % 20 == 0:
            cp.cuda.stream.get_current_stream().synchronize()
    cp.cuda.stream.get_current_stream().synchronize()
    dt = time.monotonic() - t0
    flops = 2 * N**3 * iters / dt
    print(f"iters={iters} elapsed={dt:.1f}s effective={flops/1e12:.1f} TFLOP/s (bf16)")
    print(f"checksum={float(cp.sum(c)):.1f} (expect ~{N})")
    print("RESULT: OK no CUDA error")

if __name__ == "__main__":
    main()