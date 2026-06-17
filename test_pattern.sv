module test_pattern (
    input  wire [9:0] x,
    input  wire [9:0] y,
    input  wire       active_video,

    output reg  [7:0] red,
    output reg  [7:0] green,
    output reg  [7:0] blue
);

    always @(*) begin
        if (!active_video) begin
            red   = 8'h00;
            green = 8'h00;
            blue  = 8'h00;
        end else if (x < 10'd160) begin
            red   = 8'hFF; // красная полоса
            green = 8'h00;
            blue  = 8'h00;
        end else if (x < 10'd320) begin
            red   = 8'h00;
            green = 8'hFF; // зеленая полоса
            blue  = 8'h00;
        end else if (x < 10'd480) begin
            red   = 8'h00;
            green = 8'h00;
            blue  = 8'hFF; // синяя полоса
        end else begin
            // Белая область с простой черной сеткой, чтобы было видно синхронизацию.
            if ((x[4:0] == 5'd0) || (y[4:0] == 5'd0)) begin
                red   = 8'h00;
                green = 8'h00;
                blue  = 8'h00;
            end else begin
                red   = 8'hFF;
                green = 8'hFF;
                blue  = 8'hFF;
            end
        end
    end

endmodule