module video_timing_multi (
    input  wire        clk,
    input  wire        mode_1024,     // 0 = 800x600@60, 1 = 1024x768@60

    output reg  [10:0] x = 11'd0,
    output reg  [10:0] y = 11'd0,

    output wire        hsync,
    output wire        vsync,
    output wire        active_video
);
    // VESA 800x600 @ 60 Hz, pixel clock 40 MHz.
    wire [10:0] h_visible = mode_1024 ? 11'd1024 : 11'd800;
    wire [10:0] h_front   = mode_1024 ? 11'd24   : 11'd40;
    wire [10:0] h_sync    = mode_1024 ? 11'd136  : 11'd128;
    wire [10:0] h_back    = mode_1024 ? 11'd160  : 11'd88;
    wire [10:0] h_total   = mode_1024 ? 11'd1344 : 11'd1056;

    wire [10:0] v_visible = mode_1024 ? 11'd768 : 11'd600;
    wire [10:0] v_front   = mode_1024 ? 11'd3   : 11'd1;
    wire [10:0] v_sync    = mode_1024 ? 11'd6   : 11'd4;
    wire [10:0] v_back    = mode_1024 ? 11'd29  : 11'd23;
    wire [10:0] v_total   = mode_1024 ? 11'd806 : 11'd628;

    always @(posedge clk) begin
        if (x == h_total - 11'd1) begin
            x <= 11'd0;
            if (y == v_total - 11'd1)
                y <= 11'd0;
            else
                y <= y + 11'd1;
        end else begin
            x <= x + 11'd1;
        end
    end

    assign active_video = (x < h_visible) && (y < v_visible);

    // 800x600@60 and 1024x768@60 VESA modes use positive sync pulses.
    assign hsync = ((x >= h_visible + h_front) &&
                    (x <  h_visible + h_front + h_sync));

    assign vsync = ((y >= v_visible + v_front) &&
                    (y <  v_visible + v_front + v_sync));
endmodule
