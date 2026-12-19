//================================================================================
// Smart Switch Top - SoC Integration Layer
//================================================================================
// Binds the Parsers, Crossbar, and output FIFOs into a single IP block.
//================================================================================

`timescale 1ns/1ns

module smart_switch_top (
    input clk,
    input rst_n,
    
    input  [3:0]  port_in_valid,
    input  [31:0] port_in_data [0:3],
    output [3:0]  port_in_ready, // Backpressure out to senders
    
    output [3:0]  port_out_valid,
    output [31:0] port_out_data [0:3],
    input  [3:0]  port_out_ready // Backpressure in from receivers
);

    wire [3:0]  parsed_valid;
    wire [31:0] parsed_data [0:3];
    wire [1:0]  parsed_dest [0:3];
    
    wire [3:0]  xbar_valid;
    wire [31:0] xbar_data [0:3];

    genvar i;
    generate
        for (i = 0; i < 4; i = i + 1) begin : parsers
            packet_parser p (
                .clk(clk), .rst_n(rst_n),
                .stream_valid(port_in_valid[i]),
                .stream_data(port_in_data[i]),
                .dest_port(parsed_dest[i]),
                .payload_valid(parsed_valid[i]),
                .payload_data(parsed_data[i])
            );
            // In a full implementation, parser state hooks to port_in_ready
            assign port_in_ready[i] = 1'b1; 
        end
    endgenerate

    crossbar_switch xbar (
        .clk(clk), .rst_n(rst_n),
        .in_valid(parsed_valid),
        .in_data(parsed_data),
        .in_dest(parsed_dest),
        .out_valid(xbar_valid),
        .out_data(xbar_data)
    );

    generate
        for (i = 0; i < 4; i = i + 1) begin : out_fifos
            elastic_fifo #( .DATA_WIDTH(32), .ADDR_WIDTH(5), .ALMOST_FULL_THRESH(28) ) fifo (
                .clk(clk), .rst_n(rst_n),
                .wr_en(xbar_valid[i]),
                .wr_data(xbar_data[i]),
                .rd_en(port_out_ready[i]),
                .rd_data(port_out_data[i]),
                .empty(), .full(), .almost_full()
            );
            assign port_out_valid[i] = xbar_valid[i]; 
        end
    endgenerate

endmodule