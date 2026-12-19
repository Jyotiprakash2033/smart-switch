//================================================================================
// Packet Parser - Line-Rate Header Extractor
//================================================================================
// Decodes incoming data streams, extracting routing coordinates (Dest Port)
// and Priority (QoS) for the downstream Crossbar Arbiter.
//
// FEATURES:
//   - Extracts headers without stalling payload flow
//   - Passes payload combinationally to avoid cycle penalties
//================================================================================

`timescale 1ns/1ns
`include "defines.v"

module packet_parser (
    input                       clk,
    input                       rst_n,
    
    input                       stream_valid,
    input      [31:0]           stream_data,
    
    output reg [1:0]            state,
    output reg [`PORT_W-1:0]    dest_port,
    output reg [7:0]            qos_level,
    output reg [31:0]           payload_len,
    output                      payload_valid,
    output     [31:0]           payload_data
);

    reg [31:0] bytes_received;

    // Combinational payload pass-through
    assign payload_valid = (state == `S_PAYLOAD) && stream_valid;
    assign payload_data  = stream_data;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state          <= `S_IDLE;
            dest_port      <= 0;
            qos_level      <= 0;
            payload_len    <= 0;
            bytes_received <= 0;
        end else begin
            case (state)
                `S_IDLE: begin
                    if (stream_valid && stream_data[31:24] == `PKT_SOP) begin
                        dest_port <= stream_data[23:16];
                        qos_level <= stream_data[7:0];
                        state     <= `S_HDR_WORD1;
                    end
                end
                
                `S_HDR_WORD1: begin
                    if (stream_valid) begin
                        payload_len    <= stream_data;
                        bytes_received <= 0;
                        state          <= `S_PAYLOAD;
                    end
                end
                
                `S_PAYLOAD: begin
                    if (stream_valid) begin
                        if (bytes_received + 4 >= payload_len) begin
                            state <= `S_IDLE; 
                        end else begin
                            bytes_received <= bytes_received + 4;
                        end
                    end
                end
                
                default: state <= `S_IDLE;
            endcase
        end
    end
endmodule