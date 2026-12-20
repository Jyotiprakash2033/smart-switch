"""
===============================================================================
Adaptive Smart Switch - Automated Multi-Workload Benchmark Runner
===============================================================================
Compiles the RTL benchmark and evaluates scheduling policies across multiple
traffic distributions, random seeds, and offered traffic injection rates.

FEATURES:
    - Automatic RTL compilation
    - Reproducible multi-seed traffic generation
    - Multiple offered traffic injection rates
    - Round-robin and programmable adaptive scheduling profiles
    - Packet-level workload consistency validation
    - Source waiting and internal latency analysis
    - Aggregated CSV and Markdown performance reports

DESIGN NOTES:
    - Every scheduling profile receives the same workload trace.
    - Benchmark logs and packet-level results are retained under build/.
    - Aggregate reports are generated under docs/.
    - Failed simulations terminate the benchmark sweep immediately.
===============================================================================
"""

import argparse
import csv
import math
import subprocess
import sys

from collections import defaultdict
from pathlib import Path
from statistics import fmean


# =============================================================================
# PROJECT CONFIGURATION
# =============================================================================

ROOT = Path(__file__).resolve().parent.parent

RTL_FILES = [
    "src/stream_fifo.v",
    "src/stream_packet_parser.v",
    "src/virtual_output_queues.v",
    "src/adaptive_scheduler.v",
    "src/crossbar_switch.v",
    "src/performance_monitor.v",
    "src/smart_switch_top.v"
]

PROFILES = {
    "rr": (0, 2, 0, 1),
    "adaptive": (1, 2, 0, 1),
    "balanced": (1, 4, 1, 1),
    "priority": (1, 5, 2, 1)
}


# =============================================================================
# COMMAND EXECUTION
# =============================================================================

def execute(command, log_path=None):

    result = subprocess.run(
        command,
        cwd=ROOT,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT
    )

    if log_path is not None:

        (ROOT / log_path).write_text(
            result.stdout,
            encoding="utf-8"
        )

    if result.returncode != 0:

        print(result.stdout)

        raise RuntimeError(
            f"Command failed: {' '.join(command)}"
        )

    return result.stdout


# =============================================================================
# RTL COMPILATION
# =============================================================================

def compile_benchmark():

    print("Compiling RTL benchmark...")

    execute([
        "iverilog",
        "-g2012",
        "-I", "src",
        "-s", "benchmark_tb",
        "-o", "build/benchmark_tb.vvp",
        *RTL_FILES,
        "tb/benchmark_tb.v"
    ])

    print("RTL compilation successful.")


# =============================================================================
# TRAFFIC TRACE VALIDATION
# =============================================================================

def load_trace(path):

    lines = (ROOT / path).read_text().splitlines()

    packet_count = int(lines[0])

    packets = {}

    for packet_id, line in enumerate(lines[1:]):

        arrival, src, dest, qos, length, base = line.split()

        packets[packet_id] = {
            "release_cycle": int(arrival),
            "source": int(src),
            "destination": int(dest),
            "qos": int(qos),
            "length_bytes": int(length)
        }

    if len(packets) != packet_count:

        raise ValueError("Trace packet count mismatch")

    return packets


# =============================================================================
# RESULT VALIDATION
# =============================================================================

def load_results(path, expected, mode):

    packets = {}

    with (ROOT / path).open(newline="") as file:

        for raw_row in csv.DictReader(file):

            row = {
                key: int(value)
                for key, value in raw_row.items()
            }

            packet_id = row["packet_id"]

            if packet_id in packets:

                raise ValueError("Duplicate packet ID")

            if packet_id not in expected:

                raise ValueError("Unexpected packet ID")

            if row["mode"] != mode:

                raise ValueError("Scheduling mode mismatch")

            for field, value in expected[packet_id].items():

                if row[field] != value:

                    raise ValueError(
                        f"Packet metadata mismatch: {field}"
                    )

            source_wait = (
                row["header_accept_cycle"]
                - row["release_cycle"]
            )

            switch_latency = (
                row["completion_cycle"]
                - row["header_accept_cycle"]
                + 1
            )

            if (
                source_wait < 0
                or switch_latency <= 0
                or row["source_wait_cycles"] != source_wait
                or row["switch_latency_cycles"] != switch_latency
                or row["latency_cycles"] != source_wait
                + switch_latency
            ):

                raise ValueError(
                    "Invalid packet latency decomposition"
                )

            packets[packet_id] = row

    if set(packets) != set(expected):

        raise ValueError("Missing delivered packets")

    return list(packets.values())


