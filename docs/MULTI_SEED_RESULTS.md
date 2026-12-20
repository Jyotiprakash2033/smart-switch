# Multi-Seed Smart Switch Benchmark

Each row reports the mean across the tested random seeds.

| Traffic | Gap | Profile | Runs | Completion cycles | Total latency | Source waiting | Internal latency | Bandwidth (bits/cycle) |
|---|---:|---|---:|---:|---:|---:|---:|---:|
| uniform | 8 | rr | 3 | 2629.67 | 838.36 | 783.16 | 55.21 | 79.266 |
| uniform | 8 | adaptive | 3 | 2641.33 | 845.10 | 788.94 | 56.16 | 78.650 |
| uniform | 8 | balanced | 3 | 2615.67 | 860.90 | 805.14 | 55.76 | 79.607 |
| uniform | 8 | priority | 3 | 2618.00 | 872.21 | 816.02 | 56.19 | 79.558 |
| uniform | 32 | rr | 3 | 3322.67 | 75.31 | 34.64 | 40.67 | 63.829 |
| uniform | 32 | adaptive | 3 | 3330.33 | 84.64 | 42.48 | 42.17 | 63.674 |
| uniform | 32 | balanced | 3 | 3322.67 | 79.58 | 38.29 | 41.29 | 63.829 |
| uniform | 32 | priority | 3 | 3321.33 | 85.17 | 42.97 | 42.20 | 63.855 |
| hotspot | 8 | rr | 3 | 5113.67 | 2230.17 | 2119.20 | 110.96 | 42.778 |
| hotspot | 8 | adaptive | 3 | 5104.67 | 2230.00 | 2118.18 | 111.82 | 42.851 |
| hotspot | 8 | balanced | 3 | 5099.33 | 2234.41 | 2122.54 | 111.88 | 42.899 |
| hotspot | 8 | priority | 3 | 5134.00 | 2237.43 | 2127.91 | 109.52 | 42.614 |
| hotspot | 32 | rr | 3 | 5202.33 | 1081.25 | 967.90 | 113.34 | 43.128 |
| hotspot | 32 | adaptive | 3 | 5219.67 | 1078.86 | 964.89 | 113.97 | 42.979 |
| hotspot | 32 | balanced | 3 | 5219.67 | 1078.53 | 968.47 | 110.06 | 42.988 |
| hotspot | 32 | priority | 3 | 5235.67 | 1079.98 | 972.74 | 107.24 | 42.861 |
| mixed | 8 | rr | 3 | 3743.33 | 1513.36 | 1431.31 | 82.05 | 58.755 |
| mixed | 8 | adaptive | 3 | 3801.67 | 1521.22 | 1440.92 | 80.30 | 57.838 |
| mixed | 8 | balanced | 3 | 3856.67 | 1517.24 | 1436.95 | 80.29 | 57.030 |
| mixed | 8 | priority | 3 | 3814.00 | 1531.35 | 1450.45 | 80.91 | 57.705 |
| mixed | 32 | rr | 3 | 3870.33 | 398.28 | 320.58 | 77.70 | 56.596 |
| mixed | 32 | adaptive | 3 | 3907.00 | 412.73 | 332.23 | 80.50 | 56.044 |
| mixed | 32 | balanced | 3 | 3878.33 | 419.81 | 337.62 | 82.19 | 56.480 |
| mixed | 32 | priority | 3 | 3925.33 | 420.00 | 341.94 | 78.06 | 55.824 |

## Methodology

- Identical traces for all profiles within each experiment.
- All packets validated against the input trace.
- Internal latency measured from accepted header to completion.
- Source waiting measured from offered arrival to accepted header.
- Reported P95 and P99 aggregates are means of per-run percentiles.
- Bandwidth expressed in bits per simulation clock cycle.
