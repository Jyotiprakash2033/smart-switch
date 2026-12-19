# Hardware-Accelerated Smart Switch (RTL)

A scalable, 4x4 Digital Packet Switch written entirely in Verilog. Designed to demonstrate production-grade data movement, network protocol parsing, and hardware arbitration. This project serves as a complementary data-flow architecture to a purely computational RISC-V core, proving an ability to design the memory fabrics and interconnects that actually keep CPU datapaths fed.

## 🧠 Architectural Overview

While CPU datapaths handle structured arithmetic, modern Systems-on-Chip (SoCs) are frequently bottlenecked by interconnects and data starvation. This project implements a purely hardware-based network routing fabric capable of digesting continuous packet streams, extracting headers, and routing payloads at line-rate without software intervention.

### Key Hardware Features
* **Line-Rate Packet Parsing (`packet_parser.v`):** Custom Mealy/Moore finite state machines inspect incoming byte streams, parse `0xAA` Start-of-Packet markers, and extract routing coordinates combinationally.
* **Elastic FIFOs & Backpressure (`elastic_fifo.v`):** Parameterizable synchronous FIFOs buffer payloads. Programmable `almost_full` flags assert immediate hardware backpressure to upstream drivers to prevent data corruption during network congestion.
* **Modular Arbitration (`round_robin_arbiter.v`):** Each output port features a dedicated hardware arbiter. If multiple input ports attempt to blast data to a single output port simultaneously, the arbiter fairly resolves the contention in a single clock cycle.
* **Non-Blocking Crossbar (`crossbar_switch.v`):** A combinational routing matrix that utilizes the grant signals from the arbiters to physically multiplex datapath wires without dropping frames.

## ⚙️ Project Structure

```text
hardware-smart-switch/
├── src/
│   ├── defines.v                # Global packet formats and state definitions
│   ├── elastic_fifo.v           # Parameterized synchronous FIFO with backpressure
│   ├── packet_parser.v          # Mealy/Moore FSM for header extraction
│   ├── round_robin_arbiter.v    # Dedicated hardware arbiter for port conflicts
│   ├── crossbar_switch.v        # Physical multiplexer matrix
│   └── smart_switch_top.v       # Top-level SoC wrapper binding the fabric together
├── tb/
│   └── switch_tb.v              # Simulation testbench with contention scenarios
└── README.md                    # Project documentation