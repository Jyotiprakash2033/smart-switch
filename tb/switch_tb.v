//================================================================================
// Adaptive Smart Switch - End-to-End Self-Checking Testbench
//================================================================================
// Verifies the complete packet-switching architecture using deterministic
// traffic generation, concurrent ingress streams, and output scoreboards.
//
// TEST SCENARIOS:
//   - Parallel packet routing across independent output ports
//   - Multiple ingress ports contending for the same destination
//   - Sustained downstream backpressure and congestion recovery
//   - Packet boundary and metadata preservation
//   - Partial payload byte-mask propagation
//   - Invalid destination and zero-length packet rejection
//   - Round-robin and adaptive scheduling modes
//   - Hardware performance counter validation
//
// VERIFICATION NOTES:
//   - The scoreboard preserves expected ordering per source-destination flow.
//   - Inter-flow ordering is determined dynamically by the hardware scheduler.
//   - Output data and metadata must remain stable during backpressure.
//   - A simulation watchdog detects deadlock or incomplete packet delivery.
//================================================================================

`timescale 1ns/1ns

module switch_tb;

    //====================================================================
    // TESTBENCH CONFIGURATION
    //====================================================================

    localparam PORTS = 4;
    localparam MAX_WORDS = 128;

    // Small queues deliberately exercise congestion.
    localparam VOQ_ADDR_WIDTH = 2;
    localparam OUT_ADDR_WIDTH = 1;

    reg clk = 0;
    reg rst_n = 0;

    always #5 clk = ~clk;

    reg adaptive_mode = 0;
    reg clear_stats = 0;

    //====================================================================
    // INGRESS AND EGRESS INTERFACES
    //====================================================================

    reg [3:0] port_in_valid = 0;

    reg [31:0] port_in_data [0:3];

    wire [3:0] port_in_ready;

    wire [3:0] port_out_valid;

    wire [31:0] port_out_data [0:3];

    reg [3:0] port_out_ready = 4'b1111;

    wire [7:0] port_out_src [0:3];
    wire [7:0] port_out_qos [0:3];

    wire [3:0] port_out_first;
    wire [3:0] port_out_last;

    wire [3:0] port_out_keep [0:3];

    //====================================================================
    // PERFORMANCE COUNTERS
    //====================================================================

    wire [63:0] cycle_count;
    wire [63:0] fabric_words;

    wire [63:0] rx_words [0:3];
    wire [63:0] rx_bytes [0:3];
    wire [63:0] rx_packets [0:3];

    wire [63:0] rx_stall_cycles [0:3];

    wire [63:0] tx_words [0:3];
    wire [63:0] tx_bytes [0:3];
    wire [63:0] tx_packets [0:3];

    wire [63:0] tx_stall_cycles [0:3];

    wire [63:0] drop_packets [0:3];

    //====================================================================
    // DUT INSTANTIATION
    //====================================================================

    smart_switch_top #(
        .PORTS(PORTS),

        .VOQ_ADDR_WIDTH(VOQ_ADDR_WIDTH),
        .OUT_ADDR_WIDTH(OUT_ADDR_WIDTH)

    ) dut (

        .clk(clk),
        .rst_n(rst_n),

        .adaptive_mode(adaptive_mode),
        // Preserve the original adaptive scoring policy.
        .cfg_qos_shift(3'd2),
        .cfg_age_shift(3'd0),
        .cfg_occupancy_shift(3'd1),
        .cfg_urgent_enable(1'b1),
        .cfg_urgent_threshold(8'd255),

        .clear_stats(clear_stats),

        .port_in_valid(port_in_valid),
        .port_in_data(port_in_data),
        .port_in_ready(port_in_ready),

        .port_out_valid(port_out_valid),
        .port_out_data(port_out_data),
        .port_out_ready(port_out_ready),

        .port_out_src(port_out_src),
        .port_out_qos(port_out_qos),

        .port_out_first(port_out_first),
        .port_out_last(port_out_last),
        .port_out_keep(port_out_keep),

        .packet_locked(),
        .queue_occupancy(),

        .cycle_count(cycle_count),
        .fabric_words(fabric_words),
        .fabric_active_cycles(),

        .rx_words(rx_words),
        .rx_bytes(rx_bytes),
        .rx_packets(rx_packets),
        .rx_stall_cycles(rx_stall_cycles),

        .tx_words(tx_words),
        .tx_bytes(tx_bytes),
        .tx_packets(tx_packets),
        .tx_stall_cycles(tx_stall_cycles),

        .drop_packets(drop_packets),

        .peak_occupancy(),
        .queue_full_cycles()

    );

    //====================================================================
    // EXPECTED PACKET SCOREBOARD
    //====================================================================

    reg [31:0]
        expected_data [0:3][0:3][0:MAX_WORDS-1];

    reg [7:0]
        expected_qos [0:3][0:3][0:MAX_WORDS-1];

    reg expected_first [0:3][0:3][0:MAX_WORDS-1];

    reg expected_last [0:3][0:3][0:MAX_WORDS-1];

    reg [3:0]
        expected_keep [0:3][0:3][0:MAX_WORDS-1];

    integer wr_index [0:3][0:3];
    integer rd_index [0:3][0:3];

    integer expected_rx_words [0:3];
    integer expected_rx_bytes [0:3];
    integer expected_rx_packets [0:3];

    integer expected_tx_words [0:3];
    integer expected_tx_bytes [0:3];
    integer expected_tx_packets [0:3];

    integer expected_drops [0:3];

    // Tracks the current packet source at each output.
    integer active_source [0:3];

    // Backpressure stability checker
    reg stalled [0:3];

    reg [53:0] stalled_data [0:3];

    wire [53:0] observed_data [0:3];

    genvar g;

    generate

        for (g = 0; g < PORTS; g = g + 1)
        begin : gen_observed_data

            assign observed_data[g] = {

                port_out_src[g],
                port_out_qos[g],

                port_out_first[g],
                port_out_last[g],

                port_out_keep[g],
                port_out_data[g]

            };

        end

    endgenerate

    //====================================================================
    // REGISTER EXPECTED PACKETS
    //====================================================================

    task automatic expect_packet;

        input integer src;
        input integer dest;
        input integer qos;

        input integer length_bytes;
        input [31:0] base_data;

        integer k;
        integer words;
        integer index;

        begin

            words = (length_bytes + 3) / 4;

            for (k = 0; k < words; k = k + 1) begin

                index = wr_index[src][dest];

                if (index >= MAX_WORDS)
                    $fatal(1, "Scoreboard capacity exceeded");

                expected_data[src][dest][index] =
                    base_data + k;

                expected_qos[src][dest][index] = qos;

                expected_first[src][dest][index] =
                    (k == 0);

                expected_last[src][dest][index] =
                    (k == words - 1);

                if ((k == words - 1) &&
                    (length_bytes % 4 != 0))

                    expected_keep[src][dest][index] =
                        (1 << (length_bytes % 4)) - 1;

                else

                    expected_keep[src][dest][index] =
                        4'b1111;

                wr_index[src][dest] = index + 1;

            end

            expected_rx_words[src] =
                expected_rx_words[src] + words;

            expected_rx_bytes[src] =
                expected_rx_bytes[src] + length_bytes;

            expected_rx_packets[src] =
                expected_rx_packets[src] + 1;

            expected_tx_words[dest] =
                expected_tx_words[dest] + words;

            expected_tx_bytes[dest] =
                expected_tx_bytes[dest] + length_bytes;

            expected_tx_packets[dest] =
                expected_tx_packets[dest] + 1;

        end

    endtask

    //====================================================================
    // VALID/READY COMPLIANT TRAFFIC GENERATOR
    //====================================================================

    task automatic send_word;

        input integer port;
        input [31:0] data;

        begin

            @(negedge clk);

            port_in_valid[port] = 1'b1;
            port_in_data[port] = data;

            @(posedge clk);

            // Retain data and valid until accepted.
            while (port_in_ready[port] !== 1'b1)
                @(posedge clk);

        end

    endtask

    task automatic send_packet;

        input integer src;
        input integer dest;
        input integer qos;

        input integer length_bytes;
        input [31:0] base_data;

        reg [31:0] header;

        integer k;

        begin

            header = {
                8'hAA,
                dest[7:0],
                src[7:0],
                qos[7:0]
            };

            // Header word
            send_word(src, header);

            // Payload length word
            send_word(src, length_bytes);

            // Payload
            for (k = 0;
                 k < (length_bytes + 3) / 4;
                 k = k + 1)

                send_word(src, base_data + k);

            @(negedge clk);
            port_in_valid[src] = 1'b0;

        end

    endtask

    //====================================================================
    // OUTPUT SCOREBOARD AND PROTOCOL CHECKER
    //====================================================================

    integer out_port;
    integer source;
    integer index;

    always @(posedge clk) begin

        if (rst_n) begin

            for (out_port = 0;
                 out_port < PORTS;
                 out_port = out_port + 1) begin

                // Valid and metadata must remain stable
                // while a receiver applies backpressure.

                if (stalled[out_port]) begin

                    if (port_out_valid[out_port] !== 1'b1 ||
                        observed_data[out_port] !==
                        stalled_data[out_port])

                        $fatal(1,
                            "Output stability violation at port %0d",
                            out_port);

                end

                stalled[out_port] =
                    port_out_valid[out_port] &&
                    !port_out_ready[out_port];

                if (stalled[out_port])

                    stalled_data[out_port] =
                        observed_data[out_port];

                // Check each accepted output word.

                if (port_out_valid[out_port] &&
                    port_out_ready[out_port]) begin

                    source = port_out_src[out_port];

                    if ((^port_out_src[out_port]) === 1'bx ||
                        source >= PORTS)

                        $fatal(1, "Invalid output source");

                    index = rd_index[source][out_port];

                    if (index >= wr_index[source][out_port])

                        $fatal(1,
                            "Unexpected or duplicated output word");

                    //====================================================
                    // PAYLOAD AND METADATA CHECKING
                    //====================================================

                    if (port_out_data[out_port] !==
                        expected_data[source][out_port][index])

                        $fatal(1,
                            "Payload mismatch: source %0d output %0d",
                            source, out_port);

                    if (port_out_qos[out_port] !==
                        expected_qos[source][out_port][index])

                        $fatal(1, "QoS metadata mismatch");

                    if (port_out_keep[out_port] !==
                        expected_keep[source][out_port][index])

                        $fatal(1, "Byte-mask mismatch");

                    if (port_out_first[out_port] !==
                        expected_first[source][out_port][index])

                        $fatal(1, "First-word flag mismatch");

                    if (port_out_last[out_port] !==
                        expected_last[source][out_port][index])

                        $fatal(1, "Last-word flag mismatch");

                    //====================================================
                    // PACKET INTERLEAVING DETECTION
                    //====================================================

                    if (active_source[out_port] == -1) begin

                        if (!port_out_first[out_port])
                            $fatal(1,
                                "Packet started without first flag");

                        active_source[out_port] = source;

                    end else begin

                        if (active_source[out_port] != source ||
                            port_out_first[out_port])

                            $fatal(1,
                                "Packet interleaving detected");

                    end

                    if (port_out_last[out_port])

                        active_source[out_port] = -1;

                    rd_index[source][out_port] = index + 1;

                end

            end

        end

    end

    //====================================================================
    // SCOREBOARD DRAIN CHECK
    //====================================================================

    function automatic all_drained;

        integer a, b;

        begin

            all_drained = 1'b1;

            for (a = 0; a < PORTS; a = a + 1)

                for (b = 0; b < PORTS; b = b + 1)

                    if (rd_index[a][b] != wr_index[a][b])

                        all_drained = 1'b0;

        end

    endfunction

    task automatic wait_for_drain;

        begin

            @(negedge clk);

            while (!all_drained())
                @(negedge clk);

            // Allow pending telemetry to settle.
            repeat (5) @(negedge clk);

        end

    endtask

    //====================================================================
    // MAIN TEST SEQUENCE
    //====================================================================

    integer i, j;
    integer total_words;

    initial begin

        $dumpfile("build/switch_tb.vcd");
        $dumpvars(0, switch_tb);

        total_words = 0;

        for (i = 0; i < PORTS; i = i + 1) begin

            port_in_data[i] = 0;

            active_source[i] = -1;

            stalled[i] = 0;
            stalled_data[i] = 0;

            expected_rx_words[i] = 0;
            expected_rx_bytes[i] = 0;
            expected_rx_packets[i] = 0;

            expected_tx_words[i] = 0;
            expected_tx_bytes[i] = 0;
            expected_tx_packets[i] = 0;

            expected_drops[i] = 0;

            for (j = 0; j < PORTS; j = j + 1) begin

                wr_index[i][j] = 0;
                rd_index[i][j] = 0;

            end

        end

        repeat (3) @(negedge clk);
        rst_n = 1;

        //================================================================
        // TEST 1: PARALLEL ROUTING - ROUND ROBIN
        //================================================================

        $display("TEST 1: Parallel routing");

        adaptive_mode = 0;

        expect_packet(0, 0, 1, 8, 32'h10000000);
        expect_packet(1, 1, 2, 8, 32'h20000000);
        expect_packet(2, 2, 3, 8, 32'h30000000);
        expect_packet(3, 3, 0, 8, 32'h40000000);

        fork

            send_packet(0, 0, 1, 8, 32'h10000000);
            send_packet(1, 1, 2, 8, 32'h20000000);
            send_packet(2, 2, 3, 8, 32'h30000000);
            send_packet(3, 3, 0, 8, 32'h40000000);

        join

        wait_for_drain();

        $display("PASS: Parallel routing");

        //================================================================
        // TEST 2: ADAPTIVE CONTENDED ROUTING
        //================================================================

        $display("TEST 2: Adaptive contention");

        adaptive_mode = 1;

        expect_packet(0, 1, 0, 12, 32'h50000000);
        expect_packet(1, 1, 3, 16, 32'h60000000);
        expect_packet(2, 1, 2, 6,  32'h70000000);
        expect_packet(3, 3, 1, 4,  32'h80000000);

        fork

            send_packet(0, 1, 0, 12, 32'h50000000);
            send_packet(1, 1, 3, 16, 32'h60000000);
            send_packet(2, 1, 2, 6,  32'h70000000);
            send_packet(3, 3, 1, 4,  32'h80000000);

        join

        wait_for_drain();

        $display("PASS: Adaptive contention");

        //================================================================
        // TEST 3: SUSTAINED OUTPUT BACKPRESSURE
        //================================================================

        $display("TEST 3: Backpressure");

        port_out_ready[2] = 0;

        expect_packet(0, 2, 1, 48, 32'h90000000);
        expect_packet(1, 2, 3, 16, 32'hA0000000);
        expect_packet(2, 3, 2, 8,  32'hB0000000);

        fork

            send_packet(0, 2, 1, 48, 32'h90000000);

            send_packet(1, 2, 3, 16, 32'hA0000000);

            send_packet(2, 3, 2, 8, 32'hB0000000);

            begin

                // Keep output 2 blocked long enough
                // to fill its egress and ingress queues.

                repeat (40) @(negedge clk);

                port_out_ready[2] = 1;

            end

        join

        wait_for_drain();

        if ((rx_stall_cycles[0] +
             rx_stall_cycles[1]) == 0)

            $fatal(1, "Ingress backpressure not exercised");

        if (tx_stall_cycles[2] == 0)

            $fatal(1, "Egress backpressure not exercised");

        $display("PASS: Backpressure");

        //================================================================
        // TEST 4: MALFORMED PACKETS AND RECOVERY
        //================================================================

        $display("TEST 4: Malformed packets");

        expected_drops[3] = 2;

        // Invalid destination: port 4 does not exist.
        send_packet(3, 4, 1, 8, 32'hC0000000);

        // Zero-length packet.
        send_packet(3, 0, 1, 0, 32'h00000000);

        // Verify parser recovery using a valid packet.
        expect_packet(3, 0, 2, 7, 32'hD0000000);

        send_packet(3, 0, 2, 7, 32'hD0000000);

        wait_for_drain();

        $display("PASS: Malformed packet recovery");

        //================================================================
        // TEST 5: PERFORMANCE COUNTER VERIFICATION
        //================================================================

        $display("TEST 5: Performance counters");

        for (i = 0; i < PORTS; i = i + 1) begin

            if (rx_words[i] !== expected_rx_words[i] ||
                rx_bytes[i] !== expected_rx_bytes[i] ||
                rx_packets[i] !== expected_rx_packets[i])

                $fatal(1,
                    "Ingress counter mismatch at port %0d", i);

            if (tx_words[i] !== expected_tx_words[i] ||
                tx_bytes[i] !== expected_tx_bytes[i] ||
                tx_packets[i] !== expected_tx_packets[i])

                $fatal(1,
                    "Egress counter mismatch at port %0d", i);

            if (drop_packets[i] !== expected_drops[i])

                $fatal(1,
                    "Drop counter mismatch at port %0d", i);

            total_words =
                total_words + expected_rx_words[i];

        end

        if (fabric_words !== total_words)

            $fatal(1, "Fabric transfer counter mismatch");

        for (i = 0; i < PORTS; i = i + 1)

            if (active_source[i] != -1)

                $fatal(1, "Incomplete packet at output");

        $display("PASS: Performance counters");

        //================================================================
        // FINAL SIMULATION REPORT
        //================================================================

        $display("========================================");
        $display("ALL SMART SWITCH TESTS PASSED");
        $display("========================================");

        $display("Total cycles: %0d", cycle_count);

        $display("Fabric transfers: %0d", fabric_words);

        for (i = 0; i < PORTS; i = i + 1) begin

            $display(
                "Port %0d | RX words=%0d bytes=%0d packets=%0d",
                i, rx_words[i], rx_bytes[i], rx_packets[i]
            );

            $display(
                "Port %0d | TX words=%0d bytes=%0d packets=%0d",
                i, tx_words[i], tx_bytes[i], tx_packets[i]
            );

            $display(
                "Port %0d | RX stalls=%0d TX stalls=%0d drops=%0d",
                i, rx_stall_cycles[i],
                tx_stall_cycles[i], drop_packets[i]
            );

        end

        $finish;

    end

    //====================================================================
    // SIMULATION WATCHDOG
    //====================================================================

    initial begin

        #100000;

        $fatal(1, "Simulation timeout: possible deadlock");

    end

endmodule