# =============================================================================
# PERFORMANCE STATISTICS
# =============================================================================

def percentile(values, percent):

    ordered = sorted(values)

    index = math.ceil(
        len(ordered) * percent / 100
    ) - 1

    return ordered[max(0, index)]


def calculate_metrics(rows):

    latencies = [
        row["latency_cycles"]
        for row in rows
    ]

    internal = [
        row["switch_latency_cycles"]
        for row in rows
    ]

    completion_cycles = max(
        row["completion_cycle"]
        for row in rows
    ) + 1

    payload_bytes = sum(
        row["length_bytes"]
        for row in rows
    )

    words = sum(
        (row["length_bytes"] + 3) // 4
        for row in rows
    )

    qos3 = [
        row["latency_cycles"]
        for row in rows
        if row["qos"] == 3
    ]

    return {
        "packets": len(rows),
        "payload_bytes": payload_bytes,
        "completion_cycles": completion_cycles,
        "mean_latency": fmean(latencies),
        "mean_source_wait": fmean(
            row["source_wait_cycles"]
            for row in rows
        ),
        "mean_internal_latency": fmean(internal),
        "p95_latency": percentile(latencies, 95),
        "p99_latency": percentile(latencies, 99),
        "p95_internal_latency": percentile(internal, 95),
        "bandwidth_bits_per_cycle":
            8 * payload_bytes / completion_cycles,
        "fabric_utilization_pct":
            100 * words / (4 * completion_cycles),
        "qos3_mean_latency":
            fmean(qos3) if qos3 else None
    }


# =============================================================================
# CSV REPORT GENERATION
# =============================================================================

def write_csv(path, rows):

    with (ROOT / path).open(
        "w",
        newline="",
        encoding="utf-8"
    ) as file:

        writer = csv.DictWriter(
            file,
            fieldnames=list(rows[0])
        )

        writer.writeheader()
        writer.writerows(rows)


# =============================================================================
# MULTI-SEED AGGREGATION
# =============================================================================

def aggregate_results(results):

    groups = defaultdict(list)

    for row in results:

        key = (
            row["pattern"],
            row["gap"],
            row["profile"]
        )

        groups[key].append(row)

    aggregated = []

    for (pattern, gap, profile), rows in groups.items():

        record = {
            "pattern": pattern,
            "gap": gap,
            "profile": profile,
            "runs": len(rows)
        }

        for field in [
            "completion_cycles",
            "mean_latency",
            "mean_source_wait",
            "mean_internal_latency",
            "p95_latency",
            "p99_latency",
            "p95_internal_latency",
            "bandwidth_bits_per_cycle",
            "fabric_utilization_pct",
            "qos3_mean_latency"
        ]:

            values = [
                row[field]
                for row in rows
                if row[field] is not None
            ]

            record[field] = (
                fmean(values) if values else None
            )

        aggregated.append(record)

    return aggregated


# =============================================================================
# MARKDOWN REPORT GENERATION
# =============================================================================

def write_markdown(rows):

    lines = [
        "# Multi-Seed Smart Switch Benchmark",
        "",
        "Each row reports the mean across the tested random seeds.",
        "",
        "| Traffic | Gap | Profile | Runs | Completion cycles | "
        "Total latency | Source waiting | Internal latency | "
        "Bandwidth (bits/cycle) |",
        "|---|---:|---|---:|---:|---:|---:|---:|---:|"
    ]

    for row in rows:

        lines.append(
            f"| {row['pattern']} "
            f"| {row['gap']} "
            f"| {row['profile']} "
            f"| {row['runs']} "
            f"| {row['completion_cycles']:.2f} "
            f"| {row['mean_latency']:.2f} "
            f"| {row['mean_source_wait']:.2f} "
            f"| {row['mean_internal_latency']:.2f} "
            f"| {row['bandwidth_bits_per_cycle']:.3f} |"
        )

    lines.extend([
        "",
        "## Methodology",
        "",
        "- Identical traces for all profiles within each experiment.",
        "- All packets validated against the input trace.",
        "- Internal latency measured from accepted header to completion.",
        "- Source waiting measured from offered arrival to accepted header.",
        "- Reported P95 and P99 aggregates are means of per-run percentiles.",
        "- Bandwidth expressed in bits per simulation clock cycle."
    ])

    (ROOT / "docs/MULTI_SEED_RESULTS.md").write_text(
        "\n".join(lines) + "\n",
        encoding="utf-8"
    )


