# Smart Switch Benchmark Results

Scheduling modes: Round Robin and Adaptive.

## Overall Performance

| Workload | Mode | Packets | Completion cycles | Mean latency | P95 | P99 | Max latency | Bandwidth (bits/cycle) | Utilization (%) |
|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| uniform | rr | 400 | 2955 | 974.73 | 2079 | 2135 | 2149 | 73.833 | 57.68 |
| uniform | adaptive | 400 | 2834 | 962.73 | 1804 | 1975 | 2051 | 76.985 | 60.14 |
| hotspot | rr | 400 | 5047 | 2340.70 | 3965 | 4249 | 4285 | 44.839 | 35.03 |
| hotspot | adaptive | 400 | 5047 | 2349.55 | 3961 | 4249 | 4285 | 44.839 | 35.03 |
| mixed | rr | 400 | 3715 | 1585.38 | 2701 | 2837 | 2907 | 61.554 | 48.09 |
| mixed | adaptive | 400 | 3818 | 1616.56 | 2792 | 2956 | 2991 | 59.893 | 46.79 |

## QoS Latency Statistics

| Workload | Mode | QoS | Packets | Mean latency | P95 | P99 | Maximum |
|---|---|---:|---:|---:|---:|---:|---:|
| uniform | rr | 0 | 158 | 993.47 | 2083 | 2139 | 2149 |
| uniform | rr | 1 | 118 | 934.28 | 1990 | 2129 | 2139 |
| uniform | rr | 2 | 89 | 951.65 | 1968 | 2091 | 2091 |
| uniform | rr | 3 | 35 | 1085.14 | 2091 | 2102 | 2102 |
| uniform | adaptive | 0 | 158 | 986.65 | 1809 | 1920 | 1988 |
| uniform | adaptive | 1 | 118 | 896.51 | 1804 | 1978 | 2051 |
| uniform | adaptive | 2 | 89 | 969.04 | 1857 | 1973 | 1973 |
| uniform | adaptive | 3 | 35 | 1061.91 | 1975 | 2025 | 2025 |
| hotspot | rr | 0 | 167 | 2302.49 | 3898 | 4155 | 4241 |
| hotspot | rr | 1 | 129 | 2431.83 | 4012 | 4279 | 4285 |
| hotspot | rr | 2 | 70 | 2097.66 | 3792 | 4182 | 4182 |
| hotspot | rr | 3 | 34 | 2683.00 | 4115 | 4249 | 4249 |
| hotspot | adaptive | 0 | 167 | 2314.99 | 3939 | 4203 | 4245 |
| hotspot | adaptive | 1 | 129 | 2446.40 | 3963 | 4279 | 4285 |
| hotspot | adaptive | 2 | 70 | 2104.59 | 3768 | 4214 | 4214 |
| hotspot | adaptive | 3 | 34 | 2656.21 | 4179 | 4249 | 4249 |
| mixed | rr | 0 | 165 | 1545.67 | 2651 | 2837 | 2839 |
| mixed | rr | 1 | 119 | 1544.11 | 2653 | 2749 | 2841 |
| mixed | rr | 2 | 79 | 1719.63 | 2783 | 2907 | 2907 |
| mixed | rr | 3 | 37 | 1608.51 | 2835 | 2849 | 2849 |
| mixed | adaptive | 0 | 165 | 1586.56 | 2770 | 2956 | 2970 |
| mixed | adaptive | 1 | 119 | 1565.66 | 2769 | 2950 | 2991 |
| mixed | adaptive | 2 | 79 | 1763.49 | 2869 | 2961 | 2961 |
| mixed | adaptive | 3 | 37 | 1600.27 | 2950 | 2963 | 2963 |

## Methodology

- Identical packet traces are used for both modes.
- Latency is measured from offered release to final accepted output word.
- All output receivers remain ready.
- Percentiles use the nearest-rank definition.
- Hardware frequency and area require synthesis analysis.
