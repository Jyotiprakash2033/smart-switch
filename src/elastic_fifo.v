//================================================================================
// Elastic FIFO - Synchronous Queue with Backpressure 
//================================================================================
// FEATURES:
//   - Parameterized width and depth
//   - Synchronous read/write on posedge clk
//   - Programmable ALMOST_FULL threshold for hardware backpressure
//
// DESIGN NOTES:
//   - The almost_full flag acts as the "backpressure" signal to upstream blocks,
//     preventing silent data corruption when the routing fabric is congested.
//================================================================================

`timescale 1ns/1ns

module elastic_fifo #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 4,   // 16 entries
    parameter ALMOST_FULL_THRESH = 12
)(
    input                       clk,
    input                       rst_n,
    
    // Write Interface (Upstream)
    input                       wr_en,
    input      [DATA_WIDTH-1:0] wr_data,
    output                      full,
    output                      almost_full,
    
    // Read Interface (Downstream)
    input                       rd_en,
    output reg [DATA_WIDTH-1:0] rd_data,
    output                      empty
);

    localparam DEPTH = (1 << ADDR_WIDTH);
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];
    
    reg [ADDR_WIDTH:0] wr_ptr;
    reg [ADDR_WIDTH:0] rd_ptr;
    
    wire [ADDR_WIDTH:0] count = wr_ptr - rd_ptr;
    
    assign empty = (count == 0);
    assign full = (count == DEPTH);
    assign almost_full = (count >= ALMOST_FULL_THRESH);
    
    always @(posedge clk) begin
        if (wr_en && !full) begin
            mem[wr_ptr[ADDR_WIDTH-1:0]] <= wr_data;
        end
    end
    
    always @(posedge clk) begin
        if (rd_en && !empty) begin
            rd_data <= mem[rd_ptr[ADDR_WIDTH-1:0]];
        end
    end
    
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
            rd_ptr <= 0;
        end else begin
            if (wr_en && !full)  wr_ptr <= wr_ptr + 1'b1;
            if (rd_en && !empty) rd_ptr <= rd_ptr + 1'b1;
        end
    end

endmodule