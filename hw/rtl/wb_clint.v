// ============================================================================
// SiFive CLINT-Compatible Machine Timer (Base: 0x4001_0000)
// Source of Truth: docs/memory_map.md Section 3.3
//
// Zephyr 標準 `riscv,machine-timer` ドライバ互換:
//   0x0000 MSIP        (R/W) : [0] Software Interrupt Pending
//   0x4000 MTIMECMP_LO (R/W) : mtimecmp[31:0]
//   0x4004 MTIMECMP_HI (R/W) : mtimecmp[63:32]
//   0xBFF8 MTIME_LO    (R/W) : mtime[31:0]
//   0xBFFC MTIME_HI    (R/W) : mtime[63:32]
// ============================================================================
`default_nettype none

module wb_clint (
    input  wire        clk,
    input  wire        rst,
    // Wishbone Slave Interface
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [3:0]  wb_sel_i,
    input  wire [15:0] wb_adr_i,   // Byte offset [15:0]
    input  wire [31:0] wb_dat_i,
    output reg  [31:0] wb_dat_o,
    output reg         wb_ack_o,
    // RISC-V Interrupt Outputs
    output wire        timer_irq_o,
    output wire        soft_irq_o
);
    reg        reg_msip;
    reg [63:0] reg_mtime;
    reg [63:0] reg_mtimecmp;

    wire valid = wb_cyc_i && wb_stb_i && !wb_ack_o;

    always @(posedge clk) begin
        if (rst) begin
            wb_ack_o     <= 1'b0;
            wb_dat_o     <= 32'h0000_0000;
            reg_msip     <= 1'b0;
            reg_mtime    <= 64'h0000_0000_0000_0000;
            reg_mtimecmp <= 64'hFFFF_FFFF_FFFF_FFFF; // リセット直後はタイマ割り込み無効
        end else begin
            // 毎クロック 27 MHz で mtime をインクリメント
            reg_mtime <= reg_mtime + 64'd1;
            wb_ack_o  <= valid;

            if (valid) begin
                if (wb_we_i) begin
                    case (wb_adr_i[15:2])
                        14'h0000: reg_msip             <= wb_dat_i[0];       // 0x0000 MSIP
                        14'h1000: reg_mtimecmp[31:0]   <= wb_dat_i;          // 0x4000 MTIMECMP_LO
                        14'h1001: reg_mtimecmp[63:32]  <= wb_dat_i;          // 0x4004 MTIMECMP_HI
                        14'h2FFE: reg_mtime[31:0]      <= wb_dat_i;          // 0xBFF8 MTIME_LO
                        14'h2FFF: reg_mtime[63:32]     <= wb_dat_i;          // 0xBFFC MTIME_HI
                        default: ;
                    endcase
                end else begin
                    case (wb_adr_i[15:2])
                        14'h0000: wb_dat_o <= {31'h0, reg_msip};
                        14'h1000: wb_dat_o <= reg_mtimecmp[31:0];
                        14'h1001: wb_dat_o <= reg_mtimecmp[63:32];
                        14'h2FFE: wb_dat_o <= reg_mtime[31:0];
                        14'h2FFF: wb_dat_o <= reg_mtime[63:32];
                        default:  wb_dat_o <= 32'h0000_0000;
                    endcase
                end
            end
        end
    end

    assign timer_irq_o = (reg_mtime >= reg_mtimecmp);
    assign soft_irq_o  = reg_msip;

endmodule

`default_nettype wire
