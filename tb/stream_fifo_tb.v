`timescale 1ns/1ns

module stream_fifo_tb;

    reg clk = 0;
    reg rst_n = 0;

    always #5 clk = ~clk;

    reg s_valid = 0;
    reg [31:0] s_data = 0;
    wire s_ready;

    wire m_valid;
    wire [31:0] m_data;
    reg m_ready = 0;

    wire [2:0] occupancy;
    wire full, empty;

    stream_fifo #(
        .DATA_WIDTH(32),
        .ADDR_WIDTH(2)
    ) dut (
        .clk(clk),
        .rst_n(rst_n),
        .s_valid(s_valid),
        .s_data(s_data),
        .s_ready(s_ready),
        .m_valid(m_valid),
        .m_data(m_data),
        .m_ready(m_ready),
        .occupancy(occupancy),
        .full(full),
        .empty(empty)
    );

    task check_cycle;
        input valid;
        input [31:0] data;
        input ready;
        input expected_ready;
        input expected_valid;
        input [31:0] expected_data;

        begin
            @(negedge clk);

            s_valid = valid;
            s_data  = data;
            m_ready = ready;

            @(posedge clk);

            if (s_ready !== expected_ready)
                $fatal(1, "Input ready mismatch");

            if (m_valid !== expected_valid)
                $fatal(1, "Output valid mismatch");

            if (expected_valid && m_data !== expected_data)
                $fatal(1, "Data mismatch: expected %h, got %h",
                       expected_data, m_data);
        end
    endtask

    initial begin
        repeat (2) @(negedge clk);
        rst_n = 1;

        // Fill all four FIFO locations
        check_cycle(1, 10, 0, 1, 0, 0);
        check_cycle(1, 20, 0, 1, 1, 10);
        check_cycle(1, 30, 0, 1, 1, 10);
        check_cycle(1, 40, 0, 1, 1, 10);

        // Full FIFO must apply backpressure
        check_cycle(1, 50, 0, 0, 1, 10);

        // Read and write simultaneously while full
        check_cycle(1, 50, 1, 1, 1, 10);

        // Drain FIFO and verify ordering
        check_cycle(0, 0, 1, 1, 1, 20);
        check_cycle(0, 0, 1, 1, 1, 30);
        check_cycle(0, 0, 1, 1, 1, 40);
        check_cycle(0, 0, 1, 1, 1, 50);

        // Verify empty state
        check_cycle(0, 0, 1, 1, 0, 0);

        $display("PASS: All streaming FIFO tests passed");
        $finish;
    end

endmodule