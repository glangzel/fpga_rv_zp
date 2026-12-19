// ============================================================================
// Parameterized 32-bit Wishbone BSRAM (ROM / SRAM 兼用)
//
// Gowin Synthesis で確実に BSRAM (SP / DP) として推論されるよう、
// 4 本の 8-bit バイト配列として構成し、同期リード/バイトライトを行う。
// ============================================================================
`default_nettype none

module wb_ram #(
    parameter integer DEPTH_WORDS = 4096,     // ワード数 (4096 = 16 KB, 16384 = 64 KB)
    parameter integer ADDR_WIDTH  = 12,       // log2(DEPTH_WORDS)
    parameter         READ_ONLY   = 0,        // 1: ROM モード（書き込み無視）
    parameter         INIT_FILE   = ""        // 初期化用 32-bit Hex ファイル（空なら未初期化）
) (
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  wb_cyc_i,
    input  wire                  wb_stb_i,
    input  wire                  wb_we_i,
    input  wire [3:0]            wb_sel_i,
    input  wire [ADDR_WIDTH-1:0] wb_adr_i,    // ワードアドレス (byte_addr[ADDR_WIDTH+1:2])
    input  wire [31:0]           wb_dat_i,
    output reg  [31:0]           wb_dat_o,
    output reg                   wb_ack_o
);
    // 32-bit 配列（Gowin Synthesis のバイトイネーブル BSRAM 推論パターン）
    reg [31:0] mem [0:DEPTH_WORDS-1];

    initial begin
        if (INIT_FILE != "") begin
            $readmemh(INIT_FILE, mem);
        end
    end

    wire valid = wb_cyc_i && wb_stb_i && !wb_ack_o;

    always @(posedge clk) begin
        if (rst) begin
            wb_ack_o <= 1'b0;
            wb_dat_o <= 32'h0000_0000;
        end else begin
            wb_ack_o <= valid;
            if (valid) begin
                if (wb_we_i && !READ_ONLY) begin
                    if (wb_sel_i[0]) mem[wb_adr_i][ 7: 0] <= wb_dat_i[ 7: 0];
                    if (wb_sel_i[1]) mem[wb_adr_i][15: 8] <= wb_dat_i[15: 8];
                    if (wb_sel_i[2]) mem[wb_adr_i][23:16] <= wb_dat_i[23:16];
                    if (wb_sel_i[3]) mem[wb_adr_i][31:24] <= wb_dat_i[31:24];
                end
                wb_dat_o <= mem[wb_adr_i];
            end
        end
    end

endmodule

`default_nettype wire
