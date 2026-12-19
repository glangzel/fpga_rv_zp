// ============================================================================
// Step 1: Tang Primer 20K Dock FPGA 単体 Lチカ検証用 Top モジュール
//
// 目的:
//   RISC-V コアを組み込む前に、27 MHz クロック・リセットボタン (KEY0)・
//   オンボード LED 6個 (Active-Low) の物理配線と Gowin EDA 書き込み手順を検証する。
//
// 動作:
//   約 0.5 秒周期で LED0〜LED5 がナイトライダー風に順番に点灯する。
//   KEY0 (sys_rst_n) を押すとリセットされる。
// ============================================================================
`default_nettype none

module step1_blinky #(
    parameter integer CLK_FREQ_HZ = 27_000_000
) (
    input  wire       sys_clk,
    input  wire       sys_rst_n,
    output wire       uart_tx,   // Step 1 では未使用（アイドル状態 High を出力）
    input  wire       uart_rx,   // Step 1 では未使用
    output wire [5:0] led_n      // Active-Low LED
);
    // 未使用ポートのアイドル処理
    assign uart_tx = 1'b1;

    // ------------------------------------------------------------------------
    // 非同期リセット同期化（2段FFシンクロナイザ）
    // ------------------------------------------------------------------------
    reg [1:0] rst_sync_n;
    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) begin
            rst_sync_n <= 2'b00;
        end else begin
            rst_sync_n <= {rst_sync_n[0], 1'b1};
        end
    end
    wire rst_n = rst_sync_n[1];

    // ------------------------------------------------------------------------
    // 0.5 秒周期カウンタ & LED シフトレジスタ
    // ------------------------------------------------------------------------
    localparam integer HALF_SEC_TICKS = (CLK_FREQ_HZ / 2) - 1;

    reg [24:0] cnt;
    reg [5:0]  led_pat; // 正論理（1 で点灯）

    always @(posedge sys_clk) begin
        if (!rst_n) begin
            cnt     <= 25'd0;
            led_pat <= 6'b000001;
        end else if (cnt == HALF_SEC_TICKS[24:0]) begin
            cnt     <= 25'd0;
            led_pat <= {led_pat[4:0], led_pat[5]};
        end else begin
            cnt     <= cnt + 25'd1;
        end
    end

    // Tang Primer 20K Dock の LED は Active-Low のため反転出力
    assign led_n = ~led_pat;

endmodule

`default_nettype wire
