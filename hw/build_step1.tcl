# ============================================================================
# Gowin EDA CLI Build Script — Step 1: FPGA 単体 Lチカ (Tang Primer 20K Dock)
# Usage: gw_sh hw/build_step1.tcl
# ============================================================================
set_device -name GW2A-18C GW2A-LV18PG256C8/I7

add_file -type verilog hw/rtl/step1_blinky.v
add_file -type cst     hw/constraints/tang_primer_20k.cst
add_file -type sdc     hw/constraints/tang_primer_20k.sdc

set_option -verilog_std v2001
set_option -top_module step1_blinky
set_option -output_base_name step1_blinky
set_option -use_sspi_as_gpio 1
set_option -use_ready_as_gpio 1
set_option -use_done_as_gpio 1

run all
