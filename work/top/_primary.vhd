library verilog;
use verilog.vl_types.all;
entity top is
    port(
        CLOCK_50        : in     vl_logic;
        KEY             : in     vl_logic_vector(3 downto 0);
        CPU_RESET_n     : in     vl_logic;
        UART_RXD        : in     vl_logic;
        UART_TXD        : out    vl_logic;
        HDMI_TX_CLK     : out    vl_logic;
        HDMI_TX_HS      : out    vl_logic;
        HDMI_TX_VS      : out    vl_logic;
        HDMI_TX_DE      : out    vl_logic;
        HDMI_TX_D       : out    vl_logic_vector(7 downto 0)
    );
end top;
