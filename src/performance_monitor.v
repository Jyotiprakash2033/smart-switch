//================================================================================
// Hardware Performance Monitor - Switch Telemetry and Traffic Statistics
//================================================================================
// Collects real-time hardware statistics for evaluating throughput,
// congestion, packet processing, and switching fabric utilization.
//
// FEATURES:
//   - Parameterized per-port performance counters
//   - Accepted payload word, byte, and packet counting
//   - Ingress and egress backpressure measurement
//   - Per-queue peak occupancy and full-cycle monitoring
//   - Invalid-packet drop statistics
//   - Crossbar transfer and active-cycle counting
//   - Synchronous statistics clear operation
//
// DESIGN NOTES:
//   - Transfers are counted only when valid and ready are asserted.
//   - Byte counts are derived from the four-bit byte-valid mask.
//   - Crossbar grants represent successful internal transfers.
//   - Monitoring logic does not participate in forwarding decisions.
//   - Counters wrap naturally when their configured width is exceeded.
//================================================================================

`timescale 1ns/1ns

module performance_monitor #(
    parameter PORTS = 4,
    parameter ADDR_WIDTH = 4,
    parameter COUNTER_WIDTH = 64
)(
    input clk,
    input rst_n,
    input clear_stats,

    // Ingress payload interfaces
    input [PORTS-1:0] ingress_valid,
    input [PORTS-1:0] ingress_ready,
    input [PORTS-1:0] ingress_last,
    input [3:0] ingress_keep [0:PORTS-1],

    input [PORTS-1:0] dropped_packet,

    // Egress payload interfaces
    input [PORTS-1:0] egress_valid,
    input [PORTS-1:0] egress_ready,
    input [PORTS-1:0] egress_last,
    input [3:0] egress_keep [0:PORTS-1],

    // Crossbar transfer indicators
    input [PORTS-1:0] fabric_valid,

    // VOQ telemetry matrix
    input [ADDR_WIDTH:0]
        queue_occupancy [0:PORTS-1][0:PORTS-1],

    // Global counters
    output reg [COUNTER_WIDTH-1:0] cycle_count,
    output reg [COUNTER_WIDTH-1:0] fabric_words,
    output reg [COUNTER_WIDTH-1:0] fabric_active_cycles,

    // Ingress counters
    output reg [COUNTER_WIDTH-1:0]
        rx_words [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        rx_bytes [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        rx_packets [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        rx_stall_cycles [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        drop_packets [0:PORTS-1],

    // Egress counters
    output reg [COUNTER_WIDTH-1:0]
        tx_words [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        tx_bytes [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        tx_packets [0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        tx_stall_cycles [0:PORTS-1],

    // Per-queue statistics
    output reg [ADDR_WIDTH:0]
        peak_occupancy [0:PORTS-1][0:PORTS-1],

    output reg [COUNTER_WIDTH-1:0]
        queue_full_cycles [0:PORTS-1][0:PORTS-1]
);

    localparam DEPTH = (1 << ADDR_WIDTH);

    integer i, j;

    //========================================================================
    // BYTE COUNT FUNCTION
    //========================================================================

    function automatic [2:0] count_bytes;

        input [3:0] keep;

        begin

            count_bytes =
                {2'b0, keep[0]} +
                {2'b0, keep[1]} +
                {2'b0, keep[2]} +
                {2'b0, keep[3]};

        end

    endfunction

    //========================================================================
    // CROSSBAR TRANSFER COUNT FUNCTION
    //========================================================================

    function automatic [COUNTER_WIDTH-1:0]
        count_transfers;

        input [PORTS-1:0] valid;

        integer k;

        begin

            count_transfers = 0;

            for (k = 0; k < PORTS; k = k + 1)
                count_transfers =
                    count_transfers + valid[k];

        end

    endfunction

    //========================================================================
    // GLOBAL, PER-PORT AND PER-QUEUE COUNTERS
    //========================================================================

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n || clear_stats) begin

            cycle_count          <= 0;
            fabric_words         <= 0;
            fabric_active_cycles <= 0;

            for (i = 0; i < PORTS; i = i + 1) begin

                rx_words[i]        <= 0;
                rx_bytes[i]        <= 0;
                rx_packets[i]      <= 0;
                rx_stall_cycles[i] <= 0;

                tx_words[i]        <= 0;
                tx_bytes[i]        <= 0;
                tx_packets[i]      <= 0;
                tx_stall_cycles[i] <= 0;

                drop_packets[i]    <= 0;

                for (j = 0; j < PORTS; j = j + 1) begin

                    peak_occupancy[i][j]    <= 0;
                    queue_full_cycles[i][j] <= 0;

                end

            end

        end else begin

            //================================================================
            // GLOBAL SWITCHING STATISTICS
            //================================================================

            cycle_count <= cycle_count + 1'b1;

            fabric_words <= fabric_words +
                            count_transfers(fabric_valid);

            if (|fabric_valid)
                fabric_active_cycles <=
                    fabric_active_cycles + 1'b1;

            for (i = 0; i < PORTS; i = i + 1) begin

                //============================================================
                // INGRESS TRAFFIC STATISTICS
                //============================================================

                if (ingress_valid[i] &&
                    ingress_ready[i]) begin

                    rx_words[i] <= rx_words[i] + 1'b1;

                    rx_bytes[i] <= rx_bytes[i] +
                                   count_bytes(ingress_keep[i]);

                    if (ingress_last[i])
                        rx_packets[i] <=
                            rx_packets[i] + 1'b1;

                end

                if (ingress_valid[i] &&
                    !ingress_ready[i])

                    rx_stall_cycles[i] <=
                        rx_stall_cycles[i] + 1'b1;

                if (dropped_packet[i])

                    drop_packets[i] <=
                        drop_packets[i] + 1'b1;

                //============================================================
                // EGRESS TRAFFIC STATISTICS
                //============================================================

                if (egress_valid[i] &&
                    egress_ready[i]) begin

                    tx_words[i] <= tx_words[i] + 1'b1;

                    tx_bytes[i] <= tx_bytes[i] +
                                   count_bytes(egress_keep[i]);

                    if (egress_last[i])
                        tx_packets[i] <=
                            tx_packets[i] + 1'b1;

                end

                if (egress_valid[i] &&
                    !egress_ready[i])

                    tx_stall_cycles[i] <=
                        tx_stall_cycles[i] + 1'b1;

                //============================================================
                // VIRTUAL OUTPUT QUEUE TELEMETRY
                //============================================================

                for (j = 0; j < PORTS; j = j + 1) begin

                    if (queue_occupancy[i][j] >
                        peak_occupancy[i][j])

                        peak_occupancy[i][j] <=
                            queue_occupancy[i][j];

                    if (queue_occupancy[i][j] == DEPTH)

                        queue_full_cycles[i][j] <=
                            queue_full_cycles[i][j] + 1'b1;

                end

            end

        end

    end

endmodule