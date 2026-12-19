//================================================================================
// Round Robin Arbiter
//================================================================================
// Resolves contention when multiple input ports request the same resource.
// Rotates priority every clock cycle to guarantee fair access.
//================================================================================

`timescale 1ns/1ns

module round_robin_arbiter #(
    parameter PORTS = 4
)(
    input                      clk,
    input                      rst_n,
    input      [PORTS-1:0]     req,    // Bitmask of ports requesting access
    output reg [PORTS-1:0]     grant   // Bitmask of the single port granted access
);

    reg [1:0] highest_priority;

    // Rotate the highest priority port every cycle
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            highest_priority <= 2'd0;
        end else begin
            highest_priority <= highest_priority + 1'b1;
        end
    end

    // Combinational grant logic
    always @(*) begin
        grant = 4'b0000;
        
        // Check requests starting from the current highest_priority port
        if (req[highest_priority]) begin
            grant[highest_priority] = 1'b1;
        end else if (req[(highest_priority + 1) % PORTS]) begin
            grant[(highest_priority + 1) % PORTS] = 1'b1;
        end else if (req[(highest_priority + 2) % PORTS]) begin
            grant[(highest_priority + 2) % PORTS] = 1'b1;
        end else if (req[(highest_priority + 3) % PORTS]) begin
            grant[(highest_priority + 3) % PORTS] = 1'b1;
        end
    end

endmodule