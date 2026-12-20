# Programmable Adaptive QoS Packet Switch

A parameterized, hardware-based packet-switching architecture implemented
in SystemVerilog-compatible RTL, featuring Virtual Output Queues,
programmable adaptive scheduling, packet-aware arbitration, end-to-end
backpressure, and hardware performance monitoring.

The project explores communication-centric digital hardware architectures
for networking fabrics and System-on-Chip interconnects.

## Architectural Overview

```mermaid
flowchart TD
    A[Ingress Streams] --> B[Streaming Packet Parsers]
    B --> C[Virtual Output Queues]
    C --> D[Crossbar Switching Fabric]
    C --> E[Programmable Adaptive Scheduler]
    E -->|Transfer Grants| D
    D --> F[Streaming Egress FIFOs]
    F --> G[Egress Streams]
    F -->|Buffer Availability| E
    C -.-> H[Hardware Performance Monitor]
    D -.-> H
    F -.-> H
```

The default 4x4 configuration contains:

- Four ingress packet parsers.
- Sixteen Virtual Output Queues.
- A centralized programmable scheduler.
- A 4x4 combinational crossbar.
- Four streaming egress FIFOs.
- A dedicated hardware performance monitoring subsystem.

## Key Features

### Streaming Protocol Parsing

- Start-of-Packet marker detection.
- Destination, source, and QoS extraction.
- Payload-length tracking.
- First-word and last-word indicators.
- Partial payload byte-mask propagation.
- Invalid-destination and zero-length packet rejection.

### Virtual Output Queues

Each ingress port maintains an independent queue for every destination.

This reduces head-of-line blocking among buffered packets and enables
independent scheduling of traffic targeting different egress ports.

### Programmable Adaptive Scheduling

The scheduler supports conventional round-robin arbitration and a
configurable traffic-aware scheduling policy.

The adaptive score is calculated as:

```text
Score = (QoS << QoS_Shift)
      + (Age >> Age_Shift)
      + (Occupancy << Occupancy_Shift)
```

A configurable urgency threshold allows delayed queues to receive
priority escalation.

Scheduling decisions use:

- Packet QoS.
- Queue waiting age.
- Queue occupancy.
- Egress FIFO availability.
- Existing packet ownership.
- Round-robin tie-breaking.

### Packet-Aware Crossbar Arbitration

The centralized scheduler enforces at most one successful transfer
per input and output during each clock cycle.

Packet ownership is retained until the final payload word is transferred,
preventing packet interleaving at an output.

### Valid/Ready Flow Control

End-to-end backpressure propagates through:

```text
Ingress -> Parser -> VOQ -> Scheduler -> Crossbar -> Egress FIFO
```

Buffered data is retained when downstream resources are unavailable.

### Hardware Performance Monitoring

The switch exposes hardware counters for:

- Accepted and transmitted payload words.
- Accepted and transmitted payload bytes.
- Packet completion counts.
- Invalid-packet drops.
- Ingress and egress stall cycles.
- Crossbar transfers and utilization.
- Peak VOQ occupancy.
- Queue-full cycles.

## Default Hardware Configuration

| Parameter | Default |
|---|---:|
| Input ports | 4 |
| Output ports | 4 |
| Payload data width | 32 bits |
| Virtual Output Queues | 16 |
| VOQ depth | 16 entries |
| Egress FIFO depth | 32 entries |
| Metadata-inclusive FIFO entry width | 54 bits |
| Waiting-age counter width | 8 bits |
| Performance counter width | 64 bits |

## Project Structure

```text
smart-switch/
├── src/
│   ├── defines.v
│   ├── stream_fifo.v
│   ├── stream_packet_parser.v
│   ├── virtual_output_queues.v
│   ├── adaptive_scheduler.v
│   ├── crossbar_switch.v
│   ├── performance_monitor.v
│   └── smart_switch_top.v
├── tb/
│   ├── stream_fifo_tb.v
│   ├── stream_packet_parser_tb.v
│   ├── virtual_output_queues_tb.v
│   ├── adaptive_scheduler_tb.v
│   ├── crossbar_switch_tb.v
│   ├── performance_monitor_tb.v
│   ├── switch_tb.v
│   └── benchmark_tb.v
├── tools/
│   ├── traffic_generator.py
│   ├── benchmark.py
│   └── run_benchmarks.py
├── docs/
│   ├── ARCHITECTURE.md
│   ├── PROTOCOL.md
│   ├── BENCHMARK_RESULTS.md
│   ├── MULTI_SEED_RESULTS.md
│   ├── benchmark_summary.csv
│   ├── benchmark_qos.csv
│   ├── sweep_summary.csv
│   └── sweep_aggregated.csv
├── .gitignore
└── README.md
```

