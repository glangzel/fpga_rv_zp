// ============================================================================
// Minimal NS16550-Compatible Wishbone UART (Base: 0x4000_0000)
// Source of Truth: docs/memory_map.md Section 3.1
//
// 特徴:
//   - Zephyr 標準 `ns16550` ドライバ (`reg-shift = <2>`, `reg-io-width = <1>`) 互換
//   - 27 MHz / 115200 bps (1 bit = 234 clk) をデフォルト設定
//   - 1 バイト RX バッファ + 1 バイト TX シフタの最小構成（小規模 FPGA 向け）
// ============================================================================
`default_nettype none

module wb_uart_ns16550 #(
    parameter integer CLK_FREQ_HZ = 27_000_000,
    parameter integer BAUD_RATE   = 115200
) (
    input  wire        clk,
    input  wire        rst,
    // Wishbone Slave Interface
    input  wire        wb_cyc_i,
    input  wire        wb_stb_i,
    input  wire        wb_we_i,
    input  wire [3:0]  wb_sel_i,
    input  wire [4:0]  wb_adr_i,   // Byte offset [4:0] (0x00 .. 0x1C)
    input  wire [31:0] wb_dat_i,
    output reg  [31:0] wb_dat_o,
    output reg         wb_ack_o,
    // Serial Pins & IRQ
    output reg         uart_tx,
    input  wire        uart_rx,
    output wire        irq_o
);
    // 1 ビット幅のクロック数 (27,000,000 / 115200 = 234)
    localparam integer BIT_TICKS  = CLK_FREQ_HZ / BAUD_RATE;
    localparam integer HALF_TICKS = BIT_TICKS / 2;

    // レジスタオフセット (32-bit 境界, reg-shift = 2)
    localparam [2:0] REG_RBR_THR = 3'd0; // 0x00
    localparam [2:0] REG_IER     = 3'd1; // 0x04
    localparam [2:0] REG_IIR_FCR = 3'd2; // 0x08
    localparam [2:0] REG_LCR     = 3'd3; // 0x0C
    localparam [2:0] REG_MCR     = 3'd4; // 0x10
    localparam [2:0] REG_LSR     = 3'd5; // 0x14
    localparam [2:0] REG_MSR     = 3'd6; // 0x18
    localparam [2:0] REG_SCR     = 3'd7; // 0x1C

    // NS16550 互換レジスタ
    reg [7:0] reg_ier;
    reg [7:0] reg_lcr;
    reg [7:0] reg_mcr;
    reg [7:0] reg_scr;
    reg [7:0] reg_dll;
    reg [7:0] reg_dlm;

    wire dlab = reg_lcr[7];

    // ------------------------------------------------------------------------
    // UART 送信部 (TX: 8N1)
    // ------------------------------------------------------------------------
    reg        tx_busy;
    reg [9:0]  tx_shift;   // {stop(1), data[7:0], start(0)}
    reg [3:0]  tx_bit_cnt;
    reg [15:0] tx_clk_cnt;
    reg        tx_start;
    reg [7:0]  tx_data_in;

    always @(posedge clk) begin
        if (rst) begin
            uart_tx    <= 1'b1;
            tx_busy    <= 1'b0;
            tx_shift   <= 10'h3FF;
            tx_bit_cnt <= 4'd0;
            tx_clk_cnt <= 16'd0;
        end else if (!tx_busy) begin
            uart_tx <= 1'b1;
            if (tx_start) begin
                tx_busy    <= 1'b1;
                tx_shift   <= {1'b1, tx_data_in, 1'b0};
                tx_bit_cnt <= 4'd10;
                tx_clk_cnt <= 16'd0;
                uart_tx    <= 1'b0; // Start bit
            end
        end else begin
            if (tx_clk_cnt == BIT_TICKS[15:0] - 16'd1) begin
                tx_clk_cnt <= 16'd0;
                if (tx_bit_cnt == 4'd1) begin
                    tx_busy <= 1'b0;
                    uart_tx <= 1'b1;
                end else begin
                    tx_bit_cnt <= tx_bit_cnt - 4'd1;
                    tx_shift   <= {1'b1, tx_shift[9:1]};
                    uart_tx    <= tx_shift[1];
                end
            end else begin
                tx_clk_cnt <= tx_clk_cnt + 16'd1;
            end
        end
    end

    // ------------------------------------------------------------------------
    // UART 受信部 (RX: 8N1 + 2段FF同期化)
    // ------------------------------------------------------------------------
    reg [2:0]  rx_sync;
    always @(posedge clk) begin
        if (rst) begin
            rx_sync <= 3'b111;
        end else begin
            rx_sync <= {rx_sync[1:0], uart_rx};
        end
    end
    wire rx_in = rx_sync[2];

    localparam [1:0] RX_IDLE  = 2'd0;
    localparam [1:0] RX_START = 2'd1;
    localparam [1:0] RX_DATA  = 2'd2;
    localparam [1:0] RX_STOP  = 2'd3;

    reg [1:0]  rx_state;
    reg [15:0] rx_clk_cnt;
    reg [2:0]  rx_bit_idx;
    reg [7:0]  rx_shift;
    reg [7:0]  rx_buf;
    reg        rx_valid;   // LSR[0] DR (Data Ready)
    reg        rx_read_clr;

    always @(posedge clk) begin
        if (rst) begin
            rx_state   <= RX_IDLE;
            rx_clk_cnt <= 16'd0;
            rx_bit_idx <= 3'd0;
            rx_shift   <= 8'h00;
            rx_buf     <= 8'h00;
            rx_valid   <= 1'b0;
        end else begin
            if (rx_read_clr) begin
                rx_valid <= 1'b0;
            end

            case (rx_state)
                RX_IDLE: begin
                    if (!rx_in) begin // Start bit falling edge
                        rx_state   <= RX_START;
                        rx_clk_cnt <= 16'd0;
                    end
                end
                RX_START: begin
                    if (rx_clk_cnt == HALF_TICKS[15:0] - 16'd1) begin
                        if (!rx_in) begin
                            rx_state   <= RX_DATA;
                            rx_clk_cnt <= 16'd0;
                            rx_bit_idx <= 3'd0;
                        end else begin
                            rx_state <= RX_IDLE; // ノイズ除去
                        end
                    end else begin
                        rx_clk_cnt <= rx_clk_cnt + 16'd1;
                    end
                end
                RX_DATA: begin
                    if (rx_clk_cnt == BIT_TICKS[15:0] - 16'd1) begin
                        rx_clk_cnt <= 16'd0;
                        rx_shift   <= {rx_in, rx_shift[7:1]};
                        if (rx_bit_idx == 3'd7) begin
                            rx_state <= RX_STOP;
                        end else begin
                            rx_bit_idx <= rx_bit_idx + 3'd1;
                        end
                    end else begin
                        rx_clk_cnt <= rx_clk_cnt + 16'd1;
                    end
                end
                RX_STOP: begin
                    if (rx_clk_cnt == BIT_TICKS[15:0] - 16'd1) begin
                        rx_buf   <= rx_shift;
                        rx_valid <= 1'b1;
                        rx_state <= RX_IDLE;
                    end else begin
                        rx_clk_cnt <= rx_clk_cnt + 16'd1;
                    end
                end
            endcase
        end
    end

    // ------------------------------------------------------------------------
    // Wishbone レジスタインターフェース
    // ------------------------------------------------------------------------
    wire       valid   = wb_cyc_i && wb_stb_i && !wb_ack_o;
    wire [2:0] reg_idx = wb_adr_i[4:2];

    // LSR: bit[6]=TEMT, bit[5]=THRE, bit[0]=DR
    wire [7:0] reg_lsr = {1'b0, ~tx_busy, ~tx_busy, 4'b0000, rx_valid};
    // IIR: 受信データありかつ IER[0]=1 なら 0x04 (Received Data Available)、なければ 0x01
    wire       rx_irq  = rx_valid && reg_ier[0];
    wire [7:0] reg_iir = rx_irq ? 8'h04 : 8'h01;

    assign irq_o = rx_irq;

    always @(posedge clk) begin
        if (rst) begin
            wb_ack_o    <= 1'b0;
            wb_dat_o    <= 32'h0000_0000;
            tx_start    <= 1'b0;
            tx_data_in  <= 8'h00;
            rx_read_clr <= 1'b0;
            reg_ier     <= 8'h00;
            reg_lcr     <= 8'h03; // 8N1
            reg_mcr     <= 8'h00;
            reg_scr     <= 8'h00;
            reg_dll     <= 8'h0F;
            reg_dlm     <= 8'h00;
        end else begin
            wb_ack_o    <= valid;
            tx_start    <= 1'b0;
            rx_read_clr <= 1'b0;

            if (valid) begin
                if (wb_we_i) begin
                    case (reg_idx)
                        REG_RBR_THR: begin
                            if (dlab) begin
                                reg_dll <= wb_dat_i[7:0];
                            end else begin
                                tx_data_in <= wb_dat_i[7:0];
                                tx_start   <= 1'b1;
                            end
                        end
                        REG_IER: begin
                            if (dlab) reg_dlm <= wb_dat_i[7:0];
                            else      reg_ier <= wb_dat_i[7:0];
                        end
                        REG_IIR_FCR: begin
                            // FCR: FIFO リセット等の書き込みは互換のため無視（常に受理）
                        end
                        REG_LCR: reg_lcr <= wb_dat_i[7:0];
                        REG_MCR: reg_mcr <= wb_dat_i[7:0];
                        REG_SCR: reg_scr <= wb_dat_i[7:0];
                        default: ;
                    endcase
                end else begin
                    case (reg_idx)
                        REG_RBR_THR: begin
                            if (dlab) begin
                                wb_dat_o <= {24'h0, reg_dll};
                            end else begin
                                wb_dat_o    <= {24'h0, rx_buf};
                                rx_read_clr <= 1'b1;
                            end
                        end
                        REG_IER:     wb_dat_o <= {24'h0, dlab ? reg_dlm : reg_ier};
                        REG_IIR_FCR: wb_dat_o <= {24'h0, reg_iir};
                        REG_LCR:     wb_dat_o <= {24'h0, reg_lcr};
                        REG_MCR:     wb_dat_o <= {24'h0, reg_mcr};
                        REG_LSR:     wb_dat_o <= {24'h0, reg_lsr};
                        REG_MSR:     wb_dat_o <= 32'h0000_0000;
                        REG_SCR:     wb_dat_o <= {24'h0, reg_scr};
                        default:     wb_dat_o <= 32'h0000_0000;
                    endcase
                end
            end
        end
    end

endmodule

`default_nettype wire
