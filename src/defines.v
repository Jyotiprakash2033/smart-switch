//==============================================================================
// Smart Switch - Global Protocol Definitions
//==============================================================================
//
// DESCRIPTION:
//   Centralizes packet framing constants and conventional QoS identifiers
//   used by the programmable adaptive packet-switching architecture.
//
// PACKET FORMAT:
//   Word 0:
//     [31:24] Start-of-Packet Marker (0xAA)
//     [23:16] Destination Port
//     [15:8]  Source Port
//     [7:0]   Quality of Service
//
//   Word 1:
//     [31:0]  Payload Length in Bytes
//
//   Word 2 onwards:
//     [31:0]  Payload Data
//
// DESIGN NOTES:
//   - Partial final payload words use the least-significant byte lanes.
//   - Port count and address width are parameterized within RTL modules.
//   - QoS identifiers influence adaptive scheduling priority.
//   - Packet framing metadata is preserved through egress sideband signals.
//==============================================================================

`ifndef DEFINES_V
`define DEFINES_V

//==============================================================================
// NETWORK PROTOCOL CONSTANTS
//==============================================================================

`define PKT_SOP 8'hAA

//==============================================================================
// CONVENTIONAL QUALITY OF SERVICE LEVELS
//==============================================================================

`define QOS_VOICE 8'h03
`define QOS_VIDEO 8'h02
`define QOS_DATA  8'h01
`define QOS_BG    8'h00

`endif