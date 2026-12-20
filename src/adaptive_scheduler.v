//================================================================================
// Adaptive QoS Scheduler - Programmable Congestion and Age-Aware Arbitration
//================================================================================
// Matches ingress Virtual Output Queues to available egress ports using
// centralized, conflict-free, packet-aware arbitration.
//
// FEATURES:
//   - Round-robin and adaptive scheduling modes
//   - Runtime-programmable QoS, age, and occupancy weights
//   - Saturating queue-age counters and configurable urgency threshold
//   - Packet-level ownership locking and backpressure-aware grants
//
// ADAPTIVE SCORE:
//   Score = (QoS << cfg_qos_shift)
//         + (Age >> cfg_age_shift)
//         + (Occupancy << cfg_occupancy_shift)
//
// DESIGN NOTES:
//   - At most one transfer per input and output is granted each cycle.
//   - A packet lock reserves both endpoints until its final word transfers.
//   - Urgent queued traffic receives the maximum score when enabled.
//   - Weights use shifts rather than general-purpose multipliers.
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
    input adaptive_mode,

    // Runtime scheduling configuration
    input [2:0] cfg_qos_shift,
    input [2:0] cfg_age_shift,
    input [2:0] cfg_occupancy_shift,
    input cfg_urgent_enable,
    input [AGE_WIDTH-1:0] cfg_urgent_threshold,

    // Queue matrix: [input][destination]
    input [PORTS-1:0] req [0:PORTS-1],
    input [PORTS-1:0] last [0:PORTS-1],
    input [7:0] qos [0:PORTS-1][0:PORTS-1],
    input [ADDR_WIDTH:0] occupancy [0:PORTS-1][0:PORTS-1],

    input [PORTS-1:0] out_ready,
    output reg [PORTS-1:0] grant [0:PORTS-1],
    output reg [PORTS-1:0] locked
);

    //========================================================================
    // SCORE WIDTH AND ARBITRATION STATE
    //========================================================================

    localparam QOS_TERM_WIDTH = 8 + 7;
    localparam OCC_TERM_WIDTH = ADDR_WIDTH + 1 + 7;
    localparam MAX_TERM_WIDTH =
        (QOS_TERM_WIDTH > OCC_TERM_WIDTH) ?
        QOS_TERM_WIDTH : OCC_TERM_WIDTH;

    localparam SCORE_WIDTH =
        ((AGE_WIDTH > MAX_TERM_WIDTH) ?
         AGE_WIDTH : MAX_TERM_WIDTH) + 2;

    reg [PORT_W-1:0] rr_input [0:PORTS-1];
    reg [PORT_W-1:0] rr_output;
    reg [PORT_W-1:0] owner [0:PORTS-1];
    reg [AGE_WIDTH-1:0] age [0:PORTS-1][0:PORTS-1];

    reg [PORTS-1:0] input_taken;
    reg any_grant;

    integer i, j;
    integer out_offset, in_offset;
    integer out_idx, in_idx, best_input;
    reg [SCORE_WIDTH-1:0] score, best_score;

    //========================================================================
    // WRAPAROUND AND PROGRAMMABLE SCORE FUNCTIONS
    //========================================================================

    function automatic [PORT_W-1:0] next_port;
        input [PORT_W-1:0] current_port;
        begin
            if (current_port == PORTS - 1)
                next_port = 0;
            else
                next_port = current_port + 1'b1;
        end
    endfunction

    function automatic [SCORE_WIDTH-1:0] calculate_score;
        input [7:0] queue_qos;
        input [AGE_WIDTH-1:0] queue_age;
        input [ADDR_WIDTH:0] queue_occupancy;
        input [2:0] qos_shift;
        input [2:0] age_shift;
        input [2:0] occupancy_shift;
        input urgent_enable;
        input [AGE_WIDTH-1:0] urgent_threshold;

        reg [SCORE_WIDTH-1:0] qos_term;
        reg [SCORE_WIDTH-1:0] age_term;
        reg [SCORE_WIDTH-1:0] occupancy_term;

        begin
            // Explicit widening prevents truncation before shifting.
            qos_term = queue_qos;
            age_term = queue_age;
            occupancy_term = queue_occupancy;

            qos_term = qos_term << qos_shift;
            age_term = age_term >> age_shift;
            occupancy_term = occupancy_term << occupancy_shift;

            if (urgent_enable && queue_age >= urgent_threshold)
                calculate_score = {SCORE_WIDTH{1'b1}};
            else
                calculate_score = qos_term + age_term + occupancy_term;
        end
    endfunction

    //========================================================================
    // CONFLICT-FREE COMBINATIONAL MATCHING
    //========================================================================

    always @(*) begin
        for (i = 0; i < PORTS; i = i + 1)
            grant[i] = 0;

        input_taken = 0;
        any_grant = 0;
        best_input = -1;
        best_score = 0;
        score = 0;
        out_idx = 0;
        in_idx = 0;

        if (rst_n) begin
            // Reserve all inputs that own an unfinished packet.
            for (j = 0; j < PORTS; j = j + 1) begin
                if (locked[j])
                    input_taken[owner[j]] = 1'b1;
            end

            // Service existing packet owners first.
            for (j = 0; j < PORTS; j = j + 1) begin
                if (locked[j] && out_ready[j] && req[owner[j]][j]) begin
                    grant[owner[j]][j] = 1'b1;
                    any_grant = 1'b1;
                end
            end

            // Match free outputs using rotating output order.
            for (out_offset = 0; out_offset < PORTS;
                 out_offset = out_offset + 1) begin
                out_idx = rr_output + out_offset;
                if (out_idx >= PORTS)
                    out_idx = out_idx - PORTS;

                if (!locked[out_idx] && out_ready[out_idx]) begin
                    best_input = -1;
                    best_score = 0;

                    // Round-robin scanning breaks equal-score ties.
                    for (in_offset = 0; in_offset < PORTS;
                         in_offset = in_offset + 1) begin
                        in_idx = rr_input[out_idx] + in_offset;
                        if (in_idx >= PORTS)
                            in_idx = in_idx - PORTS;

                        if (req[in_idx][out_idx] && !input_taken[in_idx]) begin
                            if (adaptive_mode)
                                score = calculate_score(
                                    qos[in_idx][out_idx],
                                    age[in_idx][out_idx],
                                    occupancy[in_idx][out_idx],
                                    cfg_qos_shift,
                                    cfg_age_shift,
                                    cfg_occupancy_shift,
                                    cfg_urgent_enable,
                                    cfg_urgent_threshold
                                );
                            else
                                score = 0;

                            if ((best_input == -1) || (score > best_score)) begin
                                best_input = in_idx;
                                best_score = score;
                            end
                        end
                    end

                    if (best_input != -1) begin
                        grant[best_input][out_idx] = 1'b1;
                        input_taken[best_input] = 1'b1;
                        any_grant = 1'b1;
                    end
                end
            end
        end
    end

    //========================================================================
    // SEQUENTIAL ARBITRATION STATE
    //========================================================================

    integer p, q;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            locked <= 0;
            rr_output <= 0;
            for (p = 0; p < PORTS; p = p + 1) begin
                owner[p] <= 0;
                rr_input[p] <= 0;
                for (q = 0; q < PORTS; q = q + 1)
                    age[p][q] <= 0;
            end
        end else begin
            if (any_grant)
                rr_output <= next_port(rr_output);

            for (p = 0; p < PORTS; p = p + 1) begin
                for (q = 0; q < PORTS; q = q + 1) begin
                    // Saturating queue age; restart after service.
                    if (!req[p][q] || grant[p][q])
                        age[p][q] <= 0;
                    else if (!(&age[p][q]))
                        age[p][q] <= age[p][q] + 1'b1;

                    // Only a successful final word releases ownership.
                    if (grant[p][q]) begin
                        if (last[p][q]) begin
                            locked[q] <= 1'b0;
                            rr_input[q] <= next_port(p);
                        end else begin
                            locked[q] <= 1'b1;
                            owner[q] <= p;
                        end
                    end
                end
            end
        end
    end
endmodule
