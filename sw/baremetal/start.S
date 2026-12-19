/* ============================================================================
 * Step 2: Bare-metal Startup Code (Reset Vector = 0x0000_0000)
 * ============================================================================ */
    .section .text.init, "ax"
    .global _start

_start:
    /* スタックポインタを SRAM 末尾 (0x2000_4000) へ初期化 */
    la   sp, _stack_top

    /* .bss セクションを 0 クリア */
    la   t0, _bss_start
    la   t1, _bss_end
1:
    bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:
    /* C の main() へジャンプ */
    call main

    /* main() から戻った場合は無限ループ */
3:
    j    3b
