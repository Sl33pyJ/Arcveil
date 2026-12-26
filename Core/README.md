# Shared headphone renderer

Adapted from Recall at `78b91e86d5ad261bec81dbd4e73d569fecc3d657`. Upstream source and licenses are retained in `Upstream`. See [NOTICE](NOTICE.txt).

`Spatial.c` provides independent renderer instances with immutable shared head measurements. Configuration builds filters away from the render callback, publishes them atomically and crossfades for 35 ms. The callback retires old states for later reclamation without allocating or taking a lock. A manager must have one render thread and one serialized configuration thread. Destroy it only after both stop.

Input supports interleaved stereo or 7.1 in FL, FR, FC, LFE, BL, BR, SL, SR order. Live Arcveil routes currently supply stereo. The rotating knock generator supplies discrete surround channels and does not demonstrate recovered rear information from a stereo source.

The reference model runs at 48 kHz. Other rates use adapted impulse responses and delay lengths. The reference equivalence test applies at 48 kHz only. Instance isolation, live configuration and finite-output checks also cover 44.1, 96 and 192 kHz.

```sh
mkdir -p build
clang -std=c11 -D_DEFAULT_SOURCE -O3 -fopenmp-simd Core/tests/reference.c -o build/head-reference
clang -std=c11 -D_DEFAULT_SOURCE -O3 -fopenmp-simd Core/tests/test.c Core/Spatial.c -o build/head-test
build/head-reference Core/Data/kemar.head > build/reference.f32
build/head-test Core/Data/kemar.head --reference > build/actual.f32
build/head-test Core/Data/kemar.head
```

On Linux add `-lm -lpthread` to the compiler commands. Compare the float32 files numerically with a tolerance of 0.000001, rather than expecting binary equality across compiler targets. The macOS arm64 test measured maximum absolute difference 0.00000006333 for the supplied 20,000-frame multichannel sequence. This verifies the calculation, not subjective headphone fit or capture latency.
