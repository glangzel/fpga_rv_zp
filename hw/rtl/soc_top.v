// ============================================================================
// Tang Primer 20K Dock — VexRiscv SoC Top Module
// Source of Truth: docs/memory_map.md
//
// アドレスマップ:
//   0x0000_0000 - 0x0000_FFFF : ROM   (64 KB BSRAM, INIT_FILE="firmware.hex")
//   0x2000_0000 - 0x2000_3FFF : SRAM  (16 KB BSRAM)
//   0x4000_0000 - 0x4000_0FFF : UART0 (NS16550 互換, 115200 bps)
//   0x4000_1000 - 0x4000_1FFF : GPIO0 (LED0..5, KEY0)
//   0x4001_0000 - 0x4001_FFFF : CLINT (RISC-V Machine Timer)
// ============================================================================
`default_nettype none

module soc_top #(
    parameter integer CLK_FREQ_HZ = 27_000_000,
    parameter integer BAUD_RATE   = 115200,
    parameter         ROM_INIT    = "firmware.hex"
) (
    input  wire       sys_clk,    // 27 MHz Crystal (Pin H11)
    input  wire       sys_rst_n,  // KEY0 Button, Active-Low (Pin T10)
    output wire       uart_tx,    // BL702 USB-UART TX (Pin M11)
    input  wire       uart_rx,    // BL702 USB-UART RX (Pin T13)
    output wire [5:0] led_n       // Onboard LEDs x6, Active-Low
);
    // ------------------------------------------------------------------------
    // 1. 非同期リセット同期化（パワーオンリセット延長カウンタ付き）
    // ------------------------------------------------------------------------
    reg [1:0] rst_sync_n;
    always @(posedge sys_clk or negedge sys_rst_n) begin
        if (!sys_rst_n) rst_sync_n <= 2'b00;
        else            rst_sync_n <= {rst_sync_n[0], 1'b1};
    end

    reg [7:0] por_cnt = 8'h00;
    always @(posedge sys_clk) begin
        if (!rst_sync_n[1]) begin
            por_cnt <= 8'h00;
        end else if (por_cnt != 8'hFF) begin
            por_cnt <= por_cnt + 8'h01;
        end
    end
    wire rst = (por_cnt != 8'hFF); // 同期アクティブハイ・リセット

    // ------------------------------------------------------------------------
    // 2. VexRiscv CPU コア（Wishbone iBus + dBus）
    //    ※ hw/ip/VexRiscv.v を Gowin EDA プロジェクトへ追加すること
    // ------------------------------------------------------------------------
    wire        ibus_cyc, ibus_stb, ibus_ack, ibus_err;
    wire [29:0] ibus_adr;
    wire [31:0] ibus_dat_r;

    wire        dbus_cyc, dbus_stb, dbus_we, dbus_ack, dbus_err;
    wire [3:0]  dbus_sel;
    wire [29:0] dbus_adr;
    wire [31:0] dbus_dat_w;
    wire [31:0] dbus_dat_r;

    wire        timer_irq;
    wire        soft_irq;
    wire        uart_irq;

    VexRiscv u_cpu (
        .clk                   (sys_clk),
        .reset                 (rst),
        .timerInterrupt        (timer_irq),
        .externalInterrupt     (uart_irq),
        .softwareInterrupt     (soft_irq),
        // Instruction Wishbone Bus (Word address [29:0])
        .iBusWishbone_CYC      (ibus_cyc),
        .iBusWishbone_STB      (ibus_stb),
        .iBusWishbone_ACK      (ibus_ack),
        .iBusWishbone_WE       (),
        .iBusWishbone_ADR      (ibus_adr),
        .iBusWishbone_DAT_MISO (ibus_dat_r),
        .iBusWishbone_DAT_MOSI (),
        .iBusWishbone_SEL      (),
        .iBusWishbone_ERR      (ibus_err),
        .iBusWishbone_BTE      (),
        .iBusWishbone_CTI      (),
        // Data Wishbone Bus (Word address [29:0])
        .dBusWishbone_CYC      (dbus_cyc),
        .dBusWishbone_STB      (dbus_stb),
        .dBusWishbone_ACK      (dbus_ack),
        .dBusWishbone_WE       (dbus_we),
        .dBusWishbone_ADR      (dbus_adr),
        .dBusWishbone_DAT_MISO (dbus_dat_r),
        .dBusWishbone_DAT_MOSI (dbus_dat_w),
        .dBusWishbone_SEL      (dbus_sel),
        .dBusWishbone_ERR      (dbus_err),
        .dBusWishbone_BTE      (),
        .dBusWishbone_CTI      ()
    );

    // ------------------------------------------------------------------------
    // 3. シンプル 2-to-1 Wishbone アービタ（dBus 優先）
    //    トランザクション完了 (ACK) までグラントをロックする安全設計
    // ------------------------------------------------------------------------
    reg  grant_d;
    reg  bus_locked;
    wire ibus_req = ibus_cyc && ibus_stb;
    wire dbus_req = dbus_cyc && dbus_stb;

    wire wb_ack_mux;

    always @(posedge sys_clk) begin
        if (rst) begin
            grant_d    <= 1'b0;
            bus_locked <= 1'b0;
        end else if (!bus_locked) begin
            if (dbus_req) begin
                grant_d    <= 1'b1;
                bus_locked <= 1'b1;
            end else if (ibus_req) begin
                grant_d    <= 1'b0;
                bus_locked <= 1'b1;
            end
        end else if (wb_ack_mux) begin
            bus_locked <= 1'b0;
        end
    end

    wire        sel_d   = bus_locked ? grant_d : dbus_req;
    wire        wb_cyc  = sel_d ? dbus_cyc : ibus_cyc;
    wire        wb_stb  = sel_d ? dbus_stb : ibus_stb;
    wire        wb_we   = sel_d ? dbus_we  : 1'b0;
    wire [3:0]  wb_sel  = sel_d ? dbus_sel : 4'b1111;
    wire [31:0] wb_adr  = sel_d ? {dbus_adr, 2'b00} : {ibus_adr, 2'b00};
    wire [31:0] wb_datw = sel_d ? dbus_dat_w : 32'h0000_0000;

    // ------------------------------------------------------------------------
    // 4. アドレスデコーダ（docs/memory_map.md に完全準拠）
    // ------------------------------------------------------------------------
    wire sel_rom   = (wb_adr[31:16] == 16'h0000); // 0x0000_0000 - 0x0000_FFFF (64 KB)
    wire sel_sram  = (wb_adr[31:14] == 18'h08000); // 0x2000_0000 - 0x2000_3FFF (16 KB)
    wire sel_uart  = (wb_adr[31:12] == 20'h40000); // 0x4000_0000 - 0x4000_0FFF (4 KB)
    wire sel_gpio  = (wb_adr[31:12] == 20'h40001); // 0x4000_1000 - 0x4000_1FFF (4 KB)
    wire sel_clint = (wb_adr[31:16] == 16'h4001);  // 0x4001_0000 - 0x4001_FFFF (64 KB)
    wire sel_none  = !(sel_rom || sel_sram || sel_uart || sel_gpio || sel_clint);

    // ------------------------------------------------------------------------
    // 5. スレーブペリフェラル・メモリ インスタンス
    // ------------------------------------------------------------------------
    wire [31:0] rom_dat, sram_dat, uart_dat, gpio_dat, clint_dat;
    wire        rom_ack, sram_ack, uart_ack, gpio_ack, clint_ack;

    // ROM: 64 KB (16384 words x 32-bit, 32 BSRAMs)
    wb_ram #(
        .DEPTH_WORDS (16384),
        .ADDR_WIDTH  (14),
        .READ_ONLY   (1),
        .INIT_FILE   (ROM_INIT)
    ) u_rom (
        .clk      (sys_clk),
        .rst      (rst),
        .wb_cyc_i (wb_cyc && sel_rom),
        .wb_stb_i (wb_stb && sel_rom),
        .wb_we_i  (1'b0),
        .wb_sel_i (wb_sel),
        .wb_adr_i (wb_adr[15:2]),
        .wb_dat_i (32'h0),
        .wb_dat_o (rom_dat),
        .wb_ack_o (rom_ack)
    );

    // SRAM: 16 KB (4096 words x 32-bit, 8 BSRAMs)
    wb_ram #(
        .DEPTH_WORDS (4096),
        .ADDR_WIDTH  (12),
        .READ_ONLY   (0),
        .INIT_FILE   ("")
    ) u_sram (
        .clk      (sys_clk),
        .rst      (rst),
        .wb_cyc_i (wb_cyc && sel_sram),
        .wb_stb_i (wb_stb && sel_sram),
        .wb_we_i  (wb_we),
        .wb_sel_i (wb_sel),
        .wb_adr_i (wb_adr[13:2]),
        .wb_dat_i (wb_datw),
        .wb_dat_o (sram_dat),
        .wb_ack_o (sram_ack)
    );

    // UART0: NS16550 Compatible (Base: 0x4000_0000)
    wb_uart_ns16550 #(
        .CLK_FREQ_HZ (CLK_FREQ_HZ),
        .BAUD_RATE   (BAUD_RATE)
    ) u_uart0 (
        .clk      (sys_clk),
        .rst      (rst),
        .wb_cyc_i (wb_cyc && sel_uart),
        .wb_stb_i (wb_stb && sel_uart),
        .wb_we_i  (wb_we),
        .wb_sel_i (wb_sel),
        .wb_adr_i (wb_adr[4:0]),
        .wb_dat_i (wb_datw),
        .wb_dat_o (uart_dat),
        .wb_ack_o (uart_ack),
        .uart_tx  (uart_tx),
        .uart_rx  (uart_rx),
        .irq_o    (uart_irq)
    );

    // GPIO0: LED & KEY (Base: 0x4000_1000)
    wb_gpio u_gpio0 (
        .clk      (sys_clk),
        .rst      (rst),
        .wb_cyc_i (wb_cyc && sel_gpio),
        .wb_stb_i (wb_stb && sel_gpio),
        .wb_we_i  (wb_we),
        .wb_sel_i (wb_sel),
        .wb_adr_i (wb_adr[3:0]),
        .wb_dat_i (wb_datw),
        .wb_dat_o (gpio_dat),
        .wb_ack_o (gpio_ack),
        .led_n    (led_n),
        .key_n    (sys_rst_n)
    );

    // CLINT: Machine Timer (Base: 0x4001_0000)
    wb_clint u_clint (
        .clk         (sys_clk),
        .rst         (rst),
        .wb_cyc_i    (wb_cyc && sel_clint),
        .wb_stb_i    (wb_stb && sel_clint),
        .wb_we_i     (wb_we),
        .wb_sel_i    (wb_sel),
        .wb_adr_i    (wb_adr[15:0]),
        .wb_dat_i    (wb_datw),
        .wb_dat_o    (clint_dat),
        .wb_ack_o    (clint_ack),
        .timer_irq_o (timer_irq),
        .soft_irq_o  (soft_irq)
    );

    // 未マップ領域へのアクセス時にバスハングを防ぐダミー ACK
    reg none_ack;
    always @(posedge sys_clk) begin
        if (rst) none_ack <= 1'b0;
        else     none_ack <= wb_cyc && wb_stb && sel_none && !none_ack;
    end

    // ------------------------------------------------------------------------
    // 6. リードデータ & ACK マルチプレクサ
    // ------------------------------------------------------------------------
    wire [31:0] wb_datr_mux = sel_rom   ? rom_dat   :
                              sel_sram  ? sram_dat  :
                              sel_uart  ? uart_dat  :
                              sel_gpio  ? gpio_dat  :
                              sel_clint ? clint_dat :
                                          32'hDEAD_BEEF;

    assign wb_ack_mux = rom_ack | sram_ack | uart_ack | gpio_ack | clint_ack | none_ack;

    assign ibus_dat_r = wb_datr_mux;
    assign dbus_dat_r = wb_datr_mux;
    assign ibus_ack   = !sel_d && wb_ack_mux;
    assign dbus_ack   =  sel_d && wb_ack_mux;
    assign ibus_err   = 1'b0;
    assign dbus_err   = 1'b0;

endmodule

`default_nettype wire