# =============================================================================
# MAIN BENCHMARK SWEEP
# =============================================================================

def main():

    parser = argparse.ArgumentParser(
        description="Run multi-seed RTL benchmarks"
    )

    parser.add_argument(
        "--seeds",
        type=int,
        nargs="+",
        default=[42, 43, 44]
    )

    parser.add_argument(
        "--gaps",
        type=int,
        nargs="+",
        default=[8, 32]
    )

    parser.add_argument(
        "--patterns",
        nargs="+",
        choices=["uniform", "hotspot", "mixed"],
        default=["uniform", "hotspot", "mixed"]
    )

    parser.add_argument(
        "--profiles",
        nargs="+",
        choices=list(PROFILES),
        default=["rr", "adaptive"]
    )

    parser.add_argument(
        "--packets-per-port",
        type=int,
        default=100
    )

    args = parser.parse_args()

    output_dir = Path("build/sweep")

    (ROOT / output_dir).mkdir(
        parents=True,
        exist_ok=True
    )

    (ROOT / "docs").mkdir(exist_ok=True)

    compile_benchmark()

    results = []

    total_runs = (
        len(args.seeds)
        * len(args.gaps)
        * len(args.patterns)
        * len(args.profiles)
    )

    run_number = 0

    for pattern in args.patterns:

        for gap in args.gaps:

            for seed in args.seeds:

                name = f"{pattern}_gap{gap}_seed{seed}"

                trace = output_dir / f"{name}.txt"

                execute([
                    sys.executable,
                    "tools/traffic_generator.py",
                    "--pattern", pattern,
                    "--gap", str(gap),
                    "--seed", str(seed),
                    "--packets-per-port",
                    str(args.packets_per_port),
                    "--output", trace.as_posix()
                ])

                expected = load_trace(trace)

                for profile in args.profiles:

                    run_number += 1

                    mode, qos, age, occ = PROFILES[profile]

                    result_path = (
                        output_dir /
                        f"{name}_{profile}.csv"
                    )

                    log_path = (
                        output_dir /
                        f"{name}_{profile}.log"
                    )

                    execute([
                        "vvp",
                        "build/benchmark_tb.vvp",
                        f"+MODE={mode}",
                        f"+QOS_SHIFT={qos}",
                        f"+AGE_SHIFT={age}",
                        f"+OCC_SHIFT={occ}",
                        "+URGENT_ENABLE=1",
                        "+URGENT_THRESHOLD=255",
                        f"+TRAFFIC={trace.as_posix()}",
                        f"+RESULT={result_path.as_posix()}"
                    ], log_path)

                    rows = load_results(
                        result_path,
                        expected,
                        mode
                    )

                    metrics = calculate_metrics(rows)

                    results.append({
                        "pattern": pattern,
                        "gap": gap,
                        "seed": seed,
                        "profile": profile,
                        **metrics
                    })

                    print(
                        f"[{run_number}/{total_runs}] "
                        f"{name} | {profile} | "
                        f"PASS | "
                        f"Internal latency="
                        f"{metrics['mean_internal_latency']:.2f} | "
                        f"Bandwidth="
                        f"{metrics['bandwidth_bits_per_cycle']:.3f}"
                    )

    aggregated = aggregate_results(results)

    write_csv(
        "docs/sweep_summary.csv",
        results
    )

    write_csv(
        "docs/sweep_aggregated.csv",
        aggregated
    )

    write_markdown(aggregated)

    print("=" * 60)
    print("ALL BENCHMARKS COMPLETED SUCCESSFULLY")
    print(f"Simulations: {len(results)}")
    print(
        "Delivered packets:",
        sum(row["packets"] for row in results)
    )
    print("Reports saved to docs/")
    print("=" * 60)


if __name__ == "__main__":

    main()