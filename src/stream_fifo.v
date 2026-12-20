//================================================================================
// Streaming FIFO - Elastic Buffer with Valid/Ready Flow Control
//================================================================================
// Provides parameterized synchronous buffering for streaming hardware interfaces.
//
// FEATURES:
//   - Parameterizable data width and queue depth
//   - First-word fall-through (FWFT) read interface
//   - End-to-end valid/ready backpressure
//   - Simultaneous enqueue and dequeue, including full-queue conditions
//   - Real-time occupancy telemetry for congestion-aware scheduling
//
// DESIGN NOTES:
//   - Data transfer occurs only when valid and ready are both asserted.
//   - Combinational memory reads expose the current head entry.
//   - Occupancy counters track the number of buffered entries.
//   - Memory contents are not reset; validity is controlled by occupancy.
//================================================================================

`timescale 1ns/1ns

module stream_fifo #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 4
)(
    input                       clk,
    input                       rst_n,

    // Input interface
    input                       s_valid,
    input      [DATA_WIDTH-1:0]  s_data,
    output                      s_ready,

    // Output interface
    output                      m_valid,
    output     [DATA_WIDTH-1:0]  m_data,
    input                       m_ready,

    // Telemetry
    output reg [ADDR_WIDTH:0]    occupancy,
    output                      full,
    output                      empty
);

    localparam DEPTH = (1 << ADDR_WIDTH);

    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    reg [ADDR_WIDTH-1:0] wr_ptr;
    reg [ADDR_WIDTH-1:0] rd_ptr;

    wire push;
    wire pop;

    assign empty = (occupancy == 0);
    assign full  = (occupancy == DEPTH);

    assign m_valid = rst_n && !empty;
    assign m_data  = mem[rd_ptr];

    assign s_ready = rst_n && (!full || pop);

    assign push = s_valid && s_ready;
    assign pop  = m_valid && m_ready;

    // Memory write
    always @(posedge clk) begin
        if (push)
            mem[wr_ptr] <= s_data;
    end

    // Pointer and occupancy management
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr    <= 0;
            rd_ptr    <= 0;
            occupancy <= 0;
        end else begin

            if (push)
                wr_ptr <= wr_ptr + 1'b1;

            if (pop)
                rd_ptr <= rd_ptr + 1'b1;

            case ({push, pop})
                2'b10: occupancy <= occupancy + 1'b1;
                2'b01: occupancy <= occupancy - 1'b1;
                default: occupancy <= occupancy;
            endcase

        end
    end

endmodule