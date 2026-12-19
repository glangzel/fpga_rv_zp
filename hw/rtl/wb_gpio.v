// ============================================================================
// Simple MMIO GPIO Peripheral (Base: 0x4000_1000)
// Source of Truth: docs/memory_map.md Section 3.2
//
// レジスタマップ:
//   0x00 DATA_OUT (R/W) : [5:0] LED 出力（1=点灯、0=消灯）
//   0x04 DIR      (R/W) : [5:0] 方向設定（1=出力、リセット時 0x3F で出力有効）
//   0x08 DATA_IN  (RO)  : [0]   KEY0 ボタン入力（1=押下、0=非押下）
// ============================================================================
`default_nettype none

module wb_gpio (
    input  wire        clk,
    input  wire        rst,
    // Wishbone Slave Interface
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [3:0]  wb_sel_i,
    input  wire [3:0]  wb_adr_i,   // Byte offset [3:0]
    input  wire [31:0] wb_dat_i,
    output reg  [31:0] wb_dat_o,
    output reg         wb_ack_o,
    // Board I/O
    output wire [5:0]  led_n,      // Tang Primer 20K Dock LED (Active-Low)
    input  wire        key_n       // KEY0 Button (Active-Low)
);
    reg [5:0] reg_data_out;
    reg [5:0] reg_dir;
    reg [1:0] key_sync;

    // 入力ボタンの 2 段 FF 同期化
    always @(posedge clk) begin
        if (rst) begin
            key_sync <= 2'b11;
        end else begin
            key_sync <= {key_sync[0], key_n};
        end
    end
    wire key_pressed = ~key_sync[1];

    wire valid = wb_cyc_i && wb_stb_i && !wb_ack_o;

    always @(posedge clk) begin
        if (rst) begin
            wb_ack_o     <= 1'b0;
            wb_dat_o     <= 32'h0000_0000;
            reg_data_out <= 6'b000000;
            reg_dir      <= 6'b111111; // リセット直後から LED 出力を有効化
        end else begin
            wb_ack_o <= valid;
            if (valid) begin
                if (wb_we_i) begin
                    case (wb_adr_i[3:2])
                        2'd0: if (wb_sel_i[0]) reg_data_out <= wb_dat_i[5:0];
                        2'd1: if (wb_sel_i[0]) reg_dir      <= wb_dat_i[5:0];
                        default: ;
                    endcase
                end else begin
                    case (wb_adr_i[3:2])
                        2'd0: wb_dat_o <= {26'h0, reg_data_out};
                        2'd1: wb_dat_o <= {26'h0, reg_dir};
                        2'd2: wb_dat_o <= {31'h0, key_pressed};
                        default: wb_dat_o <= 32'h0000_0000;
                    endcase
                end
            end
        end
    end

    // Active-Low 出力へ変換（SW から 1 を書くと点灯）
    assign led_n = ~(reg_data_out & reg_dir);

endmodule

`default_nettype wire
