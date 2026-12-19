`timescale 1ns/1ns

module crossbar_switch_tb;

    reg [3:0] grant [0:3];

    reg [31:0] q_data [0:3][0:3];

    reg [7:0] q_src [0:3][0:3];
    reg [7:0] q_qos [0:3][0:3];

    reg [3:0] q_first [0:3];
    reg [3:0] q_last  [0:3];

    reg [3:0] q_keep [0:3][0:3];

    wire [3:0] out_valid;

    wire [31:0] out_data [0:3];
    wire [7:0] out_src [0:3];
    wire [7:0] out_qos [0:3];

    wire [3:0] out_first;
    wire [3:0] out_last;

    wire [3:0] out_keep [0:3];

    crossbar_switch dut (
        .grant(grant),

        .q_data(q_data),
        .q_src(q_src),
        .q_qos(q_qos),

        .q_first(q_first),
        .q_last(q_last),
        .q_keep(q_keep),

        .out_valid(out_valid),

        .out_data(out_data),
        .out_src(out_src),
        .out_qos(out_qos),

        .out_first(out_first),
        .out_last(out_last),
        .out_keep(out_keep)
    );

    integer i, j, k;

    task check_route;

        input integer src;
        input integer dest;

        begin

            if (out_valid[dest] !== 1'b1)
                $fatal(1, "Missing output valid");

            if (out_data[dest] !== q_data[src][dest])
                $fatal(1, "Payload routing error");

            if (out_src[dest] !== q_src[src][dest])
                $fatal(1, "Source metadata error");

            if (out_qos[dest] !== q_qos[src][dest])
                $fatal(1, "QoS metadata error");

            if (out_first[dest] !== q_first[src][dest])
                $fatal(1, "First flag error");

            if (out_last[dest] !== q_last[src][dest])
                $fatal(1, "Last flag error");

            if (out_keep[dest] !== q_keep[src][dest])
                $fatal(1, "Byte mask error");

        end

    endtask

    initial begin

        // Initialize unique data and metadata.
        for (i = 0; i < 4; i = i + 1) begin

            grant[i]   = 0;
            q_first[i] = 4'b0101;
            q_last[i]  = 4'b1010;

            for (j = 0; j < 4; j = j + 1) begin

                q_data[i][j] = 32'h10000000 +
                               (i * 16) + j;

                q_src[i][j] = i;
                q_qos[i][j] = j;

                q_keep[i][j] =
                    (j == 3) ? 4'b0011 : 4'b1111;

            end

        end

        #1;

        // TEST 1: Idle switching fabric
        if (out_valid !== 4'b0000)
            $fatal(1, "Unexpected valid while idle");

        // TEST 2: Check all 16 possible routes
        for (i = 0; i < 4; i = i + 1) begin

            for (j = 0; j < 4; j = j + 1) begin

                for (k = 0; k < 4; k = k + 1)
                    grant[k] = 0;

                grant[i][j] = 1'b1;

                #1;

                if (out_valid !== (4'b0001 << j))
                    $fatal(1, "Unexpected output grant");

                check_route(i, j);

            end

        end

        // TEST 3: Four simultaneous transfers
        grant[0] = 4'b0100; // Input 0 -> Output 2
        grant[1] = 4'b0001; // Input 1 -> Output 0
        grant[2] = 4'b1000; // Input 2 -> Output 3
        grant[3] = 4'b0010; // Input 3 -> Output 1

        #1;

        if (out_valid !== 4'b1111)
            $fatal(1, "Parallel switching failed");

        check_route(0, 2);
        check_route(1, 0);
        check_route(2, 3);
        check_route(3, 1);

        // TEST 4: Return to idle
        for (i = 0; i < 4; i = i + 1)
            grant[i] = 0;

        #1;

        if (out_valid !== 4'b0000)
            $fatal(1, "Idle recovery failed");

        $display("PASS: All crossbar switch tests passed");
        $finish;

    end

endmodule