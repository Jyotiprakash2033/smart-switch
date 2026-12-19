//==============================================================================
// Smart Switch Protocol Definitions
//==============================================================================
//
// Description:
//   Centralized network packet formats and switch control definitions.
//   Prevents magic numbers from scattering across the routing datapath.
//
// Packet Format (Simplified 32-bit words):
//   Word 0: [31:24] SOP Marker (0xAA) | [23:16] Dest Port | [15:8] Src Port | [7:0] QoS
//   Word 1: [31:0]  Payload Length
//   Word N: [31:0]  Payload Data
//==============================================================================

`ifndef DEFINES_V
`define DEFINES_V

// Network Constants
`define PKT_SOP      8'hAA
`define NUM_PORTS    4
`define PORT_W       2

// Hardware Quality of Service (QoS) Levels
`define QOS_VOICE    8'h03  // Highest priority (Strict Priority Queue)
`define QOS_VIDEO    8'h02
`define QOS_DATA     8'h01
`define QOS_BG       8'h00  // Lowest priority (Background)

// Parser State Machine
`define S_IDLE       2'b00
`define S_HDR_WORD0  2'b01
`define S_HDR_WORD1  2'b10
`define S_PAYLOAD    2'b11

`endif