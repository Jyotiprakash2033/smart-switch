`timescale 1ns/1ns

module stream_packet_parser_tb;

    reg clk = 0;
    reg rst_n = 0;

    always #5 clk = ~clk;

    reg s_valid = 0;
    reg [31:0] s_data = 0;
    wire s_ready;

    wire m_valid;
    wire [31:0] m_data;
    reg m_ready = 0;

    wire [1:0] m_dest;
    wire [7:0] m_src, m_qos;

    wire m_first, m_last;
    wire [3:0] m_keep;
    wire dropped_packet;

    stream_packet_parser dut (
        .clk(clk),
        .rst_n(rst_n),

        .s_valid(s_valid),
        .s_data(s_data),
        .s_ready(s_ready),

        .m_valid(m_valid),
        .m_data(m_data),
        .m_ready(m_ready),

        .m_dest(m_dest),
        .m_src(m_src),
        .m_qos(m_qos),

        .m_first(m_first),
        .m_last(m_last),
        .m_keep(m_keep),

        .dropped_packet(dropped_packet)
    );

    task check_word;
        input [31:0] data;
        input ready;

        input expected_ready;
        input expected_valid;
        input expected_first;
        input expected_last;
        input [3:0] expected_keep;

        begin
            @(negedge clk);

            s_valid = 1;
            s_data  = data;
            m_ready = ready;

            @(posedge clk);

            if (s_ready !== expected_ready)
                $fatal(1, "Ready mismatch");

            if (m_valid !== expected_valid)
                $fatal(1, "Valid mismatch");

            if (m_valid) begin
                if (m_data !== data)
                    $fatal(1, "Data mismatch");

                if (m_dest !== 2 ||
                    m_src !== 1 ||
                    m_qos !== 3)
                    $fatal(1, "Metadata mismatch");

                if (m_first !== expected_first)
                    $fatal(1, "First-word mismatch");

                if (m_last !== expected_last)
                    $fatal(1, "Last-word mismatch");

                if (m_keep !== expected_keep)
                    $fatal(1, "Byte-mask mismatch");
            end
        end
    endtask

    initial begin

        repeat (2) @(negedge clk);
        rst_n = 1;

        // Valid packet: destination 2, source 1, QoS 3
        check_word(32'hAA020103, 1, 1, 0, 0, 0, 0);

        // Payload: 6 bytes
        check_word(32'd6, 1, 1, 0, 0, 0, 0);

        // First payload word stalled
        check_word(32'h12345678, 0, 0, 1, 1, 0, 4'b1111);

        // Same payload word accepted
        check_word(32'h12345678, 1, 1, 1, 1, 0, 4'b1111);

        // Final partial word
        check_word(32'h0000ABCD, 1, 1, 1, 0, 1, 4'b0011);

        // Invalid destination 4
        check_word(32'hAA040103, 1, 1, 0, 0, 0, 0);
        check_word(32'd4,       1, 1, 0, 0, 0, 0);
        check_word(32'hDEADBEEF, 1, 1, 0, 0, 0, 0);

        // Zero-length packet
        check_word(32'hAA020103, 1, 1, 0, 0, 0, 0);
        check_word(32'd0,       1, 1, 0, 0, 0, 0);

        // Verify recovery with another valid packet
        check_word(32'hAA020103, 1, 1, 0, 0, 0, 0);
        check_word(32'd4,       1, 1, 0, 0, 0, 0);
        check_word(32'hCAFEBABE, 1, 1, 1, 1, 1, 4'b1111);

        $display("PASS: All streaming parser tests passed");
        $finish;

    end

endmodule