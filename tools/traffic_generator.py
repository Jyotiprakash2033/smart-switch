"""
===============================================================================
Adaptive Smart Switch - Reproducible Network Traffic Generator
===============================================================================
Generates deterministic packet workloads for RTL simulation and scheduling
performance evaluation.

FEATURES:
    - Uniform, hotspot, and mixed traffic distributions
    - Configurable packet count and traffic injection interval
    - Multiple packet sizes and QoS classes
    - Deterministic random seed for reproducible benchmarks
    - Unique payload identifiers for scoreboard verification
    - Simulator-compatible traffic trace generation

TRACE FORMAT:
    First line: Total packet count

    Subsequent lines:
        release_cycle source destination qos length_bytes payload_base_hex

DESIGN NOTES:
    - Release cycles represent offered traffic arrival times.
    - Actual injection must respect the RTL valid/ready interface.
    - Identical traces can be replayed using different scheduling policies.
    - Packet payload words are derived from the unique base identifier.
===============================================================================
"""

import argparse
import random

from collections import Counter
from dataclasses import dataclass
from pathlib import Path


# =============================================================================
# CONFIGURATION
# =============================================================================

NUM_PORTS = 4

PACKET_SIZES = [
    4, 8, 16, 24, 32, 64, 128, 256
]

QOS_LEVELS = [0, 1, 2, 3]

QOS_WEIGHTS = [40, 30, 20, 10]


# =============================================================================
# PACKET REPRESENTATION
# =============================================================================

@dataclass(frozen=True)
class Packet:

    release_cycle: int
    source: int
    destination: int
    qos: int
    length_bytes: int
    payload_base: int


# =============================================================================
# DESTINATION SELECTION
# =============================================================================

def select_destination(rng, pattern, sequence):

    if pattern == "uniform":
        return rng.randrange(NUM_PORTS)

    if pattern == "hotspot":

        if rng.random() < 0.75:
            return 0

        return rng.randrange(1, NUM_PORTS)

    if pattern == "mixed":

        hotspot_phase = (sequence // 16) % 2 == 0

        if hotspot_phase and rng.random() < 0.75:
            return 0

        return rng.randrange(NUM_PORTS)

    raise ValueError(f"Unknown traffic pattern: {pattern}")


# =============================================================================
# TRAFFIC GENERATION
# =============================================================================

def generate_traffic(
    packets_per_port,
    pattern,
    gap,
    seed
):

    rng = random.Random(seed)

    packets = []

    for source in range(NUM_PORTS):

        release_cycle = rng.randrange(gap)

        for sequence in range(packets_per_port):

            destination = select_destination(
                rng,
                pattern,
                sequence
            )

            qos = rng.choices(
                QOS_LEVELS,
                weights=QOS_WEIGHTS,
                k=1
            )[0]

            length_bytes = rng.choice(PACKET_SIZES)

            # Unique payload identifier:
            # Upper 8 bits identify the source.
            # Next 16 bits identify the packet.
            # Lower 8 bits identify the payload word.

            payload_base = (
                (source << 24) |
                (sequence << 8)
            )

            packets.append(
                Packet(
                    release_cycle=release_cycle,
                    source=source,
                    destination=destination,
                    qos=qos,
                    length_bytes=length_bytes,
                    payload_base=payload_base
                )
            )

            release_cycle += rng.randint(
                1,
                (2 * gap) - 1
            )

    # Chronological ordering across all ingress ports.

    packets.sort(
        key=lambda packet: (
            packet.release_cycle,
            packet.source
        )
    )

    return packets


# =============================================================================
# TRACE EXPORT
# =============================================================================

def write_trace(packets, output_path):

    output_path = Path(output_path)

    output_path.parent.mkdir(
        parents=True,
        exist_ok=True
    )

    with output_path.open("w", encoding="ascii") as file:

        file.write(f"{len(packets)}\n")

        for packet in packets:

            file.write(
                f"{packet.release_cycle} "
                f"{packet.source} "
                f"{packet.destination} "
                f"{packet.qos} "
                f"{packet.length_bytes} "
                f"{packet.payload_base:08X}\n"
            )


# =============================================================================
# WORKLOAD SUMMARY
# =============================================================================

def print_summary(packets, pattern, seed, output_path):

    destination_counts = Counter(
        packet.destination for packet in packets
    )

    qos_counts = Counter(
        packet.qos for packet in packets
    )

    total_bytes = sum(
        packet.length_bytes for packet in packets
    )

    total_words = sum(
        (packet.length_bytes + 3) // 4
        for packet in packets
    )

    print("=" * 50)
    print("SMART SWITCH TRAFFIC GENERATOR")
    print("=" * 50)

    print(f"Pattern       : {pattern}")
    print(f"Random seed   : {seed}")
    print(f"Total packets : {len(packets)}")
    print(f"Payload words : {total_words}")
    print(f"Payload bytes : {total_bytes}")
    print(f"Trace file    : {output_path}")

    print("\nDestination distribution:")

    for port in range(NUM_PORTS):

        count = destination_counts[port]
        percentage = 100 * count / len(packets)

        print(
            f"  Port {port}: "
            f"{count:5d} packets "
            f"({percentage:5.1f}%)"
        )

    print("\nQoS distribution:")

    for qos in QOS_LEVELS:

        print(f"  QoS {qos}: {qos_counts[qos]} packets")

    print("=" * 50)


# =============================================================================
# COMMAND-LINE INTERFACE
# =============================================================================

def main():

    parser = argparse.ArgumentParser(
        description="Generate reproducible switch traffic"
    )

    parser.add_argument(
        "--packets-per-port",
        type=int,
        default=100
    )

    parser.add_argument(
        "--pattern",
        choices=["uniform", "hotspot", "mixed"],
        default="uniform"
    )

    parser.add_argument(
        "--gap",
        type=int,
        default=8
    )

    parser.add_argument(
        "--seed",
        type=int,
        default=42
    )

    parser.add_argument(
        "--output",
        default="build/traffic.txt"
    )

    args = parser.parse_args()

    if not 1 <= args.packets_per_port <= 65536:

        parser.error(
            "packets-per-port must be between 1 and 65536"
        )

    if args.gap < 1:

        parser.error("gap must be positive")

    packets = generate_traffic(
        packets_per_port=args.packets_per_port,
        pattern=args.pattern,
        gap=args.gap,
        seed=args.seed
    )

    write_trace(packets, args.output)

    print_summary(
        packets,
        args.pattern,
        args.seed,
        args.output
    )


if __name__ == "__main__":

    main()