## Verification

The design was verified using Icarus Verilog with self-checking
SystemVerilog-compatible testbenches.

| Verification Component | Result |
|---|---|
| Streaming FIFO | PASS |
| Streaming Packet Parser | PASS |
| Virtual Output Queues | PASS |
| Adaptive Scheduler | PASS |
| Crossbar Switching | PASS |
| Performance Monitor | PASS |
| Integrated System | PASS |

Integrated verification covers:

- Concurrent packet routing.
- Multiple inputs contending for one destination.
- Sustained backpressure.
- Packet payload and metadata integrity.
- Packet boundary preservation.
- Malformed packet recovery.
- Performance counter validation.

## Performance Evaluation

The final benchmark sweep evaluates four scheduling profiles across
three traffic distributions, three random seeds, and two offered
traffic injection intervals.

| Experimental Parameter | Value |
|---|---|
| Traffic distributions | Uniform, Hotspot, Mixed |
| Random seeds | 42, 43, 44 |
| Mean offered release intervals | 8 and 32 cycles |
| Packets per simulation | 400 |
| Scheduling profiles | 4 |
| Completed benchmark simulations | 72 |
| Successfully delivered packets | 28,800 |
| Detected unexpected packet loss | 0 |

### Scheduling Profiles

| Profile | QoS Weight | Age Weight | Occupancy Weight |
|---|---:|---:|---:|
| Round Robin | Disabled | Disabled | Disabled |
| Original Adaptive | 4 | 1 | 2 |
| Balanced QoS | 16 | 1/2 | 2 |
| High-priority QoS | 32 | 1/4 | 2 |

Age attenuation uses integer right shifts.

### Representative Benchmark

Uniform traffic, random seed 42, offered release interval of 8 cycles.

| Metric | Round Robin | Original Adaptive |
|---|---:|---:|
| Delivered packets | 400 | 400 |
| Payload bytes | 27,272 | 27,272 |
| Completion cycles | 2,955 | 2,834 |
| Average total latency (cycles) | 974.73 | 962.73 |
| Average internal latency (cycles) | 55.67 | 61.90 |
| Payload bandwidth (bits/cycle) | 73.833 | 76.985 |
| Fabric utilization | 57.68% | 60.14% |

Under this particular workload, adaptive scheduling improves payload
bandwidth by approximately 4.27%, while increasing average internal
switch latency.

Multi-seed results demonstrate that no single scheduling configuration
dominates every traffic pattern and performance metric.

Detailed results are available in:

- [Initial Benchmark Results](docs/BENCHMARK_RESULTS.md)
- [Multi-Seed Benchmark Results](docs/MULTI_SEED_RESULTS.md)
- [Aggregated Performance Data](docs/sweep_aggregated.csv)

## Running the Project

### Requirements

- Icarus Verilog
- VVP
- Python 3.10 or later

GTKWave is optional for waveform visualization.

### Environment Setup

```powershell
python -m venv .venv
.\.venv\Scripts\Activate.ps1

New-Item -ItemType Directory -Force build
```

No external Python packages are required.

### Integrated System Simulation

```powershell
$sources = (Get-ChildItem src/*.v).FullName

iverilog -g2012 -I src -s switch_tb -o build/switch_tb.vvp $sources tb/switch_tb.v

vvp build/switch_tb.vvp
```

### Execute Multi-Seed Benchmarks

```powershell
python tools/run_benchmarks.py --profiles rr adaptive balanced priority
```

### Execute a Smaller Benchmark

```powershell
python tools/run_benchmarks.py --seeds 42 --gaps 32 --patterns uniform --packets-per-port 20
```

Simulation artifacts and traffic traces are stored under `build/`.
Performance reports are generated under `docs/`.

## Documentation

- [Hardware Architecture](docs/ARCHITECTURE.md)
- [Packet Protocol](docs/PROTOCOL.md)
- [Performance Evaluation](docs/MULTI_SEED_RESULTS.md)

## Current Status and Limitations

The architecture is functionally verified through RTL simulation.

The following limitations remain:

- Greedy matching does not guarantee maximum-cardinality matching.
- Packet-level locking can reduce utilization when an active packet stalls.
- VOQ storage requirements increase with the square of port count.
- The urgency mechanism does not provide a formally proven starvation bound.
- The four-port configuration is the benchmarked implementation.
- FPGA implementation, technology-specific synthesis, timing closure,
  physical area, and power measurements are outside the current scope.