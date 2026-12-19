// ============================================================================
// Tang Primer 20K Timing Constraints (.sdc)
// System Clock: 27 MHz (Period = 37.037 ns)
// ============================================================================

create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]

// Asynchronous reset & slow I/O (LED, UART) are false-pathed
set_false_path -from [get_ports {sys_rst_n}]
set_false_path -from [get_ports {uart_rx}]
set_false_path -to   [get_ports {uart_tx}]
set_false_path -to   [get_ports {led_n[*]}]
