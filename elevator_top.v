`default_nettype none
`timescale 1ns / 1ps

module elevator_top #(
    parameter CNT_1MS_LIMIT   = 17'd99_999,
    parameter CNT_FSM_NORM    = 28'd199_999_999,
    parameter CNT_FSM_FAST    = 28'd49_999_999,
    parameter CNT_BLINK_LIMIT = 24'd8_333_333
)(
    input  wire        clk,
    input  wire        cpu_resetn,
    input  wire [15:0] sw,
    input  wire        btnc,
    input  wire        btnu,
    input  wire        btnd,
    input  wire        btnl,
    input  wire        btnr,

    output wire [15:0] led,
    output wire [2:0]  rgb16,
    output wire [2:0]  rgb17,
    output wire [7:0]  an,
    output wire [6:0]  seg,
    output wire        dp
);

    localparam [2:0] STATE_IDLE         = 3'd0;
    localparam [2:0] STATE_MOVE_UP      = 3'd1;
    localparam [2:0] STATE_MOVE_DOWN    = 3'd2;
    localparam [2:0] STATE_DOOR_OPEN    = 3'd3;
    localparam [2:0] STATE_DOOR_CLOSING = 3'd4;
    localparam [2:0] STATE_EMERGENCY    = 3'd5;

    assign dp = 1'b1;

    reg rst_sync1 = 1'b1;
    reg rst_sync2 = 1'b1;
    always @(posedge clk or negedge cpu_resetn) begin
        if (!cpu_resetn) begin
            rst_sync1 <= 1'b1;
            rst_sync2 <= 1'b1;
        end else begin
            rst_sync1 <= 1'b0;
            rst_sync2 <= rst_sync1;
        end
    end
    wire rst = rst_sync2;

    wire en_fsm;
    wire en_blink;
    wire en_ssd;
    wire en_1ms;
    wire en_1s;
    wire timer_restart;

    clk_en_gen #(
        .CNT_1MS_LIMIT   (CNT_1MS_LIMIT),
        .CNT_FSM_NORM    (CNT_FSM_NORM),
        .CNT_FSM_FAST    (CNT_FSM_FAST),
        .CNT_BLINK_LIMIT (CNT_BLINK_LIMIT)
    ) u_clk_en (
        .clk        (clk),
        .rst        (rst),
        .restart    (timer_restart),
        .fast_speed (sw[8]),
        .en_fsm     (en_fsm),
        .en_blink   (en_blink),
        .en_ssd     (en_ssd),
        .en_1ms     (en_1ms),
        .en_1s      (en_1s)
    );

    wire [7:0] call_pulse;
    wire       estop_pulse;
    wire       hold_level;
    wire       force_close_pulse;
    wire       obstruction_level;
    wire       overweight_level;

    input_cond u_input_cond (
        .clk               (clk),
        .rst               (rst),
        .en_1ms            (en_1ms),
        .sw_calls          (sw[7:0]),
        .btnc              (btnc),
        .btnu              (btnu),
        .btnd              (btnd),
        .btnl              (btnl),
        .btnr              (btnr),
        .call_pulse        (call_pulse),
        .estop_pulse       (estop_pulse),
        .hold_level        (hold_level),
        .force_close_pulse (force_close_pulse),
        .obstruction_level (obstruction_level),
        .overweight_level  (overweight_level)
    );

    wire [7:0] pending;
    wire       clear_floor_req;
    wire [2:0] current_floor;

    request_latch u_latch (
        .clk             (clk),
        .rst             (rst),
        .maint_mode      (sw[9]),
        .fire_recall     (sw[11]),
        .call_pulse      (call_pulse),
        .clear_floor_req (clear_floor_req),
        .current_floor   (current_floor),
        .pending         (pending)
    );

    wire [1:0] dir;
    wire [2:0] target_floor;
    wire [2:0] state;
    wire [2:0] door_timer_val;

    elevator_fsm u_fsm (
        .clk               (clk),
        .rst               (rst),
        .en_fsm            (en_fsm),
        .en_1s             (en_1s),
        .pending           (pending),
        .auto_park         (sw[10]),
        .estop_pulse       (estop_pulse),
        .hold_level        (hold_level),
        .force_close_pulse (force_close_pulse),
        .obstruction_level (obstruction_level),
        .overweight_level  (overweight_level),
        .current_floor     (current_floor),
        .target_floor      (target_floor),
        .dir               (dir),
        .state             (state),
        .door_timer_val    (door_timer_val),
        .clear_floor_req   (clear_floor_req),
        .timer_restart     (timer_restart)
    );

    reg blink_reg = 1'b0;
    always @(posedge clk) begin
        if (en_blink)
            blink_reg <= ~blink_reg;
    end

    assign led[7:0] = pending;

    assign led[8]  = (door_timer_val >= 3'd1) && (state == STATE_DOOR_OPEN || state == STATE_DOOR_CLOSING);
    assign led[9]  = (door_timer_val >= 3'd2) && (state == STATE_DOOR_OPEN || state == STATE_DOOR_CLOSING);
    assign led[10] = (door_timer_val >= 3'd3) && (state == STATE_DOOR_OPEN || state == STATE_DOOR_CLOSING);
    assign led[11] = (door_timer_val >= 3'd4) && (state == STATE_DOOR_OPEN || state == STATE_DOOR_CLOSING);
    assign led[12] = (door_timer_val >= 3'd5) && (state == STATE_DOOR_OPEN || state == STATE_DOOR_CLOSING);

    assign led[13] = (state == STATE_DOOR_OPEN);
    assign led[14] = (state == STATE_MOVE_DOWN) ? blink_reg : 1'b0;
    assign led[15] = (state == STATE_MOVE_UP) ? blink_reg : 1'b0;

    rgb_status u_rgb (
        .clk   (clk),
        .rst   (rst),
        .state (state),
        .rgb16 (rgb16),
        .rgb17 (rgb17)
    );

    ssd_mux u_ssd (
        .clk            (clk),
        .rst            (rst),
        .en_ssd         (en_ssd),
        .current_floor  (current_floor),
        .target_floor   (target_floor),
        .dir            (dir),
        .state          (state),
        .door_timer_val (door_timer_val),
        .overweight     (overweight_level),
        .an             (an),
        .seg            (seg)
    );

endmodule


module clk_en_gen #(
    parameter CNT_1MS_LIMIT   = 17'd99_999,
    parameter CNT_FSM_NORM    = 28'd199_999_999,
    parameter CNT_FSM_FAST    = 28'd49_999_999,
    parameter CNT_BLINK_LIMIT = 24'd8_333_333
)(
    input  wire clk,
    input  wire rst,
    input  wire restart,
    input  wire fast_speed,
    output reg  en_fsm,
    output reg  en_blink,
    output reg  en_ssd,
    output reg  en_1ms,
    output reg  en_1s
);

    reg [16:0] cnt_1ms = 17'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_1ms <= 17'd0;
            en_1ms  <= 1'b0;
        end else if (cnt_1ms >= CNT_1MS_LIMIT) begin
            cnt_1ms <= 17'd0;
            en_1ms  <= 1'b1;
        end else begin
            cnt_1ms <= cnt_1ms + 1'b1;
            en_1ms  <= 1'b0;
        end
    end

    reg [9:0] cnt_1s = 10'd0;
    wire [9:0] s_limit = fast_speed ? 10'd249 : 10'd999;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_1s <= 10'd0;
            en_1s  <= 1'b0;
        end else if (restart) begin
            cnt_1s <= 10'd0;
            en_1s  <= 1'b0;
        end else if (en_1ms) begin
            if (cnt_1s >= s_limit) begin
                cnt_1s <= 10'd0;
                en_1s  <= 1'b1;
            end else begin
                cnt_1s <= cnt_1s + 1'b1;
                en_1s  <= 1'b0;
            end
        end else begin
            en_1s <= 1'b0;
        end
    end

    reg [27:0] cnt_fsm = 28'd0;
    wire [27:0] fsm_limit = fast_speed ? CNT_FSM_FAST : CNT_FSM_NORM;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_fsm <= 28'd0;
            en_fsm  <= 1'b0;
        end else if (restart) begin
            cnt_fsm <= 28'd0;
            en_fsm  <= 1'b0;
        end else if (cnt_fsm >= fsm_limit) begin
            cnt_fsm <= 28'd0;
            en_fsm  <= 1'b1;
        end else begin
            cnt_fsm <= cnt_fsm + 1'b1;
            en_fsm  <= 1'b0;
        end
    end

    reg [23:0] cnt_blink = 24'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_blink <= 24'd0;
            en_blink  <= 1'b0;
        end else if (cnt_blink >= CNT_BLINK_LIMIT) begin
            cnt_blink <= 24'd0;
            en_blink  <= 1'b1;
        end else begin
            cnt_blink <= cnt_blink + 1'b1;
            en_blink  <= 1'b0;
        end
    end

    reg [16:0] cnt_ssd = 17'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) begin
            cnt_ssd <= 17'd0;
            en_ssd  <= 1'b0;
        end else if (cnt_ssd >= 17'd131_071) begin
            cnt_ssd <= 17'd0;
            en_ssd  <= 1'b1;
        end else begin
            cnt_ssd <= cnt_ssd + 1'b1;
            en_ssd  <= 1'b0;
        end
    end

endmodule


module input_cond (
    input  wire       clk,
    input  wire       rst,
    input  wire       en_1ms,
    input  wire [7:0] sw_calls,
    input  wire       btnc,
    input  wire       btnu,
    input  wire       btnd,
    input  wire       btnl,
    input  wire       btnr,

    output wire [7:0] call_pulse,
    output wire       estop_pulse,
    output wire       hold_level,
    output wire       force_close_pulse,
    output wire       obstruction_level,
    output wire       overweight_level
);

    reg [7:0] sw_s1   = 8'd0, sw_s2   = 8'd0;
    reg       btnc_s1 = 1'b0, btnc_s2 = 1'b0;
    reg       btnu_s1 = 1'b0, btnu_s2 = 1'b0;
    reg       btnd_s1 = 1'b0, btnd_s2 = 1'b0;
    reg       btnl_s1 = 1'b0, btnl_s2 = 1'b0;
    reg       btnr_s1 = 1'b0, btnr_s2 = 1'b0;

    always @(posedge clk) begin
        sw_s1   <= sw_calls;
        sw_s2   <= sw_s1;
        btnc_s1 <= btnc;
        btnc_s2 <= btnc_s1;
        btnu_s1 <= btnu;
        btnu_s2 <= btnu_s1;
        btnd_s1 <= btnd;
        btnd_s2 <= btnd_s1;
        btnl_s1 <= btnl;
        btnl_s2 <= btnl_s1;
        btnr_s1 <= btnr;
        btnr_s2 <= btnr_s1;
    end

    reg [31:0] deb_cnt_sw = 32'd0;
    reg [7:0]  sw_clean   = 8'd0;
    reg [7:0]  sw_clean_d = 8'd0;
    integer i;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            deb_cnt_sw <= 32'd0;
            sw_clean   <= sw_s2;
        end else if (en_1ms) begin
            for (i = 0; i < 8; i = i + 1) begin
                if (sw_s2[i] == sw_clean[i]) begin
                    deb_cnt_sw[i*4 +: 4] <= 4'd0;
                end else begin
                    deb_cnt_sw[i*4 +: 4] <= deb_cnt_sw[i*4 +: 4] + 1'b1;
                    if (deb_cnt_sw[i*4 +: 4] == 4'd10) begin
                        sw_clean[i]          <= sw_s2[i];
                        deb_cnt_sw[i*4 +: 4] <= 4'd0;
                    end
                end
            end
        end
    end

    reg [3:0] deb_cnt_btnc = 4'd0, deb_cnt_btnd = 4'd0;
    reg [3:0] deb_cnt_btnu = 4'd0, deb_cnt_btnl = 4'd0, deb_cnt_btnr = 4'd0;
    reg btnc_clean = 1'b0, btnc_clean_d = 1'b0;
    reg btnd_clean = 1'b0, btnd_clean_d = 1'b0;
    reg btnu_clean = 1'b0;
    reg btnl_clean = 1'b0;
    reg btnr_clean = 1'b0;

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            deb_cnt_btnc <= 4'd0; btnc_clean <= 1'b0;
            deb_cnt_btnd <= 4'd0; btnd_clean <= 1'b0;
            deb_cnt_btnu <= 4'd0; btnu_clean <= 1'b0;
            deb_cnt_btnl <= 4'd0; btnl_clean <= 1'b0;
            deb_cnt_btnr <= 4'd0; btnr_clean <= 1'b0;
        end else if (en_1ms) begin
            if (btnc_s2 == btnc_clean) deb_cnt_btnc <= 4'd0;
            else begin
                deb_cnt_btnc <= deb_cnt_btnc + 1'b1;
                if (deb_cnt_btnc == 4'd10) begin btnc_clean <= btnc_s2; deb_cnt_btnc <= 4'd0; end
            end

            if (btnd_s2 == btnd_clean) deb_cnt_btnd <= 4'd0;
            else begin
                deb_cnt_btnd <= deb_cnt_btnd + 1'b1;
                if (deb_cnt_btnd == 4'd10) begin btnd_clean <= btnd_s2; deb_cnt_btnd <= 4'd0; end
            end

            if (btnu_s2 == btnu_clean) deb_cnt_btnu <= 4'd0;
            else begin
                deb_cnt_btnu <= deb_cnt_btnu + 1'b1;
                if (deb_cnt_btnu == 4'd10) begin btnu_clean <= btnu_s2; deb_cnt_btnu <= 4'd0; end
            end

            if (btnl_s2 == btnl_clean) deb_cnt_btnl <= 4'd0;
            else begin
                deb_cnt_btnl <= deb_cnt_btnl + 1'b1;
                if (deb_cnt_btnl == 4'd10) begin btnl_clean <= btnl_s2; deb_cnt_btnl <= 4'd0; end
            end

            if (btnr_s2 == btnr_clean) deb_cnt_btnr <= 4'd0;
            else begin
                deb_cnt_btnr <= deb_cnt_btnr + 1'b1;
                if (deb_cnt_btnr == 4'd10) begin btnr_clean <= btnr_s2; deb_cnt_btnr <= 4'd0; end
            end
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            sw_clean_d   <= sw_s2;
            btnc_clean_d <= 1'b0;
            btnd_clean_d <= 1'b0;
        end else begin
            sw_clean_d   <= sw_clean;
            btnc_clean_d <= btnc_clean;
            btnd_clean_d <= btnd_clean;
        end
    end

    assign call_pulse        = sw_clean & ~sw_clean_d;
    assign estop_pulse       = btnc_clean & ~btnc_clean_d;
    assign force_close_pulse = btnd_clean & ~btnd_clean_d;
    assign hold_level        = btnu_clean;
    assign obstruction_level = btnl_clean;
    assign overweight_level  = btnr_clean;

endmodule


module request_latch (
    input  wire       clk,
    input  wire       rst,
    input  wire       maint_mode,
    input  wire       fire_recall,
    input  wire [7:0] call_pulse,
    input  wire       clear_floor_req,
    input  wire [2:0] current_floor,
    output reg  [7:0] pending
);

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            pending <= 8'd0;
        end else begin
            if (fire_recall) begin
                pending <= 8'b0000_0001;
            end else if (maint_mode) begin
                pending[7:1] <= 7'd0;
                if (call_pulse[0]) pending[0] <= 1'b1;
            end else begin
                pending <= (pending | call_pulse);
            end

            if (clear_floor_req) begin
                pending[current_floor] <= 1'b0;
            end
        end
    end

endmodule


module elevator_fsm (
    input  wire       clk,
    input  wire       rst,
    input  wire       en_fsm,
    input  wire       en_1s,
    input  wire [7:0] pending,
    input  wire       auto_park,
    input  wire       estop_pulse,
    input  wire       hold_level,
    input  wire       force_close_pulse,
    input  wire       obstruction_level,
    input  wire       overweight_level,

    output reg  [2:0] current_floor,
    output reg  [2:0] target_floor,
    output reg  [1:0] dir,
    output reg  [2:0] state,
    output reg  [2:0] door_timer_val,
    output reg        clear_floor_req,
    output reg        timer_restart
);

    localparam [2:0] S_IDLE         = 3'd0;
    localparam [2:0] S_MOVE_UP      = 3'd1;
    localparam [2:0] S_MOVE_DOWN    = 3'd2;
    localparam [2:0] S_DOOR_OPEN    = 3'd3;
    localparam [2:0] S_DOOR_CLOSING = 3'd4;
    localparam [2:0] S_EMERGENCY    = 3'd5;

    reg [3:0] idle_timer = 4'd0;
    reg       is_parking = 1'b0;
    reg [2:0] next_target;

    wire calls_above = |(pending & (8'hFF << (current_floor + 1)));
    wire calls_below = |(pending & ~(8'hFF << current_floor));
    wire call_here   = pending[current_floor];

    integer k;
    always @(*) begin
        next_target = current_floor;
        if (dir == 2'b01) begin
            for (k = 7; k >= 0; k = k - 1) begin
                if (pending[k] && (k > current_floor))
                    next_target = k[2:0];
            end
        end else if (dir == 2'b10) begin
            for (k = 0; k <= 7; k = k + 1) begin
                if (pending[k] && (k < current_floor))
                    next_target = k[2:0];
            end
        end else begin
            for (k = 0; k <= 7; k = k + 1) begin
                if (pending[k])
                    next_target = k[2:0];
            end
        end
    end

    always @(posedge clk or posedge rst) begin
        if (rst) begin
            state           <= S_IDLE;
            current_floor   <= 3'd0;
            target_floor    <= 3'd0;
            dir             <= 2'b00;
            door_timer_val  <= 3'd0;
            clear_floor_req <= 1'b0;
            timer_restart   <= 1'b0;
            idle_timer      <= 4'd0;
            is_parking      <= 1'b0;
        end else begin
            clear_floor_req <= 1'b0;
            timer_restart   <= 1'b0;

            if ((state != S_IDLE) || (pending != 8'd0)) begin
                idle_timer <= 4'd0;
            end

            if (state == S_IDLE) begin
                target_floor <= current_floor;
            end else begin
                target_floor <= next_target;
            end

            if (estop_pulse) begin
                if (state == S_EMERGENCY) begin
                    state         <= S_IDLE;
                    timer_restart <= 1'b1;
                end else begin
                    state         <= S_EMERGENCY;
                    dir           <= 2'b00;
                end
            end else begin
                case (state)
                    S_IDLE: begin
                        dir        <= 2'b00;
                        is_parking <= 1'b0;

                        if (call_here) begin
                            state           <= S_DOOR_OPEN;
                            door_timer_val  <= 3'd5;
                            clear_floor_req <= 1'b1;
                            timer_restart   <= 1'b1;
                        end else if (!overweight_level) begin
                            if (calls_above) begin
                                state         <= S_MOVE_UP;
                                dir           <= 2'b01;
                                timer_restart <= 1'b1;
                            end else if (calls_below) begin
                                state         <= S_MOVE_DOWN;
                                dir           <= 2'b10;
                                timer_restart <= 1'b1;
                            end else if (auto_park && (current_floor != 3'd0)) begin
                                if (en_1s) begin
                                    if (idle_timer >= 4'd10) begin
                                        state         <= S_MOVE_DOWN;
                                        dir           <= 2'b10;
                                        is_parking    <= 1'b1;
                                        timer_restart <= 1'b1;
                                        idle_timer    <= 4'd0;
                                    end else begin
                                        idle_timer <= idle_timer + 1'b1;
                                    end
                                end
                            end
                        end
                    end

                    S_MOVE_UP: begin
                        dir <= 2'b01;
                        if (!calls_above && !is_parking) begin
                            state <= S_IDLE;
                        end else if (en_fsm) begin
                            if (current_floor < 3'd7) begin
                                current_floor <= current_floor + 1'b1;
                                if (pending[current_floor + 1'b1]) begin
                                    state           <= S_DOOR_OPEN;
                                    door_timer_val  <= 3'd5;
                                    clear_floor_req <= 1'b1;
                                    timer_restart   <= 1'b1;
                                end
                            end else begin
                                state <= S_IDLE;
                            end
                        end
                    end

                    S_MOVE_DOWN: begin
                        dir <= 2'b10;
                        if (!calls_below && !is_parking) begin
                            state <= S_IDLE;
                        end else if (en_fsm) begin
                            if (current_floor > 3'd0) begin
                                current_floor <= current_floor - 1'b1;
                                if (pending[current_floor - 1'b1] || (is_parking && (current_floor - 1'b1 == 3'd0))) begin
                                    state           <= S_DOOR_OPEN;
                                    door_timer_val  <= 3'd5;
                                    clear_floor_req <= 1'b1;
                                    timer_restart   <= 1'b1;
                                    is_parking      <= 1'b0;
                                end
                            end else begin
                                state      <= S_IDLE;
                                is_parking <= 1'b0;
                            end
                        end
                    end

                    S_DOOR_OPEN: begin
                        if (call_here) begin
                            clear_floor_req <= 1'b1;
                            door_timer_val  <= 3'd5;
                        end

                        if (overweight_level) begin
                        end else if (hold_level) begin
                            door_timer_val <= 3'd5;
                        end else if (force_close_pulse) begin
                            state          <= S_DOOR_CLOSING;
                            door_timer_val <= 3'd1;
                            timer_restart  <= 1'b1;
                        end else if (en_1s) begin
                            if (door_timer_val == 3'd0) begin
                                state          <= S_DOOR_CLOSING;
                                door_timer_val <= 3'd1;
                                timer_restart  <= 1'b1;
                            end else begin
                                door_timer_val <= door_timer_val - 1'b1;
                            end
                        end
                    end

                    S_DOOR_CLOSING: begin
                        if (obstruction_level || overweight_level || hold_level) begin
                            state          <= S_DOOR_OPEN;
                            door_timer_val <= 3'd5;
                            timer_restart  <= 1'b1;
                        end else if (call_here) begin
                            state           <= S_DOOR_OPEN;
                            door_timer_val  <= 3'd5;
                            clear_floor_req <= 1'b1;
                            timer_restart   <= 1'b1;
                        end else if (en_1s) begin
                            if (door_timer_val == 3'd0) begin
                                if ((dir == 2'b01) && calls_above) begin
                                    state         <= S_MOVE_UP;
                                    timer_restart <= 1'b1;
                                end else if ((dir == 2'b10) && calls_below) begin
                                    state         <= S_MOVE_DOWN;
                                    timer_restart <= 1'b1;
                                end else if (calls_above) begin
                                    state         <= S_MOVE_UP;
                                    dir           <= 2'b01;
                                    timer_restart <= 1'b1;
                                end else if (calls_below) begin
                                    state         <= S_MOVE_DOWN;
                                    dir           <= 2'b10;
                                    timer_restart <= 1'b1;
                                end else begin
                                    state <= S_IDLE;
                                    dir   <= 2'b00;
                                end
                            end else begin
                                door_timer_val <= door_timer_val - 1'b1;
                            end
                        end
                    end

                    S_EMERGENCY: begin
                        dir <= 2'b00;
                    end

                    default: state <= S_IDLE;
                endcase
            end
        end
    end

endmodule


module ssd_mux (
    input  wire       clk,
    input  wire       rst,
    input  wire       en_ssd,
    input  wire [2:0] current_floor,
    input  wire [2:0] target_floor,
    input  wire [1:0] dir,
    input  wire [2:0] state,
    input  wire [2:0] door_timer_val,
    input  wire       overweight,

    output reg  [7:0] an,
    output reg  [6:0] seg
);

    localparam [2:0] S_IDLE         = 3'd0;
    localparam [2:0] S_MOVE_UP      = 3'd1;
    localparam [2:0] S_MOVE_DOWN    = 3'd2;
    localparam [2:0] S_DOOR_OPEN    = 3'd3;
    localparam [2:0] S_DOOR_CLOSING = 3'd4;
    localparam [2:0] S_EMERGENCY    = 3'd5;

    reg [2:0] scan_idx = 3'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) scan_idx <= 3'd0;
        else if (en_ssd) scan_idx <= scan_idx + 1'b1;
    end

    reg [4:0] char_code;

    always @(*) begin
        char_code = 5'd20;

        case (scan_idx)
            3'd0: char_code = {2'b00, current_floor};

            3'd1: begin
                if (dir == 2'b01) char_code = 5'd8;
                else if (dir == 2'b10) char_code = 5'd9;
                else char_code = 5'd20;
            end

            3'd2: char_code = {2'b00, target_floor};

            3'd3: char_code = 5'd20;

            3'd4: begin
                if (state == S_EMERGENCY) char_code = 5'd11;
                else if (overweight)      char_code = 5'd15;
                else if (state == S_DOOR_CLOSING) char_code = 5'd16;
                else if (state == S_DOOR_OPEN)    char_code = 5'd13;
                else char_code = 5'd20;
            end
            3'd5: begin
                if (state == S_EMERGENCY) char_code = 5'd10;
                else if (overweight)      char_code = 5'd15;
                else if (state == S_DOOR_CLOSING) char_code = 5'd10;
                else if (state == S_DOOR_OPEN)    char_code = 5'd12;
                else char_code = 5'd20;
            end
            3'd6: begin
                if (state == S_EMERGENCY) char_code = 5'd18;
                else if (overweight)      char_code = 5'd8;
                else if (state == S_DOOR_CLOSING) char_code = 5'd15;
                else if (state == S_DOOR_OPEN)    char_code = 5'd11;
                else char_code = 5'd20;
            end
            3'd7: begin
                if (state == S_EMERGENCY) char_code = 5'd16;
                else if (overweight)      char_code = 5'd17;
                else if (state == S_DOOR_CLOSING) char_code = 5'd14;
                else if (state == S_DOOR_OPEN)    char_code = 5'd10;
                else char_code = 5'd20;
            end
        endcase
    end

    always @(*) begin
        an = 8'b11111111;
        an[scan_idx] = 1'b0;
    end

    always @(*) begin
        case (char_code)
            5'd0:  seg = 7'b1000000;
            5'd1:  seg = 7'b1111001;
            5'd2:  seg = 7'b0100100;
            5'd3:  seg = 7'b0110000;
            5'd4:  seg = 7'b0011001;
            5'd5:  seg = 7'b0010010;
            5'd6:  seg = 7'b0000010;
            5'd7:  seg = 7'b1111000;
            5'd8:  seg = 7'b1000001;
            5'd9:  seg = 7'b0100001;
            5'd10: seg = 7'b1000000;
            5'd11: seg = 7'b0001100;
            5'd12: seg = 7'b0000110;
            5'd13: seg = 7'b0101011;
            5'd14: seg = 7'b1000110;
            5'd15: seg = 7'b1000111;
            5'd16: seg = 7'b0010010;
            5'd17: seg = 7'b0001110;
            5'd18: seg = 7'b0000111;
            5'd19: seg = 7'b0111111;
            default: seg = 7'b1111111;
        endcase
    end

endmodule


module rgb_status (
    input  wire       clk,
    input  wire       rst,
    input  wire [2:0] state,
    output wire [2:0] rgb16,
    output wire [2:0] rgb17
);

    localparam [2:0] S_IDLE         = 3'd0;
    localparam [2:0] S_MOVE_UP      = 3'd1;
    localparam [2:0] S_MOVE_DOWN    = 3'd2;
    localparam [2:0] S_DOOR_OPEN    = 3'd3;
    localparam [2:0] S_DOOR_CLOSING = 3'd4;
    localparam [2:0] S_EMERGENCY    = 3'd5;

    reg [3:0] pwm_cnt = 4'd0;
    always @(posedge clk or posedge rst) begin
        if (rst) pwm_cnt <= 4'd0;
        else pwm_cnt <= pwm_cnt + 1'b1;
    end
    wire pwm_on = (pwm_cnt == 4'd0);

    reg [2:0] rgb_raw;
    always @(*) begin
        case (state)
            S_IDLE:         rgb_raw = 3'b010;
            S_MOVE_UP:      rgb_raw = 3'b001;
            S_MOVE_DOWN:    rgb_raw = 3'b001;
            S_DOOR_OPEN:    rgb_raw = 3'b110;
            S_DOOR_CLOSING: rgb_raw = 3'b110;
            S_EMERGENCY:    rgb_raw = 3'b100;
            default:        rgb_raw = 3'b010;
        endcase
    end

    wire [2:0] dimmed_rgb = pwm_on ? rgb_raw : 3'b000;
    assign rgb16 = dimmed_rgb;
    assign rgb17 = dimmed_rgb;

endmodule

