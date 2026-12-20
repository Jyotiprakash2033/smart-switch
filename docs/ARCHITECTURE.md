# Hardware Architecture

## 1. Design Objective

The programmable adaptive packet switch implements a communication-centric
hardware architecture for routing packetized data between independent
streaming interfaces.

The design separates packet parsing, buffering, scheduling, switching,
and performance measurement into dedicated RTL modules.

## 2. Data Flow

```mermaid
flowchart LR
    A[Input Stream] --> B[Packet Parser]
    B --> C[Virtual Output Queues]
    C --> D[Crossbar]
    D --> E[Egress FIFO]
    E --> F[Output Stream]
    C --> G[Adaptive Scheduler]
    G -->|Transfer Grants| D
    E -->|Ready| G
```

## 3. RTL Module Responsibilities

| Module | Responsibility |
|---|---|
| stream_fifo | Streaming buffering and flow control |
| stream_packet_parser | Packet framing and metadata extraction |
| virtual_output_queues | Per-destination ingress buffering |
| adaptive_scheduler | Packet-aware conflict-free scheduling |
| crossbar_switch | Routing of payload and metadata |
| performance_monitor | Hardware traffic statistics |
| smart_switch_top | Complete architectural integration |

## 4. Queue Architecture

An N-port switch instantiates N ingress VOQ groups.

Each group contains N destination queues, producing N squared
Virtual Output Queues.

For the default four-port configuration:

- 16 VOQs.
- 16 entries per VOQ.
- 54 bits per entry.
- 13,824 bits of logical VOQ storage.

The 54-bit entry format is:

| Payload Field | Width |
|---|---:|
| Source | 8 |
| QoS | 8 |
| First-word flag | 1 |
| Last-word flag | 1 |
| Byte-valid mask | 4 |
| Payload | 32 |
| Total | 54 |

The 32-entry egress FIFOs use the same metadata format.

Logical storage requirements do not represent synthesized physical area.

## 5. Scheduling Algorithm

The scheduler first reserves inputs belonging to existing packet locks.

It services active packet owners when the corresponding output FIFO
can accept data.

Remaining unlocked outputs are processed in rotating priority order.
Each output selects an available requesting input based on:

- Round-robin order, or
- Programmable adaptive score.

Already allocated inputs are excluded from subsequent matches.

After a successful final-word transfer, the output lock is released
and the corresponding round-robin pointer advances.

## 6. Programmable Configuration

| Signal | Purpose |
|---|---|
| adaptive_mode | Select round-robin or adaptive scheduling |
| cfg_qos_shift | QoS contribution shift |
| cfg_age_shift | Waiting-age contribution attenuation |
| cfg_occupancy_shift | Queue occupancy contribution shift |
| cfg_urgent_enable | Enable urgency override |
| cfg_urgent_threshold | Waiting-age urgency threshold |

Waiting-age counters saturate rather than wrap.

The configuration signals should be driven synchronously to the
switch clock in an integrated system.

## 7. Performance Monitoring

Performance counters measure accepted payload transfers, not packet
header traffic.

Benchmarking separately identifies:

- Source-side waiting latency.
- Internal switch latency.
- Total packet completion latency.
- Effective payload bandwidth.
- Fabric utilization.

Internal switch latency is measured from accepted ingress header
to accepted final egress payload word.

## 8. Architectural Limitations

The implementation uses greedy scheduling and non-preemptive
packet-level ownership.

These design choices simplify packet integrity management but may
reduce throughput during congestion or packet stalls.

The default configuration has been evaluated through RTL simulation.
Technology-specific synthesis and physical implementation have not
been performed.