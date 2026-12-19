//================================================================================
// 4x4 Crossbar Switch (Modular Arbitration)
//================================================================================
// Physically routes packets from N input parsers to M output FIFOs.
//
// FEATURES:
//   - Instantiates dedicated round_robin_arbiter modules per output port
//   - Non-blocking combinational routing matrix based on arbiter grants
//   - Strictly separates routing logic from arbitration state
//
// DESIGN NOTES:
//   - The generate block builds a 2D request matrix: port_req[out_port][in_port].
//   - Each output port has its own dedicated round-robin arbiter.
//   - If multiple inputs request the same output, the external arbiter
//     guarantees exactly one grant bit is asserted, preventing data collisions.
//================================================================================

`timescale 1ns/1ns

module crossbar_switch (
    input                       clk,
    input                       rst_n,
    
    // Array of parsed inputs from 4 ports
    input      [3:0]            in_valid,
    input      [31:0]           in_data [0:3],
    input      [1:0]            in_dest [0:3],
    
    // Array of outputs to 4 port FIFOs
    output reg [3:0]            out_valid,
    output reg [31:0]           out_data [0:3]
);

    // 2D arrays for routing requests and arbiter grants
    // [i] = Output Port, [j] = Input Port
    wire [3:0] port_req [0:3];
    wire [3:0] port_grant [0:3];

    //========================================================================
    // REQUEST MATRIX & ARBITER INSTANTIATION
    //========================================================================
    genvar i, j;
    generate
        // Generate logic for all 4 Output Ports
        for (i = 0; i < 4; i = i + 1) begin : gen_out_ports
            
            // Map the destination of each Input Port to the correct request wire
            for (j = 0; j < 4; j = j + 1) begin : gen_in_reqs
                assign port_req[i][j] = in_valid[j] && (in_dest[j] == i);
            end

            // Instantiate an independent arbiter for this specific Output Port
            round_robin_arbiter #(
                .PORTS(4)
            ) arbiter_inst (
                .clk  (clk),
                .rst_n(rst_n),
                .req  (port_req[i]),
                .grant(port_grant[i])
            );
        end
    endgenerate

    //========================================================================
    // COMBINATIONAL MULTIPLEXING (DATAPATH)
    //========================================================================
    integer out_idx, in_idx;
    
    always @(*) begin
        // Safe default assignments to prevent latches
        out_valid = 4'b0000;
        for (out_idx = 0; out_idx < 4; out_idx = out_idx + 1) begin
            out_data[out_idx] = 32'h0;
            
            // Route data from the Input Port that won the arbitration grant
            for (in_idx = 0; in_idx < 4; in_idx = in_idx + 1) begin
                if (port_grant[out_idx][in_idx]) begin
                    out_valid[out_idx] = 1'b1;
                    out_data[out_idx]  = in_data[in_idx];
                end
            end
        end
    end

endmodule