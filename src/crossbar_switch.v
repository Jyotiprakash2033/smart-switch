//================================================================================
// Parameterized Crossbar Switch - Scheduler-Controlled Routing Fabric
//================================================================================
// Physically routes payload and packet metadata from ingress Virtual Output
// Queues to egress ports using centralized scheduler grants.
//
// FEATURES:
//   - Parameterizable N x N switching matrix
//   - Combinational grant-controlled datapath
//   - Parallel transfers to independent output ports
//   - Preservation of source, QoS, and packet boundary metadata
//   - Byte-valid mask propagation
//
// DESIGN NOTES:
//   - Arbitration is performed externally by the adaptive scheduler.
//   - The grant matrix is indexed as grant[input_port][output_port].
//   - The scheduler guarantees conflict-free transfer grants.
//   - Default combinational assignments prevent inferred latches.
//   - No sequential scheduling state is maintained inside the crossbar.
//================================================================================

`timescale 1ns/1ns

module crossbar_switch #(
    parameter PORTS = 4
)(
    // Conflict-free scheduler grants
    // grant[input][output]
    input [PORTS-1:0] grant [0:PORTS-1],

    // VOQ payload matrix
    input [31:0] q_data [0:PORTS-1][0:PORTS-1],

    // Packet metadata matrix
    input [7:0] q_src [0:PORTS-1][0:PORTS-1],
    input [7:0] q_qos [0:PORTS-1][0:PORTS-1],

    input [PORTS-1:0] q_first [0:PORTS-1],
    input [PORTS-1:0] q_last  [0:PORTS-1],

    input [3:0] q_keep [0:PORTS-1][0:PORTS-1],

    // Output streams
    output reg [PORTS-1:0] out_valid,

    output reg [31:0] out_data [0:PORTS-1],
    output reg [7:0]  out_src  [0:PORTS-1],
    output reg [7:0]  out_qos  [0:PORTS-1],

    output reg [PORTS-1:0] out_first,
    output reg [PORTS-1:0] out_last,

    output reg [3:0] out_keep [0:PORTS-1]
);

    integer in_idx;
    integer out_idx;

    //==================================================
    // Combinational crossbar datapath
    //==================================================

    always @(*) begin

        out_valid = 0;
        out_first = 0;
        out_last  = 0;

        // Iterate over destination ports.
        for (out_idx = 0;
             out_idx < PORTS;
             out_idx = out_idx + 1) begin

            // Default output values
            out_data[out_idx] = 0;
            out_src[out_idx]  = 0;
            out_qos[out_idx]  = 0;
            out_keep[out_idx] = 0;

            // Select the input granted access.
            for (in_idx = 0;
                 in_idx < PORTS;
                 in_idx = in_idx + 1) begin

                if (grant[in_idx][out_idx]) begin

                    out_valid[out_idx] = 1'b1;

                    out_data[out_idx] =
                        q_data[in_idx][out_idx];

                    out_src[out_idx] =
                        q_src[in_idx][out_idx];

                    out_qos[out_idx] =
                        q_qos[in_idx][out_idx];

                    out_first[out_idx] =
                        q_first[in_idx][out_idx];

                    out_last[out_idx] =
                        q_last[in_idx][out_idx];

                    out_keep[out_idx] =
                        q_keep[in_idx][out_idx];

                end

            end

        end

    end

endmodule