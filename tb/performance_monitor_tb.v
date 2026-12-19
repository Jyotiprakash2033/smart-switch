//================================================================================
// Performance Monitor Testbench
//================================================================================
// Verifies traffic statistics, byte-mask accounting, congestion tracking,
// simultaneous fabric transfers, and counter reset behavior.
//
// TEST SCENARIOS:
//   1. Partial payload byte counting
//   2. Ingress and egress stall detection
//   3. Packet completion and invalid-packet counting
//   4. Multiple simultaneous crossbar transfers
//   5. Peak queue occupancy and full-cycle tracking
//   6. Synchronous statistics clearing
//================================================================================

`timescale 1ns/1ns

module performance_monitor_tb;

    reg clk = 0;
    reg rst_n = 0;
    reg clear_stats = 0;

    always #5 clk = ~clk;

    reg [3:0] ingress_valid = 0;
    reg [3:0] ingress_ready = 0;
    reg [3:0] ingress_last  = 0;

    reg [3:0] ingress_keep [0:3];

    reg [3:0] dropped_packet = 0;

    reg [3:0] egress_valid = 0;
    reg [3:0] egress_ready = 0;
    reg [3:0] egress_last  = 0;

    reg [3:0] egress_keep [0:3];

    reg [3:0] fabric_valid = 0;

    reg [4:0] queue_occupancy [0:3][0:3];

    wire [63:0] cycle_count;
    wire [63:0] fabric_words;
    wire [63:0] fabric_active_cycles;

    wire [63:0] rx_words [0:3];
    wire [63:0] rx_bytes [0:3];
    wire [63:0] rx_packets [0:3];
    wire [63:0] rx_stall_cycles [0:3];

    wire [63:0] tx_words [0:3];
    wire [63:0] tx_bytes [0:3];
    wire [63:0] tx_packets [0:3];
    wire [63:0] tx_stall_cycles [0:3];

    wire [63:0] drop_packets [0:3];

    wire [4:0] peak_occupancy [0:3][0:3];

    wire [63:0] queue_full_cycles [0:3][0:3];

    //========================================================================
    // DUT INSTANTIATION
    //========================================================================

    performance_monitor dut (

        .clk(clk),
        .rst_n(rst_n),
        .clear_stats(clear_stats),

        .ingress_valid(ingress_valid),
        .ingress_ready(ingress_ready),
        .ingress_last(ingress_last),
        .ingress_keep(ingress_keep),

        .dropped_packet(dropped_packet),

        .egress_valid(egress_valid),
        .egress_ready(egress_ready),
        .egress_last(egress_last),
        .egress_keep(egress_keep),

        .fabric_valid(fabric_valid),
        .queue_occupancy(queue_occupancy),

        .cycle_count(cycle_count),
        .fabric_words(fabric_words),
        .fabric_active_cycles(fabric_active_cycles),

        .rx_words(rx_words),
        .rx_bytes(rx_bytes),
        .rx_packets(rx_packets),
        .rx_stall_cycles(rx_stall_cycles),

        .tx_words(tx_words),
        .tx_bytes(tx_bytes),
        .tx_packets(tx_packets),
        .tx_stall_cycles(tx_stall_cycles),

        .drop_packets(drop_packets),

        .peak_occupancy(peak_occupancy),
        .queue_full_cycles(queue_full_cycles)

    );

    integer i, j;

    //========================================================================
    // TEST SEQUENCE
    //========================================================================

    initial begin

        for (i = 0; i < 4; i = i + 1) begin

            ingress_keep[i] = 4'b1111;
            egress_keep[i]  = 4'b1111;

            for (j = 0; j < 4; j = j + 1)
                queue_occupancy[i][j] = 0;

        end

        repeat (2) @(negedge clk);
        rst_n = 1;

        //====================================================================
        // TEST 1: Parallel transfers and congestion
        //====================================================================

        ingress_valid = 4'b0011;
        ingress_ready = 4'b0001;

        dropped_packet = 4'b0100;

        egress_valid = 4'b1001;
        egress_ready = 4'b0001;
        egress_last  = 4'b0001;

        egress_keep[0] = 4'b0111;

        fabric_valid = 4'b0011;

        queue_occupancy[0][1] = 16;

        @(posedge clk);
        #1;

        if (rx_words[0] !== 1 ||
            rx_bytes[0] !== 4)
            $fatal(1, "Ingress count mismatch");

        if (rx_stall_cycles[1] !== 1)
            $fatal(1, "Ingress stall mismatch");

        if (tx_bytes[0] !== 3 ||
            tx_packets[0] !== 1)
            $fatal(1, "Egress count mismatch");

        if (tx_stall_cycles[3] !== 1)
            $fatal(1, "Egress stall mismatch");

        if (drop_packets[2] !== 1)
            $fatal(1, "Drop count mismatch");

        if (fabric_words !== 2)
            $fatal(1, "Fabric transfer mismatch");

        if (peak_occupancy[0][1] !== 16 ||
            queue_full_cycles[0][1] !== 1)
            $fatal(1, "Queue telemetry mismatch");

        //====================================================================
        // TEST 2: Partial payload and recovered receivers
        //====================================================================

        @(negedge clk);

        ingress_valid = 4'b0011;
        ingress_ready = 4'b0011;
        ingress_last  = 4'b0011;

        ingress_keep[0] = 4'b0011;

        dropped_packet = 0;

        egress_valid = 4'b1000;
        egress_ready = 4'b1000;
        egress_last  = 4'b1000;

        fabric_valid = 4'b0001;

        queue_occupancy[0][1] = 8;

        @(posedge clk);
        #1;

        if (rx_words[0] !== 2 ||
            rx_bytes[0] !== 6 ||
            rx_packets[0] !== 1)
            $fatal(1, "Partial-word count mismatch");

        if (rx_packets[1] !== 1)
            $fatal(1, "Ingress packet mismatch");

        if (tx_packets[3] !== 1)
            $fatal(1, "Egress recovery mismatch");

        if (fabric_words !== 3 ||
            fabric_active_cycles !== 2)
            $fatal(1, "Fabric utilization mismatch");

        if (peak_occupancy[0][1] !== 16)
            $fatal(1, "Peak occupancy was not retained");

        if (cycle_count !== 2)
            $fatal(1, "Cycle count mismatch");

        //====================================================================
        // TEST 3: Clear performance statistics
        //====================================================================

        @(negedge clk);

        clear_stats = 1;

        ingress_valid = 0;
        egress_valid  = 0;
        fabric_valid  = 0;

        @(posedge clk);
        #1;

        if (cycle_count !== 0 ||
            fabric_words !== 0 ||
            rx_words[0] !== 0 ||
            tx_packets[3] !== 0 ||
            peak_occupancy[0][1] !== 0)
            $fatal(1, "Statistics clear failed");

        $display("PASS: All performance monitor tests passed");

        $finish;

    end

endmodule
