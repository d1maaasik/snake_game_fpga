library verilog;
use verilog.vl_types.all;
entity video_timing_multi is
    port(
        clk             : in     vl_logic;
        mode_1024       : in     vl_logic;
        x               : out    vl_logic_vector(10 downto 0);
        y               : out    vl_logic_vector(10 downto 0);
        hsync           : out    vl_logic;
        vsync           : out    vl_logic;
        active_video    : out    vl_logic
    );
end video_timing_multi;
