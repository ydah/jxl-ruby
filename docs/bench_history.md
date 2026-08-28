# Benchmark history

Apple Silicon, Ruby 4.0.0 with YJIT. Times are best-effort local measurements.

| Date | Case | Seconds | MP/s | Change |
|---|---|---:|---:|---|
| 2026-08-28 | alpha_triangles | 12.797 | 0.082 | Baseline |
| 2026-08-28 | grayscale | 1.258 | 0.032 | Baseline |
| 2026-08-28 | lz77_flower | 3.312 | 0.061 | Baseline |
| 2026-08-28 | alpha_triangles | 5.292 | 0.198 | Allocation-free neighbour lookup |
| 2026-08-28 | grayscale_public_university | 141.070 | 0.033 | Single-pass grayscale restoration filters |
