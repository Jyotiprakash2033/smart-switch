//================================================================================
// Virtual Output Queues (VOQ) - Per-Destination Ingress Buffering
//================================================================================
// Implements independent destination queues for a single ingress port,
// reducing head-of-line blocking among buffered packet streams.
//
// FEATURES:
//   - Parameterizable number of destination queues
//   - Independent streaming FIFO per destination
//   - Preservation of payload and packet metadata
//   - Destination-specific backpressure
//   - Queue occupancy and congestion telemetry
//
// DESIGN NOTES:
//   - Each FIFO entry contains 54 bits of payload and metadata.
//   - Incoming payload words are directed to the selected destination queue.
//   - Queue occupancy is exposed to the adaptive hardware scheduler.
//   - The scheduler must enforce conflict-free dequeue operations.
//================================================================================

`timescale 1ns/1ns

module virtual_output_queues #(
    parameter PORTS = 4,
    parameter PORT_W = (PORTS > 1) ? $clog2(PORTS) : 1,
    parameter ADDR_WIDTH = 4
)(
    input                       clk,
    input                       rst_n,

    // Incoming parsed payload
    input                       s_valid,
    output                      s_ready,
    input      [31:0]           s_data,

    input      [PORT_W-1:0]     s_dest,
    input      [7:0]            s_src,
    input      [7:0]            s_qos,

    input                       s_first,
    input                       s_last,
    input      [3:0]            s_keep,

    // Independent destination queue interfaces
    output     [PORTS-1:0]      m_valid,
    input      [PORTS-1:0]      m_ready,

    output     [31:0]           m_data [0:PORTS-1],
    output     [7:0]            m_src  [0:PORTS-1],
    output     [7:0]            m_qos  [0:PORTS-1],

    output     [PORTS-1:0]      m_first,
    output     [PORTS-1:0]      m_last,
    output     [3:0]            m_keep [0:PORTS-1],

    // Queue occupancy telemetry
    output     [ADDR_WIDTH:0]   occupancy [0:PORTS-1],
    output     [PORTS-1:0]      full,
    output     [PORTS-1:0]      empty
);

    // Each entry stores payload and packet metadata
    localparam ENTRY_WIDTH = 54;

    wire [ENTRY_WIDTH-1:0] packed_input;

    wire [ENTRY_WIDTH-1:0]
        packed_output [0:PORTS-1];

    wire [PORTS-1:0] queue_ready;

    assign packed_input = {
        s_src,
        s_qos,
        s_first,
        s_last,
        s_keep,
        s_data
    };

    // Backpressure from the selected destination
    assign s_ready = (s_dest < PORTS) ?
                     queue_ready[s_dest] : 1'b0;

    genvar i;

    generate
        for (i = 0; i < PORTS; i = i + 1) begin : gen_voq

            stream_fifo #(
                .DATA_WIDTH(ENTRY_WIDTH),
                .ADDR_WIDTH(ADDR_WIDTH)
            ) queue (
                .clk(clk),
                .rst_n(rst_n),

                .s_valid(s_valid && (s_dest == i)),
                .s_ready(queue_ready[i]),
                .s_data(packed_input),

                .m_valid(m_valid[i]),
                .m_ready(m_ready[i]),
                .m_data(packed_output[i]),

                .occupancy(occupancy[i]),
                .full(full[i]),
                .empty(empty[i])
            );

            // Recover packet metadata
            assign {
                m_src[i],
                m_qos[i],
                m_first[i],
                m_last[i],
                m_keep[i],
                m_data[i]
            } = packed_output[i];

        end
    endgenerate

endmodule