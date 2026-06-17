module top (
    input  wire       CLOCK_50,
    input  wire [3:0] KEY,
    input  wire       CPU_RESET_n,
    input  wire       UART_RXD,
    output wire       UART_TXD,
    output wire       HDMI_TX_CLK,
    output wire       HDMI_TX_HS,
    output wire       HDMI_TX_VS,
    output wire       HDMI_TX_DE,
    output wire [7:0] HDMI_TX_D
);
    wire clk_40_unused;
    wire pixel_clk;
    wire pll_locked;

    // Lightweight version: use only one pixel clock, no clock mux.
    // outclk_0 = 40 MHz is generated but not used here.
    // outclk_1 = 65 MHz is used for a stable 1024x768 VESA output.
    hdmi_pll_multi u_hdmi_pll_multi (
        .refclk   (CLOCK_50),
        .rst      (1'b0),
        .outclk_0 (clk_40_unused),
        .outclk_1 (pixel_clk),
        .locked   (pll_locked)
    );

    wire uart_res_mode;
    wire [7:0] uart_speed;
    wire snake_white;
    wire bg_white;
    wire uart_reset_req;

    uart_command_unit uart_inst (
        .clk(CLOCK_50),
        .rx(UART_RXD),
        .tx(UART_TXD),
        .res_mode(uart_res_mode),
        .speed_value(uart_speed),
        .snake_white(snake_white),
        .bg_white(bg_white),
        .reset_req(uart_reset_req)
    );

    wire [10:0] x;
    wire [9:0] y;
    wire active_video;
    wire hsync;
    wire vsync;

    // Physical HDMI mode is always 1024x768@60 to avoid clock switching.
    // UART RES0/RES1 changes the game field size inside this stable video mode:
    // RES0 = 800x600 field, RES1 = 1024x768 field.
    video_timing_multi timing_inst (
        .clk          (pixel_clk),
        .mode_1024    (1'b1),
        .x            (x),
        .y            (y),
        .hsync        (hsync),
        .vsync        (vsync),
        .active_video (active_video)
    );

    wire key0_pulse, key1_pulse, key2_pulse, key3_pulse, reset_pulse;

    button_debounce #(.CLK_HZ(50000000), .DEBOUNCE_MS(20)) db_key0 (.clk(CLOCK_50), .button_n(KEY[0]), .pressed_pulse(key0_pulse));
    button_debounce #(.CLK_HZ(50000000), .DEBOUNCE_MS(20)) db_key1 (.clk(CLOCK_50), .button_n(KEY[1]), .pressed_pulse(key1_pulse));
    button_debounce #(.CLK_HZ(50000000), .DEBOUNCE_MS(20)) db_key2 (.clk(CLOCK_50), .button_n(KEY[2]), .pressed_pulse(key2_pulse));
    button_debounce #(.CLK_HZ(50000000), .DEBOUNCE_MS(20)) db_key3 (.clk(CLOCK_50), .button_n(KEY[3]), .pressed_pulse(key3_pulse));
    button_debounce #(.CLK_HZ(50000000), .DEBOUNCE_MS(20)) db_reset(.clk(CLOCK_50), .button_n(CPU_RESET_n), .pressed_pulse(reset_pulse));

    wire [7:0] red;
    wire [7:0] green;
    wire [7:0] blue;

    snake_game game_inst (
        .clk(pixel_clk),
        .x(x),
        .y(y),
        .active_video(active_video),
        .res_mode(uart_res_mode),
        .btn_up(key1_pulse),
        .btn_right(key0_pulse),
        .btn_down(key2_pulse),
        .btn_left(key3_pulse),
        .btn_reset(reset_pulse | uart_reset_req),
        .speed_setting(uart_speed),
        .snake_white(snake_white),
        .bg_white(bg_white),
        .red(red),
        .green(green),
        .blue(blue)
    );

    assign HDMI_TX_CLK = pixel_clk;
    assign HDMI_TX_HS  = hsync;
    assign HDMI_TX_VS  = vsync;
    assign HDMI_TX_DE  = active_video;
    assign HDMI_TX_D   = {red[7:5], green[7:5], blue[7:6]};
endmodule

module button_debounce #(parameter integer CLK_HZ = 50000000, parameter integer DEBOUNCE_MS = 20)(
    input wire clk,
    input wire button_n,
    output reg pressed_pulse = 1'b0
);
    localparam integer COUNT_MAX = (CLK_HZ / 1000) * DEBOUNCE_MS;
    localparam integer COUNT_W = 20;
    localparam [COUNT_W-1:0] COUNT_LIMIT = COUNT_MAX[COUNT_W-1:0];
    reg sync0 = 1'b1, sync1 = 1'b1, stable = 1'b1, stable_prev = 1'b1;
    reg [COUNT_W-1:0] cnt = {COUNT_W{1'b0}};
    always @(posedge clk) begin
        sync0 <= button_n;
        sync1 <= sync0;
        pressed_pulse <= 1'b0;
        if (sync1 == stable) cnt <= {COUNT_W{1'b0}};
        else if (cnt == COUNT_LIMIT) begin stable <= sync1; cnt <= {COUNT_W{1'b0}}; end
        else cnt <= cnt + {{(COUNT_W-1){1'b0}}, 1'b1};
        stable_prev <= stable;
        if ((stable_prev == 1'b1) && (stable == 1'b0)) pressed_pulse <= 1'b1;
    end
endmodule

module snake_game (
    input wire clk,
    input wire [10:0] x,
    input wire [9:0] y,
    input wire active_video,
    input wire res_mode,
    input wire btn_up,
    input wire btn_right,
    input wire btn_down,
    input wire btn_left,
    input wire btn_reset,
    input wire [7:0] speed_setting,
    input wire snake_white,
    input wire bg_white,
    output reg [7:0] red,
    output reg [7:0] green,
    output reg [7:0] blue
);
    localparam integer MAX_LEN = 60;
    localparam [1:0] DIR_UP=2'd0, DIR_RIGHT=2'd1, DIR_DOWN=2'd2, DIR_LEFT=2'd3;
    localparam [2:0] ST_INIT=3'd0, ST_WAIT=3'd1, ST_PLAY=3'd2, ST_UART=3'd3, ST_OVER=3'd4, ST_RESTART=3'd5;

    wire [6:0] grid_w = res_mode ? 7'd64 : 7'd50;
    wire [5:0] grid_h = res_mode ? 6'd48 : 6'd37;

    reg [2:0] state = ST_INIT;
    reg [1:0] dir = DIR_RIGHT, next_dir = DIR_RIGHT;
    reg [6:0] snake_x [0:MAX_LEN-1];
    reg [5:0] snake_y [0:MAX_LEN-1];
    reg [5:0] snake_len = 6'd1;
    reg [6:0] food_x = 7'd25;
    reg [5:0] food_y = 6'd15;
    reg [7:0] score = 8'd0;
    reg [15:0] lfsr = 16'hACE1;
    reg [7:0] frame_cnt = 8'd0;
    reg blink = 1'b0;
    reg up_pending=1'b0, right_pending=1'b0, down_pending=1'b0, left_pending=1'b0, reset_pending=1'b0;

    wire frame_tick = (x == 11'd0) && (y == 10'd0);
    wire move_tick = frame_tick && (frame_cnt >= speed_setting);

    integer i;
    reg [6:0] new_x, next_food_x;
    reg [5:0] new_y, next_food_y;
    reg crash, eat;
    reg [1:0] requested_dir;

    function [1:0] safe_direction;
        input [1:0] old_dir;
        input [1:0] req_dir;
        begin
            if ((old_dir == DIR_UP && req_dir == DIR_DOWN) ||
                (old_dir == DIR_DOWN && req_dir == DIR_UP) ||
                (old_dir == DIR_LEFT && req_dir == DIR_RIGHT) ||
                (old_dir == DIR_RIGHT && req_dir == DIR_LEFT)) safe_direction = old_dir;
            else safe_direction = req_dir;
        end
    endfunction

    task reset_game;
        begin
            dir <= DIR_RIGHT;
            next_dir <= DIR_RIGHT;
            snake_len <= 6'd1;
            snake_x[0] <= res_mode ? 7'd32 : 7'd25;
            snake_y[0] <= res_mode ? 6'd24 : 6'd18;
            for (i=1; i<MAX_LEN; i=i+1) begin snake_x[i] <= 7'd0; snake_y[i] <= 6'd0; end
            food_x <= res_mode ? 7'd40 : 7'd32;
            food_y <= res_mode ? 6'd24 : 6'd18;
            score <= 8'd0;
            frame_cnt <= 8'd0;
            lfsr <= 16'hACE1;
            up_pending <= 1'b0; right_pending <= 1'b0; down_pending <= 1'b0; left_pending <= 1'b0; reset_pending <= 1'b0;
        end
    endtask

    initial begin
        reset_game();
        state = ST_WAIT;
    end

    always @(posedge clk) begin
        if (btn_up) up_pending <= 1'b1;
        if (btn_right) right_pending <= 1'b1;
        if (btn_down) down_pending <= 1'b1;
        if (btn_left) left_pending <= 1'b1;
        if (btn_reset) reset_pending <= 1'b1;

        if (frame_tick) begin
            lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
            blink <= ~blink;
            if (frame_cnt >= speed_setting) frame_cnt <= 8'd0; else frame_cnt <= frame_cnt + 8'd1;

            case (state)
                ST_INIT: begin reset_game(); state <= ST_WAIT; end
                ST_WAIT: begin
                    if (reset_pending) state <= ST_RESTART;
                    else if (up_pending || right_pending || down_pending || left_pending) state <= ST_PLAY;
                end
                ST_UART: state <= ST_PLAY;
                ST_RESTART: begin reset_game(); state <= ST_WAIT; end
                ST_OVER: begin if (reset_pending) state <= ST_RESTART; end
                default: begin
                    if (reset_pending) state <= ST_RESTART;
                    else begin
                        requested_dir = next_dir;
                        if (up_pending) requested_dir = DIR_UP;
                        else if (right_pending) requested_dir = DIR_RIGHT;
                        else if (down_pending) requested_dir = DIR_DOWN;
                        else if (left_pending) requested_dir = DIR_LEFT;
                        next_dir <= safe_direction(dir, requested_dir);

                        if (move_tick) begin
                            requested_dir = safe_direction(dir, requested_dir);
                            new_x = snake_x[0]; new_y = snake_y[0];
                            case (requested_dir)
                                DIR_UP:    new_y = snake_y[0] - 6'd1;
                                DIR_RIGHT: new_x = snake_x[0] + 7'd1;
                                DIR_DOWN:  new_y = snake_y[0] + 6'd1;
                                default:   new_x = snake_x[0] - 7'd1;
                            endcase
                            crash = (new_x == 7'd0) || (new_x == (grid_w - 7'd1)) || (new_y == 6'd0) || (new_y == (grid_h - 6'd1));
                            for (i=0; i<MAX_LEN; i=i+1) begin
                                if ((i < (snake_len - 6'd1)) && (snake_x[i] == new_x) && (snake_y[i] == new_y)) crash = 1'b1;
                            end
                            eat = (new_x == food_x) && (new_y == food_y);
                            if (crash) state <= ST_OVER;
                            else begin
                                for (i=MAX_LEN-1; i>0; i=i-1) begin
                                    if (i < snake_len) begin snake_x[i] <= snake_x[i-1]; snake_y[i] <= snake_y[i-1]; end
                                end
                                snake_x[0] <= new_x; snake_y[0] <= new_y; dir <= requested_dir; next_dir <= requested_dir;
                                if (eat) begin
                                    if (snake_len < 6'd60) begin
                                        snake_x[snake_len] <= snake_x[snake_len - 6'd1];
                                        snake_y[snake_len] <= snake_y[snake_len - 6'd1];
                                        snake_len <= snake_len + 6'd1;
                                    end
                                    score <= score + 8'd1;
                                    next_food_x = {1'b0, lfsr[5:0]};
                                    next_food_y = lfsr[13:8];
                                    if (next_food_x < 7'd2) next_food_x = next_food_x + 7'd10;
                                    if (next_food_x > (grid_w - 7'd3)) next_food_x = grid_w - 7'd5;
                                    if (next_food_y < 6'd2) next_food_y = next_food_y + 6'd8;
                                    if (next_food_y > (grid_h - 6'd3)) next_food_y = grid_h - 6'd5;
                                    if ((next_food_x == new_x) && (next_food_y == new_y)) begin
                                        next_food_x = (new_x == (grid_w - 7'd3)) ? 7'd2 : new_x + 7'd1;
                                        next_food_y = (new_y == (grid_h - 6'd3)) ? 6'd2 : new_y + 6'd1;
                                    end
                                    food_x <= next_food_x; food_y <= next_food_y;
                                end
                            end
                        end
                    end
                end
            endcase
            up_pending <= 1'b0; right_pending <= 1'b0; down_pending <= 1'b0; left_pending <= 1'b0; reset_pending <= 1'b0;
        end
    end

    wire [6:0] cell_x = x[10:4];
    wire [5:0] cell_y = y[9:4];
    wire [3:0] in_x = x[3:0];
    wire [3:0] in_y = y[3:0];
    reg snake_here, head_here;

    always @(*) begin
        snake_here = 1'b0; head_here = 1'b0;
        for (i=0; i<MAX_LEN; i=i+1) begin
            if ((i < snake_len) && (snake_x[i] == cell_x) && (snake_y[i] == cell_y)) begin
                snake_here = 1'b1;
                if (i == 0) head_here = 1'b1;
            end
        end
    end

    wire border = active_video && ((cell_x == 7'd0) || (cell_x == (grid_w - 7'd1)) || (cell_y == 6'd0) || (cell_y == (grid_h - 6'd1)));
    wire grid = active_video && ((in_x == 4'd0) || (in_y == 4'd0));
    wire snake_pix = active_video && snake_here && (in_x > 4'd0) && (in_x < 4'd15) && (in_y > 4'd0) && (in_y < 4'd15);
    wire food_pix = active_video && (cell_x == food_x) && (cell_y == food_y) && (in_x >= 4'd3) && (in_x <= 4'd12) && (in_y >= 4'd3) && (in_y <= 4'd12);

    // Score shifted right and down: x=48/66, y=40.
    wire score_area_tens = active_video && (x >= 11'd48) && (x < 11'd60) && (y >= 10'd40) && (y < 10'd60);
    wire score_area_ones = active_video && (x >= 11'd66) && (x < 11'd78) && (y >= 10'd40) && (y < 10'd60);
    reg [3:0] tens, ones;
    always @(*) begin
        if (score >= 8'd90) begin tens=4'd9; ones=score-8'd90; end
        else if (score >= 8'd80) begin tens=4'd8; ones=score-8'd80; end
        else if (score >= 8'd70) begin tens=4'd7; ones=score-8'd70; end
        else if (score >= 8'd60) begin tens=4'd6; ones=score-8'd60; end
        else if (score >= 8'd50) begin tens=4'd5; ones=score-8'd50; end
        else if (score >= 8'd40) begin tens=4'd4; ones=score-8'd40; end
        else if (score >= 8'd30) begin tens=4'd3; ones=score-8'd30; end
        else if (score >= 8'd20) begin tens=4'd2; ones=score-8'd20; end
        else if (score >= 8'd10) begin tens=4'd1; ones=score-8'd10; end
        else begin tens=4'd0; ones=score[3:0]; end
    end

    function digit_on;
        input [3:0] dig; input [1:0] px; input [2:0] py; reg [2:0] rowbits;
        begin
            rowbits = 3'b000;
            case (dig)
                4'd0: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b101;3'd2:rowbits=3'b101;3'd3:rowbits=3'b101;default:rowbits=3'b111; endcase
                4'd1: case(py) 3'd0:rowbits=3'b010;3'd1:rowbits=3'b110;3'd2:rowbits=3'b010;3'd3:rowbits=3'b010;default:rowbits=3'b111; endcase
                4'd2: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b001;3'd2:rowbits=3'b111;3'd3:rowbits=3'b100;default:rowbits=3'b111; endcase
                4'd3: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b001;3'd2:rowbits=3'b111;3'd3:rowbits=3'b001;default:rowbits=3'b111; endcase
                4'd4: case(py) 3'd0:rowbits=3'b101;3'd1:rowbits=3'b101;3'd2:rowbits=3'b111;3'd3:rowbits=3'b001;default:rowbits=3'b001; endcase
                4'd5: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b100;3'd2:rowbits=3'b111;3'd3:rowbits=3'b001;default:rowbits=3'b111; endcase
                4'd6: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b100;3'd2:rowbits=3'b111;3'd3:rowbits=3'b101;default:rowbits=3'b111; endcase
                4'd7: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b001;3'd2:rowbits=3'b010;3'd3:rowbits=3'b010;default:rowbits=3'b010; endcase
                4'd8: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b101;3'd2:rowbits=3'b111;3'd3:rowbits=3'b101;default:rowbits=3'b111; endcase
                default: case(py) 3'd0:rowbits=3'b111;3'd1:rowbits=3'b101;3'd2:rowbits=3'b111;3'd3:rowbits=3'b001;default:rowbits=3'b111; endcase
            endcase
            case(px) 2'd0:digit_on=rowbits[2]; 2'd1:digit_on=rowbits[1]; default:digit_on=rowbits[0]; endcase
        end
    endfunction
    wire [1:0] tens_px = (x - 11'd48) >> 2;
    wire [2:0] tens_py = (y - 10'd40) >> 2;
    wire [1:0] ones_px = (x - 11'd66) >> 2;
    wire [2:0] ones_py = (y - 10'd40) >> 2;
    wire score_pix = (score_area_tens && digit_on(tens,tens_px,tens_py)) || (score_area_ones && digit_on(ones,ones_px,ones_py));

    always @(*) begin
        if (!active_video) begin red=8'h00; green=8'h00; blue=8'h00; end
        else begin
            if (bg_white) begin red=8'hFF; green=8'hFF; blue=8'hFF; end
            else begin red=8'h00; green=8'h00; blue=8'h00; end
            if (grid) begin red = bg_white ? 8'hE0 : 8'h10; green = bg_white ? 8'hE0 : 8'h10; blue = bg_white ? 8'hE0 : 8'h10; end
            if (border || food_pix || score_pix) begin red = bg_white ? 8'h00 : 8'hFF; green = bg_white ? 8'h00 : 8'hFF; blue = bg_white ? 8'h00 : 8'hFF; end
            if (snake_pix) begin
                if (snake_white) begin red=8'hFF; green=8'hFF; blue=8'hFF; end
                else begin red=8'h00; green=8'h00; blue=8'h00; end
                // Force visibility if snake color equals background.
                if (snake_white == bg_white) begin red = bg_white ? 8'h00 : 8'hFF; green = bg_white ? 8'h00 : 8'hFF; blue = bg_white ? 8'h00 : 8'hFF; end
            end
            if (state == ST_OVER && blink) begin red = red >> 1; green = green >> 1; blue = blue >> 1; end
        end
    end
endmodule

module uart_command_unit (
    input wire clk,
    input wire rx,
    output wire tx,
    output reg res_mode = 1'b0,
    output reg [7:0] speed_value = 8'd8,
    output reg snake_white = 1'b1,
    output reg bg_white = 1'b0,
    output reg reset_req = 1'b0
);
    wire rx_ready;
    wire [7:0] rx_data;
    reg tx_start = 1'b0;
    reg [7:0] tx_data = 8'd0;
    wire tx_busy;

    uart_rx #(.CLK_HZ(50000000), .BAUD(115200)) RX(.clk(clk), .rx(rx), .data(rx_data), .ready(rx_ready));
    uart_tx #(.CLK_HZ(50000000), .BAUD(115200)) TX(.clk(clk), .start(tx_start), .data(tx_data), .tx(tx), .busy(tx_busy));

    reg [7:0] c0 = 8'd0;
    reg [7:0] c1 = 8'd0;
    reg [7:0] c2 = 8'd0;
    reg [7:0] c3 = 8'd0;
    reg [7:0] c4 = 8'd0;
    reg [7:0] c5 = 8'd0;
    reg [7:0] c6 = 8'd0;
    reg [7:0] c7 = 8'd0;
    reg [3:0] len = 4'd0;

    reg [4:0] tx_msg_len = 5'd0;
    reg [4:0] tx_idx = 5'd0;
    reg sending = 1'b0;

    function [7:0] upper;
        input [7:0] ch;
        begin
            if ((ch >= 8'h61) && (ch <= 8'h7A))
                upper = ch - 8'h20;
            else
                upper = ch;
        end
    endfunction

    function cmd3;
        input [7:0] a0, a1, a2;
        begin
            cmd3 = (len == 4'd3) && (c0 == a0) && (c1 == a1) && (c2 == a2);
        end
    endfunction

    function cmd4;
        input [7:0] a0, a1, a2, a3;
        begin
            cmd4 = (len == 4'd4) && (c0 == a0) && (c1 == a1) && (c2 == a2) && (c3 == a3);
        end
    endfunction

    function cmd6;
        input [7:0] a0, a1, a2, a3, a4, a5;
        begin
            cmd6 = (len == 4'd6) && (c0 == a0) && (c1 == a1) && (c2 == a2) &&
                   (c3 == a3) && (c4 == a4) && (c5 == a5);
        end
    endfunction

    task clear_cmd;
        begin
            len <= 4'd0;
            c0 <= 8'd0; c1 <= 8'd0; c2 <= 8'd0; c3 <= 8'd0;
            c4 <= 8'd0; c5 <= 8'd0; c6 <= 8'd0; c7 <= 8'd0;
        end
    endtask

    task start_ok;
        begin
            c0 <= 8'h4F; // O
            c1 <= 8'h4B; // K
            c2 <= 8'd13;
            c3 <= 8'd10;
            tx_msg_len <= 5'd4;
            tx_idx <= 5'd0;
            sending <= 1'b1;
        end
    endtask

    task start_unknown;
        begin
            c0 <= 8'h55; // U
            c1 <= 8'h6E; // n
            c2 <= 8'h6B; // k
            c3 <= 8'h6E; // n
            c4 <= 8'h6F; // o
            c5 <= 8'h77; // w
            c6 <= 8'h6E; // n
            c7 <= 8'h20; // space
            tx_msg_len <= 5'd17;
            tx_idx <= 5'd0;
            sending <= 1'b1;
        end
    endtask

    always @(posedge clk) begin
        reset_req <= 1'b0;
        tx_start <= 1'b0;

        if (rx_ready) begin
            if ((rx_data == 8'd13) || (rx_data == 8'd10)) begin
                if (len != 4'd0) begin
                    if (cmd4(8'h53,8'h50,8'h44,8'h31)) begin       // SPD1
                        speed_value <= 8'd14;
                        start_ok();
                    end else if (cmd4(8'h53,8'h50,8'h44,8'h32)) begin // SPD2
                        speed_value <= 8'd8;
                        start_ok();
                    end else if (cmd4(8'h53,8'h50,8'h44,8'h33)) begin // SPD3
                        speed_value <= 8'd4;
                        start_ok();
                    end else if (cmd3(8'h52,8'h53,8'h54)) begin       // RST
                        reset_req <= 1'b1;
                        start_ok();
                    end else if (cmd6(8'h53,8'h4E,8'h41,8'h4B,8'h45,8'h57)) begin // SNAKEW
                        snake_white <= 1'b1;
                        start_ok();
                    end else if (cmd6(8'h53,8'h4E,8'h41,8'h4B,8'h45,8'h42)) begin // SNAKEB
                        snake_white <= 1'b0;
                        start_ok();
                    end else if (cmd3(8'h42,8'h47,8'h57)) begin       // BGW
                        bg_white <= 1'b1;
                        start_ok();
                    end else if (cmd3(8'h42,8'h47,8'h42)) begin       // BGB
                        bg_white <= 1'b0;
                        start_ok();
                    end else if (cmd4(8'h52,8'h45,8'h53,8'h30)) begin // RES0
                        res_mode <= 1'b0;
                        reset_req <= 1'b1;
                        start_ok();
                    end else if (cmd4(8'h52,8'h45,8'h53,8'h31)) begin // RES1
                        res_mode <= 1'b1;
                        reset_req <= 1'b1;
                        start_ok();
                    end else begin
                        start_unknown();
                    end
                    clear_cmd();
                end
            end else if ((rx_data != 8'h20) && (rx_data != 8'h09)) begin
                case (len)
                    4'd0: c0 <= upper(rx_data);
                    4'd1: c1 <= upper(rx_data);
                    4'd2: c2 <= upper(rx_data);
                    4'd3: c3 <= upper(rx_data);
                    4'd4: c4 <= upper(rx_data);
                    4'd5: c5 <= upper(rx_data);
                    4'd6: c6 <= upper(rx_data);
                    default: c7 <= upper(rx_data);
                endcase
                if (len < 4'd8)
                    len <= len + 4'd1;
            end
        end

        if (sending && !tx_busy && !tx_start) begin
            case (tx_idx)
                5'd0:  tx_data <= c0;
                5'd1:  tx_data <= c1;
                5'd2:  tx_data <= c2;
                5'd3:  tx_data <= c3;
                5'd4:  tx_data <= c4;
                5'd5:  tx_data <= c5;
                5'd6:  tx_data <= c6;
                5'd7:  tx_data <= c7;
                5'd8:  tx_data <= 8'h63; // c
                5'd9:  tx_data <= 8'h6F; // o
                5'd10: tx_data <= 8'h6D; // m
                5'd11: tx_data <= 8'h6D; // m
                5'd12: tx_data <= 8'h61; // a
                5'd13: tx_data <= 8'h6E; // n
                5'd14: tx_data <= 8'h64; // d
                5'd15: tx_data <= 8'd13;
                default: tx_data <= 8'd10;
            endcase
            tx_start <= 1'b1;
            if (tx_idx == (tx_msg_len - 5'd1))
                sending <= 1'b0;
            else
                tx_idx <= tx_idx + 5'd1;
        end
    end
endmodule

module uart_rx #(parameter integer CLK_HZ=50000000, parameter integer BAUD=115200)(
    input wire clk, input wire rx, output reg [7:0] data=8'd0, output reg ready=1'b0
);
    localparam integer DIV = CLK_HZ / BAUD;
    reg [15:0] cnt=0; reg [3:0] bitn=0; reg [1:0] state=0; reg [7:0] sh=0; reg r0=1'b1,r1=1'b1;
    always @(posedge clk) begin
        r0 <= rx; r1 <= r0; ready <= 1'b0;
        case(state)
            0: if(!r1) begin state<=1; cnt<=DIV/2; bitn<=0; end
            1: if(cnt==0) begin state<=2; cnt<=DIV-1; end else cnt<=cnt-1;
            2: if(cnt==0) begin sh[bitn]<=r1; cnt<=DIV-1; if(bitn==7) state<=3; else bitn<=bitn+1; end else cnt<=cnt-1;
            3: if(cnt==0) begin data<=sh; ready<=1'b1; state<=0; end else cnt<=cnt-1;
        endcase
    end
endmodule

module uart_tx #(parameter integer CLK_HZ=50000000, parameter integer BAUD=115200)(
    input wire clk, input wire start, input wire [7:0] data, output reg tx=1'b1, output reg busy=1'b0
);
    localparam integer DIV = CLK_HZ / BAUD;
    reg [15:0] cnt=0; reg [3:0] bitn=0; reg [9:0] sh=10'h3FF;
    always @(posedge clk) begin
        if(!busy) begin
            tx <= 1'b1;
            if(start) begin sh <= {1'b1, data, 1'b0}; busy<=1'b1; cnt<=DIV-1; bitn<=0; end
        end else begin
            tx <= sh[0];
            if(cnt==0) begin sh <= {1'b1, sh[9:1]}; cnt<=DIV-1; if(bitn==9) busy<=1'b0; else bitn<=bitn+1; end
            else cnt<=cnt-1;
        end
    end
endmodule
