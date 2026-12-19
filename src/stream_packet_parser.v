//================================================================================
// Streaming Packet Parser - Protocol Classification and Header Extraction
//================================================================================
// Extracts routing and QoS metadata from incoming packet streams while
// preserving payload boundaries through a valid/ready handshake.
//
// FEATURES:
//   - Start-of-Packet marker detection
//   - Destination, source, and QoS extraction
//   - Downstream backpressure propagation
//   - First-word and last-word packet indicators
//   - Byte-valid masks for partial payload words
//   - Invalid destination and zero-length packet handling
//
// DESIGN NOTES:
//   - Payload counters advance only after successful handshakes.
//   - Invalid-destination packets are drained without being forwarded.
//   - Payload length is interpreted in bytes.
//   - Partial final words occupy the least-significant byte lanes.
//================================================================================

`timescale 1ns/1ns
`include "defines.v"

module stream_packet_parser #(
    parameter PORTS = 4,
    parameter PORT_W = (PORTS > 1) ? $clog2(PORTS) : 1
)(
    input                       clk,
    input                       rst_n,

    // Incoming packet stream
    input                       s_valid,
    input      [31:0]           s_data,
    output reg                  s_ready,

    // Parsed payload stream
    output                      m_valid,
    output     [31:0]           m_data,
    input                       m_ready,

    // Packet metadata
    output reg [PORT_W-1:0]     m_dest,
    output reg [7:0]            m_src,
    output reg [7:0]            m_qos,

    output                      m_first,
    output                      m_last,
    output reg [3:0]            m_keep,

    // Error telemetry
    output reg                  dropped_packet
);

    localparam IDLE    = 2'd0;
    localparam LENGTH  = 2'd1;
    localparam PAYLOAD = 2'd2;
    localparam DROP    = 2'd3;

    reg [1:0] state;
    reg [31:0] remaining_bytes;

    reg dest_valid;
    reg first_word;

    wire accepted;

    assign accepted = s_valid && s_ready;

    assign m_valid = rst_n &&
                     (state == PAYLOAD) &&
                     s_valid;

    assign m_data  = s_data;
    assign m_first = m_valid && first_word;
    assign m_last  = m_valid && (remaining_bytes <= 4);

    // Ready propagation
    always @(*) begin
        s_ready = 1'b0;

        if (rst_n) begin
            case (state)
                IDLE:    s_ready = 1'b1;
                LENGTH:  s_ready = 1'b1;
                PAYLOAD: s_ready = m_ready;
                DROP:    s_ready = 1'b1;
                default: s_ready = 1'b0;
            endcase
        end
    end

    // Number of valid byte lanes
    always @(*) begin
        m_keep = 4'b0000;

        if (m_valid) begin
            case (remaining_bytes)
                32'd1: m_keep = 4'b0001;
                32'd2: m_keep = 4'b0011;
                32'd3: m_keep = 4'b0111;
                default: m_keep = 4'b1111;
            endcase
        end
    end

    // Packet parsing FSM
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin

            state           <= IDLE;
            remaining_bytes <= 0;

            m_dest          <= 0;
            m_src           <= 0;
            m_qos           <= 0;

            dest_valid      <= 0;
            first_word      <= 0;
            dropped_packet  <= 0;

        end else begin

            dropped_packet <= 1'b0;

            case (state)

                IDLE: begin
                    if (accepted &&
                        s_data[31:24] == `PKT_SOP) begin

                        dest_valid <=
                            (s_data[23:16] < PORTS);

                        m_dest <= s_data[23:16];
                        m_src  <= s_data[15:8];
                        m_qos  <= s_data[7:0];

                        state <= LENGTH;
                    end
                end

                LENGTH: begin
                    if (accepted) begin

                        remaining_bytes <= s_data;
                        first_word <= 1'b1;

                        if (s_data == 0) begin
                            dropped_packet <= 1'b1;
                            state <= IDLE;

                        end else if (!dest_valid) begin
                            dropped_packet <= 1'b1;
                            state <= DROP;

                        end else begin
                            state <= PAYLOAD;
                        end
                    end
                end

                PAYLOAD: begin
                    if (accepted) begin

                        first_word <= 1'b0;

                        if (remaining_bytes <= 4) begin
                            remaining_bytes <= 0;
                            state <= IDLE;
                        end else begin
                            remaining_bytes <=
                                remaining_bytes - 4;
                        end
                    end
                end

                DROP: begin
                    if (accepted) begin
                        if (remaining_bytes <= 4) begin
                            remaining_bytes <= 0;
                            state <= IDLE;
                        end else begin
                            remaining_bytes <=
                                remaining_bytes - 4;
                        end
                    end
                end

                default: state <= IDLE;

            endcase
        end
    end

endmodule