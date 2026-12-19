# ============================================================================
# Gowin EDA CLI Build Script — Step 2~4: VexRiscv SoC (Tang Primer 20K Dock)
# Usage:
#   1. Place firmware.hex in repo root (or pass via sw/scripts/bin2hex.py)
#   2. gw_sh hw/build_soc.tcl
# ============================================================================
set_device -name GW2A-18C GW2A-LV18PG256C8/I7

add_file -type verilog hw/ip/VexRiscv.v
add_file -type verilog hw/rtl/wb_ram.v
add_file -type verilog hw/rtl/wb_uart_ns16550.v
add_file -type verilog hw/rtl/wb_gpio.v
add_file -type verilog hw/rtl/wb_clint.v
add_file -type verilog hw/rtl/soc_top.v
add_file -type cst     hw/constraints/tang_primer_20k.cst
add_file -type sdc     hw/constraints/tang_primer_20k.sdc

set_option -verilog_std v2001
set_option -top_module soc_top
set_option -output_base_name gowin_vexriscv_soc
set_option -use_sspi_as_gpio 1
set_option -use_mspi_as_gpio 1
set_option -use_ready_as_gpio 1
set_option -use_done_as_gpio 1

run all
