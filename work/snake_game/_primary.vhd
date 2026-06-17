library verilog;
use verilog.vl_types.all;
entity snake_game is
    port(
        clk             : in     vl_logic;
        x               : in     vl_logic_vector(10 downto 0);
        y               : in     vl_logic_vector(9 downto 0);
        active_video    : in     vl_logic;
        res_mode        : in     vl_logic;
        btn_up          : in     vl_logic;
        btn_right       : in     vl_logic;
        btn_down        : in     vl_logic;
        btn_left        : in     vl_logic;
        btn_reset       : in     vl_logic;
        speed_setting   : in     vl_logic_vector(7 downto 0);
        snake_white     : in     vl_logic;
        bg_white        : in     vl_logic;
        red             : out    vl_logic_vector(7 downto 0);
        green           : out    vl_logic_vector(7 downto 0);
        blue            : out    vl_logic_vector(7 downto 0)
    );
end snake_game;
