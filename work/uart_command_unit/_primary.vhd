library verilog;
use verilog.vl_types.all;
entity uart_command_unit is
    port(
        clk             : in     vl_logic;
        rx              : in     vl_logic;
        tx              : out    vl_logic;
        res_mode        : out    vl_logic;
        speed_value     : out    vl_logic_vector(7 downto 0);
        snake_white     : out    vl_logic;
        bg_white        : out    vl_logic;
        reset_req       : out    vl_logic
    );
end uart_command_unit;
