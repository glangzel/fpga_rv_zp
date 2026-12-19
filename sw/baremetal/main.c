/* ============================================================================
 * Step 2: RISC-V Bare-metal UART + LED 疎通確認テスト
 * Source of Truth: docs/memory_map.md
 *
 * 目的:
 *   Zephyr を載せる前に、VexRiscv コア・ROM/SRAM・NS16550 UART0・GPIO0 が
 *   TeraTerm (115200bps, 8N1) とオンボード LED で正常動作することを確認する。
 * ============================================================================ */
#include <stdint.h>

/* Memory-Mapped I/O Base Addresses (docs/memory_map.md) */
#define UART0_BASE      0x40000000UL
#define UART0_RBR_THR   (*(volatile uint32_t *)(UART0_BASE + 0x00UL))
#define UART0_LSR       (*(volatile uint32_t *)(UART0_BASE + 0x14UL))
#define UART_LSR_DR     (1UL << 0)  /* Data Ready */
#define UART_LSR_THRE   (1UL << 5)  /* Transmitter Holding Register Empty */

#define GPIO0_BASE      0x40001000UL
#define GPIO0_DATA_OUT  (*(volatile uint32_t *)(GPIO0_BASE + 0x00UL))
#define GPIO0_DIR       (*(volatile uint32_t *)(GPIO0_BASE + 0x04UL))

static void uart_putc(char c)
{
    while ((UART0_LSR & UART_LSR_THRE) == 0U) {
        /* Wait until TX is ready */
    }
    UART0_RBR_THR = (uint32_t)(uint8_t)c;
}

static void uart_puts(const char *s)
{
    while (*s != '\0') {
        if (*s == '\n') {
            uart_putc('\r');
        }
        uart_putc(*s++);
    }
}

int main(void)
{
    uint32_t led_val = 0x01U;

    /* LED0..5 をすべて出力に設定 */
    GPIO0_DIR      = 0x3FU;
    GPIO0_DATA_OUT = led_val;

    uart_puts("\n========================================\n");
    uart_puts(" Tang Primer 20K x VexRiscv Bare-metal\n");
    uart_puts(" UART0 (115200bps) & GPIO0 Test OK!\n");
    uart_puts(" Type any key to echo & toggle LEDs...\n");
    uart_puts("========================================\n");

    for (;;) {
        /* 受信待ちポーリング */
        if ((UART0_LSR & UART_LSR_DR) != 0U) {
            char c = (char)(UART0_RBR_THR & 0xFFU);
            uart_putc(c);
            if (c == '\r') {
                uart_putc('\n');
            }
            /* キー入力ごとに LED パターンをシフト */
            led_val = ((led_val << 1) | (led_val >> 5)) & 0x3FU;
            GPIO0_DATA_OUT = led_val;
        }
    }

    return 0;
}
