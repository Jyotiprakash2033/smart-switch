`timescale 1ns/1ns

module virtual_output_queues_tb;

    reg clk = 0;
    reg rst_n = 0;

    always #5 clk = ~clk;

    reg s_valid = 0;
    wire s_ready;

    reg [31:0] s_data = 0;
    reg [1:0] s_dest = 0;
    reg [7:0] s_src = 1;
    reg [7:0] s_qos = 3;

    reg s_first = 0;
    reg s_last = 0;
    reg [3:0] s_keep = 4'b1111;

    wire [3:0] m_valid;
    reg [3:0] m_ready = 0;

    wire [31:0] m_data [0:3];
    wire [7:0] m_src [0:3];
    wire [7:0] m_qos [0:3];

    wire [3:0] m_first;
    wire [3:0] m_last;
    wire [3:0] m_keep [0:3];

    wire [1:0] occupancy [0:3];
    wire [3:0] full, empty;

    virtual_output_queues #(
        .PORTS(4),
        .ADDR_WIDTH(1)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),

        .s_valid(s_valid),
        .s_ready(s_ready),
        .s_data(s_data),
        .s_dest(s_dest),
        .s_src(s_src),
        .s_qos(s_qos),
        .s_first(s_first),
        .s_last(s_last),
        .s_keep(s_keep),

        .m_valid(m_valid),
        .m_ready(m_ready),
        .m_data(m_data),
        .m_src(m_src),
        .m_qos(m_qos),
        .m_first(m_first),
        .m_last(m_last),
        .m_keep(m_keep),

        .occupancy(occupancy),
        .full(full),
        .empty(empty)
    );

    task push_word;
        input [1:0] dest;
        input [31:0] data;
        input first_flag;
        input last_flag;

        begin
            @(negedge clk);

            s_valid = 1;
            s_dest  = dest;
            s_data  = data;
            s_first = first_flag;
            s_last  = last_flag;

            @(posedge clk);

            if (s_ready !== 1'b1)
                $fatal(1, "Unexpected backpressure");

            @(negedge clk);
            s_valid = 0;
        end
    endtask

    task pop_word;
        input [1:0] dest;
        input [31:0] expected_data;
        input expected_first;
        input expected_last;

        begin
            @(negedge clk);

            m_ready = 4'b0000;
            m_ready[dest] = 1'b1;

            @(posedge clk);

            if (m_valid[dest] !== 1'b1)
                $fatal(1, "Queue unexpectedly empty");

            if (m_data[dest] !== expected_data)
                $fatal(1, "Payload mismatch");

            if (m_first[dest] !== expected_first ||
                m_last[dest] !== expected_last)
                $fatal(1, "Packet boundary mismatch");

            if (m_src[dest] !== 8'd1 ||
                m_qos[dest] !== 8'd3 ||
                m_keep[dest] !== 4'b1111)
                $fatal(1, "Metadata mismatch");

            @(negedge clk);
            m_ready = 0;
        end
    endtask

    initial begin

        repeat (2) @(negedge clk);
        rst_n = 1;

        // Fill destination queue 0
        push_word(0, 32'hAAAA0001, 1, 0);
        push_word(0, 32'hAAAA0002, 0, 1);

        if (full[0] !== 1'b1)
            $fatal(1, "Queue 0 should be full");

        // Queue 1 must still accept traffic
        push_word(1, 32'hBBBB0001, 1, 1);

        // Service queue 1 despite queue 0 being full
        pop_word(1, 32'hBBBB0001, 1, 1);

        if (occupancy[0] !== 2)
            $fatal(1, "Queue isolation failure");

        // Verify backpressure on the full queue
        @(negedge clk);

        s_valid = 1;
        s_dest  = 0;
        s_data  = 32'hCCCC0001;
        s_first = 1;
        s_last  = 1;

        @(posedge clk);

        if (s_ready !== 1'b0)
            $fatal(1, "Full queue accepted new data");

        // Simultaneous dequeue and enqueue
        @(negedge clk);
        m_ready[0] = 1;

        @(posedge clk);

        if (s_ready !== 1'b1 ||
            m_valid[0] !== 1'b1 ||
            m_data[0] !== 32'hAAAA0001)
            $fatal(1, "Simultaneous transfer failed");

        @(negedge clk);
        s_valid = 0;
        m_ready = 0;

        // Verify FIFO ordering and metadata
        pop_word(0, 32'hAAAA0002, 0, 1);
        pop_word(0, 32'hCCCC0001, 1, 1);

        if (empty !== 4'b1111)
            $fatal(1, "Queues should all be empty");

        $display("PASS: All VOQ tests passed");
        $finish;

    end

endmodule