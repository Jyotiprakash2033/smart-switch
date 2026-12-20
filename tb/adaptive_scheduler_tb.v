`timescale 1ns/1ns

module adaptive_scheduler_tb;

    reg clk = 0;
    reg rst_n = 0;

    always #5 clk = ~clk;

    reg adaptive_mode = 1;

    // Runtime scheduling configuration
    reg [2:0] cfg_qos_shift = 2;
    reg [2:0] cfg_age_shift = 0;
    reg [2:0] cfg_occupancy_shift = 1;
    reg cfg_urgent_enable = 1;
    reg [7:0] cfg_urgent_threshold = 255;


    reg [3:0] req [0:3];
    reg [3:0] last [0:3];

    reg [7:0] qos [0:3][0:3];
    reg [4:0] occupancy [0:3][0:3];

    reg [3:0] out_ready = 4'b1111;

    wire [3:0] grant [0:3];
    wire [3:0] locked;

    adaptive_scheduler #(
        .PORTS(4),
        .ADDR_WIDTH(4)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .adaptive_mode(adaptive_mode),
        .cfg_qos_shift(cfg_qos_shift),
        .cfg_age_shift(cfg_age_shift),
        .cfg_occupancy_shift(cfg_occupancy_shift),
        .cfg_urgent_enable(cfg_urgent_enable),
        .cfg_urgent_threshold(cfg_urgent_threshold),


        .req(req),
        .last(last),
        .qos(qos),
        .occupancy(occupancy),

        .out_ready(out_ready),
        .grant(grant),
        .locked(locked)
    );

    integer i, j;

    task check_grants;

        input [3:0] g0, g1, g2, g3;

        begin
            @(posedge clk);

            if (grant[0] !== g0 ||
                grant[1] !== g1 ||
                grant[2] !== g2 ||
                grant[3] !== g3)

                $fatal(1, "Grant mismatch: %b %b %b %b",
                       grant[0], grant[1],
                       grant[2], grant[3]);

        end

    endtask

    initial begin

        for (i = 0; i < 4; i = i + 1) begin

            req[i]  = 0;
            last[i] = 4'b1111;

            for (j = 0; j < 4; j = j + 1) begin

                qos[i][j] = 0;
                occupancy[i][j] = 0;

            end

        end

        repeat (2) @(negedge clk);
        rst_n = 1;

        // TEST 1: Higher QoS wins contention
        req[0] = 4'b0001;
        req[1] = 4'b0001;

        qos[0][0] = 1;
        qos[1][0] = 3;

        last[1][0] = 0;

        check_grants(0, 1, 0, 0);

        // TEST 2: Packet lock and backpressure
        @(negedge clk);

        out_ready[0] = 0;

        req[1] = 4'b0010;
        req[2] = 4'b0010;

        // Input 1 remains reserved by output 0.
        // Input 2 can independently use output 1.

        check_grants(0, 0, 2, 0);

        // TEST 3: Finish locked packet
        @(negedge clk);

        out_ready = 4'b1111;

        req[1] = 4'b0011;
        last[1][0] = 1;

        req[2] = 0;

        check_grants(0, 1, 0, 0);

        // TEST 4: Another input gets released output
        @(negedge clk);

        req[1] = 0;

        check_grants(1, 0, 0, 0);

        // TEST 5: One input requesting two outputs
        @(negedge clk);

        req[0] = 4'b0011;

        @(posedge clk);

        if (grant[0] !== 4'b0001 &&
            grant[0] !== 4'b0010)

            $fatal(1, "Multiple grants for one input");

        // TEST 6: Verify round-robin mode
        @(negedge clk);

        rst_n = 0;

        for (i = 0; i < 4; i = i + 1)
            req[i] = 0;

        @(negedge clk);

        rst_n = 1;
        adaptive_mode = 0;

        req[0] = 4'b0001;
        req[1] = 4'b0001;

        check_grants(1, 0, 0, 0);
        check_grants(0, 1, 0, 0);


        // TEST 7: Changing runtime weights changes the selected queue.
        @(negedge clk);
        rst_n = 0;
        for (i = 0; i < 4; i = i + 1)
            req[i] = 0;

        @(negedge clk);
        rst_n = 1;
        adaptive_mode = 1;
        cfg_urgent_enable = 0;
        cfg_qos_shift = 0;
        cfg_age_shift = 0;
        cfg_occupancy_shift = 4;

        req[0] = 4'b0001;
        req[1] = 4'b0001;
        last[0][0] = 1;
        last[1][0] = 1;
        qos[0][0] = 3;
        qos[1][0] = 0;
        occupancy[0][0] = 1;
        occupancy[1][0] = 8;

        // Occupancy-heavy configuration selects the deeper queue.
        check_grants(0, 1, 0, 0);

        @(negedge clk);
        cfg_qos_shift = 5;
        cfg_occupancy_shift = 0;

        // QoS-heavy configuration selects the higher-priority queue.
        check_grants(1, 0, 0, 0);

        $display("PASS: All adaptive scheduler tests passed");
        $finish;

    end

endmodule
