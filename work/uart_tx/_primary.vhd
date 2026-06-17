library verilog;
use verilog.vl_types.all;
entity uart_tx is
    generic(
        CLK_HZ          : integer := 50000000;
        BAUD            : integer := 115200
    );
    port(
        clk             : in     vl_logic;
        start           : in     vl_logic;
        data            : in     vl_logic_vector(7 downto 0);
        tx              : out    vl_logic;
        busy            : out    vl_logic
    );
    attribute mti_svvh_generic_type : integer;
    attribute mti_svvh_generic_type of CLK_HZ : constant is 2;
    attribute mti_svvh_generic_type of BAUD : constant is 2;
end uart_tx;
