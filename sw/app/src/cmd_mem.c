/* ============================================================================
 * カスタム Zephyr Shell コマンド: md (Memory Dump) / mw (Memory Write)
 * Source of Truth: docs/memory_map.md & sw/GEMINI.md
 *
 * 学習ポイント:
 *   1. MMIO アクセスではコンパイラ最適化でロード/ストアが消去されないよう
 *      volatile uint32_t * (または Zephyr 標準 sys_read32/sys_write32) を使う。
 *   2. RISC-V RV32IM では 4 バイト境界に揃っていない 32-bit アクセスが
 *      Load/Store Address Misaligned 例外 (Trap) を引き起こすため境界検証を行う。
 *   3. `md 0x00000000 32` の出力ワード列は `riscv64-zephyr-elf-objdump -d zephyr.elf`
 *      の機械語 (32-bit リトルエンディアン命令) と 1 対 1 で一致する。
 * ============================================================================ */
#include <zephyr/kernel.h>
#include <zephyr/shell/shell.h>
#include <zephyr/sys/sys_io.h>
#include <ctype.h>
#include <errno.h>
#include <stdlib.h>
#include <stdint.h>

#if defined(CONFIG_SHELL)

#define MD_DEFAULT_BYTES  64U
#define MD_MAX_BYTES      1024U

/* 16進文字列を uint32_t へ厳密にパースするヘルパ */
static int parse_hex_u32(const char *str, uint32_t *out)
{
    char *end = NULL;
    unsigned long val;

    if (str == NULL || str[0] == '\0') {
        return -EINVAL;
    }

    errno = 0;
    val = strtoul(str, &end, 16);
    if (errno != 0 || end == str || *end != '\0') {
        return -EINVAL;
    }

    *out = (uint32_t)val;
    return 0;
}

/* ----------------------------------------------------------------------------
 * md <addr> [count_bytes]
 *   指定アドレスから 32-bit ワード単位で読み出し、
 *   「アドレス: 32-bit 16進ワード列 (逆アセンブル照合用) | ASCII」形式で表示する。
 * ---------------------------------------------------------------------------- */
static int cmd_md(const struct shell *sh, size_t argc, char **argv)
{
    uint32_t addr = 0;
    uint32_t count = MD_DEFAULT_BYTES;

    if (argc < 2 || argc > 3) {
        shell_error(sh, "Usage: md <hex_addr> [bytes (default=64, max=1024)]");
        return -EINVAL;
    }

    if (parse_hex_u32(argv[1], &addr) != 0) {
        shell_error(sh, "Invalid hex address: %s", argv[1]);
        return -EINVAL;
    }

    /* RISC-V 32-bit 非アラインメントアクセス例外 (Trap) を防ぐ 4 バイト境界チェック */
    if ((addr & 0x3U) != 0U) {
        shell_error(sh, "Error: Address 0x%08x is not 4-byte aligned (RISC-V misaligned access trap).", addr);
        return -EINVAL;
    }

    if (argc == 3) {
        char *end = NULL;
        unsigned long req = strtoul(argv[2], &end, 0);
        if (end == argv[2] || *end != '\0' || req == 0 || req > MD_MAX_BYTES) {
            shell_error(sh, "Invalid byte count (1..%u): %s", MD_MAX_BYTES, argv[2]);
            return -EINVAL;
        }
        count = (uint32_t)req;
    }

    /* 4 バイト単位に切り上げ */
    uint32_t words = (count + 3U) / 4U;

    for (uint32_t i = 0; i < words; i += 4U) {
        uint32_t line_addr = addr + (i * 4U);
        uint32_t line_words[4] = {0};
        uint32_t n = ((words - i) >= 4U) ? 4U : (words - i);

        shell_fprintf(sh, SHELL_NORMAL, "0x%08x:", line_addr);

        for (uint32_t w = 0; w < 4U; w++) {
            if (w < n) {
                /* volatile 32-bit リード (sys_read32 相当) */
                line_words[w] = sys_read32((mem_addr_t)(line_addr + (w * 4U)));
                shell_fprintf(sh, SHELL_NORMAL, " %08x", line_words[w]);
            } else {
                shell_fprintf(sh, SHELL_NORMAL, "         ");
            }
        }

        /* ASCII 表示部 (リトルエンディアン順で各バイトを表示) */
        shell_fprintf(sh, SHELL_NORMAL, "  |");
        for (uint32_t w = 0; w < n; w++) {
            for (uint32_t b = 0; b < 4U; b++) {
                uint8_t ch = (uint8_t)((line_words[w] >> (b * 8U)) & 0xFFU);
                shell_fprintf(sh, SHELL_NORMAL, "%c", isprint(ch) ? (char)ch : '.');
            }
        }
        shell_fprintf(sh, SHELL_NORMAL, "|\n");
    }

    return 0;
}

/* ----------------------------------------------------------------------------
 * mw <addr> <val>
 *   指定物理アドレスへ 32-bit 値を直接書き込む (MMIO LED 制御体験用)。
 *   例: mw 0x40001000 0x00000001  (Tang Primer 20K LED0 点灯)
 * ---------------------------------------------------------------------------- */
static int cmd_mw(const struct shell *sh, size_t argc, char **argv)
{
    uint32_t addr = 0;
    uint32_t val = 0;

    if (argc != 3) {
        shell_error(sh, "Usage: mw <hex_addr> <hex_val32>");
        return -EINVAL;
    }

    if (parse_hex_u32(argv[1], &addr) != 0) {
        shell_error(sh, "Invalid hex address: %s", argv[1]);
        return -EINVAL;
    }

    if (parse_hex_u32(argv[2], &val) != 0) {
        shell_error(sh, "Invalid hex value: %s", argv[2]);
        return -EINVAL;
    }

    /* RISC-V 32-bit 非アラインメントアクセス例外 (Trap) を防ぐ 4 バイト境界チェック */
    if ((addr & 0x3U) != 0U) {
        shell_error(sh, "Error: Address 0x%08x is not 4-byte aligned (RISC-V misaligned access trap).", addr);
        return -EINVAL;
    }

    /*
     * 物理アドレスへの 32-bit MMIO ライト:
     *   *(volatile uint32_t *)addr = val; と等価。
     *   volatile 相当の sys_write32() により、コンパイラの最適化による書き込み削除を防ぐ。
     */
    sys_write32(val, (mem_addr_t)addr);

    shell_print(sh, "Wrote 0x%08x -> [0x%08x]", val, addr);
    return 0;
}

SHELL_CMD_REGISTER(md, NULL, "Memory dump: md <hex_addr> [bytes]", cmd_md);
SHELL_CMD_REGISTER(mw, NULL, "Memory write (32-bit): mw <hex_addr> <hex_val>", cmd_mw);

#endif /* CONFIG_SHELL */
