`timescale 1ns/1ps

module tb_snake_game;

    localparam [2:0] ST_INIT    = 3'd0;
    localparam [2:0] ST_WAIT    = 3'd1;
    localparam [2:0] ST_PLAY    = 3'd2;
    localparam [2:0] ST_UART    = 3'd3;
    localparam [2:0] ST_OVER    = 3'd4;
    localparam [2:0] ST_RESTART = 3'd5;

    localparam [1:0] DIR_UP    = 2'd0;
    localparam [1:0] DIR_RIGHT = 2'd1;
    localparam [1:0] DIR_DOWN  = 2'd2;
    localparam [1:0] DIR_LEFT  = 2'd3;

    reg clk = 1'b0;

    reg [10:0] x = 11'd1;
    reg [9:0]  y = 10'd1;
    reg active_video = 1'b1;
    reg res_mode = 1'b0;

    reg btn_up = 1'b0;
    reg btn_right = 1'b0;
    reg btn_down = 1'b0;
    reg btn_left = 1'b0;
    reg btn_reset = 1'b0;

    reg [7:0] speed_setting = 8'd1;
    reg snake_white = 1'b1;
    reg bg_white = 1'b0;

    wire [7:0] red;
    wire [7:0] green;
    wire [7:0] blue;

    reg [6:0] old_x;
    reg [5:0] old_y;

    snake_game dut (
        .clk(clk),
        .x(x),
        .y(y),
        .active_video(active_video),
        .res_mode(res_mode),

        .btn_up(btn_up),
        .btn_right(btn_right),
        .btn_down(btn_down),
        .btn_left(btn_left),
        .btn_reset(btn_reset),

        .speed_setting(speed_setting),
        .snake_white(snake_white),
        .bg_white(bg_white),

        .red(red),
        .green(green),
        .blue(blue)
    );

    always #5 clk = ~clk;

    task wait_clocks;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1)
                @(posedge clk);
        end
    endtask

    task frame_pulse;
        begin
            x = 11'd0;
            y = 10'd0;
            wait_clocks(1);
            x = 11'd1;
            y = 10'd1;
            wait_clocks(1);
        end
    endtask

    task wait_frames;
        input integer n;
        integer k;
        begin
            for (k = 0; k < n; k = k + 1)
                frame_pulse();
        end
    endtask

    task press_reset;
        begin
            x = 11'd1;
            y = 10'd1;
            btn_reset = 1'b1;
            wait_clocks(2);
            btn_reset = 1'b0;
            frame_pulse();
            frame_pulse();
        end
    endtask

    task press_right;
        begin
            x = 11'd1;
            y = 10'd1;
            btn_right = 1'b1;
            wait_clocks(2);
            btn_right = 1'b0;
            frame_pulse();
        end
    endtask

    task press_left;
        begin
            x = 11'd1;
            y = 10'd1;
            btn_left = 1'b1;
            wait_clocks(2);
            btn_left = 1'b0;
            frame_pulse();
        end
    endtask

    task press_down;
        begin
            x = 11'd1;
            y = 10'd1;
            btn_down = 1'b1;
            wait_clocks(2);
            btn_down = 1'b0;
            frame_pulse();
        end
    endtask

    task wait_move;
        begin
            wait_frames(3);
        end
    endtask

    initial begin

        $display("=== snake_game testbench started ===");

        // RESET
        press_reset();

        if (dut.snake_len !== 6'd1) begin
            $display("ERROR: initial snake length=%0d", dut.snake_len);
            $stop;
        end

        if (dut.score !== 8'd0) begin
            $display("ERROR: initial score=%0d", dut.score);
            $stop;
        end

        $display("OK: reset initializes length=1 and score=0");

        // START RIGHT
        press_right();

        if (dut.state !== ST_PLAY) begin
            $display("ERROR: game did not enter ST_PLAY state=%0d", dut.state);
            $stop;
        end

        $display("OK: game enters play mode");

        // MOVEMENT CHECK
        old_x = dut.snake_x[0];

        wait_move();

        if (dut.snake_x[0] <= old_x) begin
            $display("ERROR: snake did not move right old=%0d new=%0d",
                     old_x, dut.snake_x[0]);
            $stop;
        end

        $display("OK: automatic movement works");

        // REVERSE BLOCK
        old_x = dut.snake_x[0];

        press_left();
        wait_move();

        if (dut.snake_x[0] < old_x) begin
            $display("ERROR: reverse direction accepted");
            $stop;
        end

        $display("OK: reverse direction is blocked");

        // TURN DOWN
        old_y = dut.snake_y[0];

        press_down();
        wait_move();

        if (dut.snake_y[0] <= old_y) begin
            $display("ERROR: turn down failed old=%0d new=%0d",
                     old_y, dut.snake_y[0]);
            $stop;
        end

        $display("OK: direction change works");

        // WALL COLLISION TEST

        force dut.dir = DIR_RIGHT;
        force dut.next_dir = DIR_RIGHT;
        force dut.snake_x[0] = 7'd48;
        force dut.snake_y[0] = 6'd10;

        wait_move();

        release dut.dir;
        release dut.next_dir;
        release dut.snake_x[0];
        release dut.snake_y[0];

        wait_clocks(5);

        if (dut.state !== ST_OVER) begin
            $display("ERROR: wall collision failed state=%0d", dut.state);
            $stop;
        end

        $display("OK: wall collision causes game over");

        $display("=== ALL TESTS PASSED ===");

        $stop;
    end

endmodule