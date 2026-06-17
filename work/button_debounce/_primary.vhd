library verilog;
use verilog.vl_types.all;
entity button_debounce is
    generic(
        CLK_HZ          : integer := 50000000;
        DEBOUNCE_MS     : integer := 20
    );
    port(
        clk             : in     vl_logic;
        button_n        : in     vl_logic;
        pressed_pulse   : out    vl_logic
    );
    attribute mti_svvh_generic_type : integer;
    attribute mti_svvh_generic_type of CLK_HZ : constant is 2;
    attribute mti_svvh_generic_type of DEBOUNCE_MS : constant is 2;
end button_debounce;
