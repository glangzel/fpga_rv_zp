/* ============================================================================
 * Gowin FPGA x VexRiscv x Zephyr RTOS 低レイヤハンズオン
 * Source of Truth: docs/memory_map.md
 * ============================================================================ */
#include <zephyr/kernel.h>
#include <zephyr/sys/printk.h>
#include <zephyr/sys/sys_io.h>

/* GPIO0 MMIO レジスタ (docs/memory_map.md Section 3.2) */
#define GPIO0_BASE      0x40001000UL
#define GPIO0_DATA_OUT  (GPIO0_BASE + 0x00UL)
#define GPIO0_DIR       (GPIO0_BASE + 0x04UL)

int main(void)
{
    /* GPIO0 の全 6bit (LED0..LED5) を出力に設定し、起動確認として LED0 を点灯 */
    sys_write32(0x0000003FU, GPIO0_DIR);
    sys_write32(0x00000001U, GPIO0_DATA_OUT);

    printk("\n====================================================\n");
    printk(" Gowin Tang Primer 20K x VexRiscv x Zephyr RTOS\n");
    printk(" ROM : 0x00000000 (64 KB) | SRAM : 0x20000000 (16 KB)\n");
    printk(" UART: 0x40000000 (115200)| GPIO : 0x40001000 (LED0..5)\n");
    printk("----------------------------------------------------\n");
    printk(" Try:\n");
    printk("   md 0x00000000 32          (Dump ROM instructions)\n");
    printk("   mw 0x40001000 0x0000003f  (Turn ON all 6 LEDs)\n");
    printk("   mw 0x40001000 0x00000000  (Turn OFF all LEDs)\n");
    printk("====================================================\n");

    /* Step 3 (Shell 無効時) でも生存確認できるよう Lチカを継続 */
#if !defined(CONFIG_SHELL)
    uint32_t pat = 0x01U;
    while (1) {
        sys_write32(pat, GPIO0_DATA_OUT);
        pat = ((pat << 1) | (pat >> 5)) & 0x3FU;
        k_msleep(500);
    }
#endif

    return 0;
}
