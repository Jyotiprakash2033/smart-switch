//================================================================================
// Adaptive QoS Scheduler - Congestion and Age-Aware Hardware Arbitration
//================================================================================
// Performs conflict-free matching between ingress Virtual Output Queues
// and available egress ports using configurable arbitration modes.
//
// FEATURES:
//   - Round-robin and adaptive QoS scheduling modes
//   - Traffic-aware priority scoring using QoS, age, and queue occupancy
//   - Saturating waiting-time counters
//   - Packet-level ownership locking
//   - Output backpressure-aware grant generation
//   - Conflict-free input-output matching
//
// ADAPTIVE PRIORITY SCORE:
//   Score = (4 * QoS) + Waiting_Age + (2 * Queue_Occupancy)
//
// DESIGN NOTES:
//   - At most one transfer per input and output is granted each cycle.
//   - Packet ownership is retained until the final word is transferred.
//   - Arbitration state advances following successful transfers.
//   - Saturated age counters receive urgent scheduling priority.
//   - Greedy matching does not guarantee maximum-cardinality matching.
//================================================================================

`timescale 1ns/1ns

module adaptive_scheduler #(
    parameter PORTS = 4,
    parameter PORT_W = (PORTS > 1) ? $clog2(PORTS) : 1,
    parameter ADDR_WIDTH = 4,
    parameter AGE_WIDTH = 8
)(
    input clk,
    input rst_n,

    // 0 = Round Robin
    // 1 = Adaptive Scheduling
    input adaptive_mode,

    // Queue matrix: [input][destination]
    input [PORTS-1:0] req [0:PORTS-1],
    input [PORTS-1:0] last [0:PORTS-1],

    input [7:0] qos [0:PORTS-1][0:PORTS-1],

    input [ADDR_WIDTH:0]
        occupancy [0:PORTS-1][0:PORTS-1],

    // Output FIFO availability
    input [PORTS-1:0] out_ready,

    // Successful transfer grants: [input][destination]
    output reg [PORTS-1:0] grant [0:PORTS-1],

    // Packet-lock telemetry
    output reg [PORTS-1:0] locked
);

    localparam SCORE_WIDTH =
        AGE_WIDTH + ADDR_WIDTH + 12;

    // Round-robin pointers
    reg [PORT_W-1:0] rr_input [0:PORTS-1];
    reg [PORT_W-1:0] rr_output;

    // Packet owner for each output
    reg [PORT_W-1:0] owner [0:PORTS-1];

    // Waiting-time counters
    reg [AGE_WIDTH-1:0]
        age [0:PORTS-1][0:PORTS-1];

    reg [PORTS-1:0] input_taken;
    reg any_grant;

    integer i;
    integer j;

    integer out_offset;
    integer in_offset;

    integer out_idx;
    integer in_idx;
    integer best_input;

    reg [SCORE_WIDTH-1:0] score;
    reg [SCORE_WIDTH-1:0] best_score;

    //==================================================
    // Next port with wraparound
    //==================================================

    function automatic [PORT_W-1:0] next_port;

        input [PORT_W-1:0] current_port;

        begin
            if (current_port == PORTS - 1)
                next_port = 0;
            else
                next_port = current_port + 1'b1;
        end

    endfunction

    //==================================================
    // Adaptive scoring function
    //==================================================

    function automatic [SCORE_WIDTH-1:0] calculate_score;

        input [7:0] queue_qos;
        input [AGE_WIDTH-1:0] queue_age;
        input [ADDR_WIDTH:0] queue_occupancy;

        begin

            // Urgent priority for saturated age counter
            if (&queue_age)
                calculate_score = {SCORE_WIDTH{1'b1}};

            else
                calculate_score =
                    (queue_qos << 2) +
                    queue_age +
                    (queue_occupancy << 1);

        end

    endfunction

    //==================================================
    // Conflict-free combinational matching
    //==================================================

    always @(*) begin

        for (i = 0; i < PORTS; i = i + 1)
            grant[i] = 0;

        input_taken = 0;
        any_grant   = 0;

        best_input = -1;
        best_score = 0;
        score      = 0;
        out_idx    = 0;
        in_idx     = 0;

        if (rst_n) begin

            // STEP 1: Reserve inputs associated with
            // existing packet locks.
            for (j = 0; j < PORTS; j = j + 1) begin

                if (locked[j])
                    input_taken[owner[j]] = 1'b1;

            end

            // STEP 2: Service existing packet locks.
            for (j = 0; j < PORTS; j = j + 1) begin

                if (locked[j] &&
                    out_ready[j] &&
                    req[owner[j]][j]) begin

                    grant[owner[j]][j] = 1'b1;
                    any_grant = 1'b1;

                end

            end

            // STEP 3: Match unlocked output ports.
            for (out_offset = 0;
                 out_offset < PORTS;
                 out_offset = out_offset + 1) begin

                out_idx = rr_output + out_offset;

                if (out_idx >= PORTS)
                    out_idx = out_idx - PORTS;

                if (!locked[out_idx] &&
                    out_ready[out_idx]) begin

                    best_input = -1;
                    best_score = 0;

                    // Examine input candidates in
                    // round-robin priority order.
                    for (in_offset = 0;
                         in_offset < PORTS;
                         in_offset = in_offset + 1) begin

                        in_idx = rr_input[out_idx] +
                                 in_offset;

                        if (in_idx >= PORTS)
                            in_idx = in_idx - PORTS;

                        if (req[in_idx][out_idx] &&
                            !input_taken[in_idx]) begin

                            if (adaptive_mode)
                                score = calculate_score(
                                    qos[in_idx][out_idx],
                                    age[in_idx][out_idx],
                                    occupancy[in_idx][out_idx]
                                );
                            else
                                score = 0;

                            if ((best_input == -1) ||
                                (score > best_score)) begin

                                best_input = in_idx;
                                best_score = score;

                            end

                        end

                    end

                    // Reserve selected input.
                    if (best_input != -1) begin

                        grant[best_input][out_idx] = 1'b1;

                        input_taken[best_input] = 1'b1;
                        any_grant = 1'b1;

                    end

                end

            end

        end

    end

    //==================================================
    // Sequential arbitration state
    //==================================================

    integer p;
    integer q;

    always @(posedge clk or negedge rst_n) begin

        if (!rst_n) begin

            locked    <= 0;
            rr_output <= 0;

            for (p = 0; p < PORTS; p = p + 1) begin

                owner[p]    <= 0;
                rr_input[p] <= 0;

                for (q = 0; q < PORTS; q = q + 1)
                    age[p][q] <= 0;

            end

        end else begin

            if (any_grant)
                rr_output <= next_port(rr_output);

            for (p = 0; p < PORTS; p = p + 1) begin

                for (q = 0; q < PORTS; q = q + 1) begin

                    // Update waiting-time counters.
                    if (!req[p][q] || grant[p][q])
                        age[p][q] <= 0;

                    else if (!(&age[p][q]))
                        age[p][q] <= age[p][q] + 1'b1;

                    // Update packet ownership only
                    // after a successful transfer.
                    if (grant[p][q]) begin

                        if (last[p][q]) begin

                            locked[q] <= 1'b0;

                            rr_input[q] <= next_port(p);

                        end else begin

                            locked[q] <= 1'b1;
                            owner[q]  <= p;

                        end

                    end

                end

            end

        end

    end

endmodule