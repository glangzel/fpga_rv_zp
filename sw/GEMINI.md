# Software (Zephyr RTOS) Context

このディレクトリでは、FPGA上の自作RISC-V SoC向けのZephyrカスタムボード定義（ポーティング）と、メモリ操作シェルアプリケーションの実装を行う。

## 1. Zephyrポーティング・メモリ節約ルール
- **仕様の参照**: DeviceTree (`.dts`) の `reg` プロパティ、`clock-frequency`、メモリサイズは `../docs/memory_map.md` と完全一致させること。
- **省メモリ構成 (`prj.conf`)**:
  - FPGA内の限られたSRAM/ROMに収めるため、不要なサブシステム（ネットワーク、ロギングの過剰バッファ、マルチスレッドの不要なスタック等）は削ぎ落とすこと。
  - 必須機能は `CONFIG_SERIAL=y`, `CONFIG_CONSOLE=y`, `CONFIG_UART_CONSOLE=y`, `CONFIG_SHELL=y`, `CONFIG_SHELL_BACKEND_SERIAL=y` を軸に最小限でまとめること。
  - UARTドライバは、ハードウェア側のIP（NS16550互換、LiteX UART、Gowin UART、または簡易自作UART）に適合するドライバを選定、もしくは最小限のポーリング対応シリアルドライバを実装すること。

## 2. カスタムShellコマンド（`md` / `mw`）実装仕様
`SHELL_CMD_REGISTER` または `SHELL_STATIC_SUBCMD_SET_CREATE` を用い、`app/src/cmd_mem.c` に以下を実装すること。

### `md <addr> [count]` (Memory Dump)
- **引数**: `<addr>` (16進数文字列、例: `0x00000000`), `[count]` (表示ワード数またはバイト数、省略時はデフォルト64バイト)
- **動作**:
  - 指定アドレスからメモリを読み出し、`アドレス: 16進データ列 | ASCII表示` の形式で整形してシェルに出力する（`shell_fprintf` または `shell_hexdump` を活用）。
  - SoC検証および逆アセンブル結果（`riscv64-zephyr-elf-objdump -d zephyr.elf`）との比較がしやすい表示形式にすること。

### `mw <addr> <val>` (Memory Write)
- **引数**: `<addr>` (16進数アドレス、例: `0x40001000`), `<val>` (16進数32bit値、例: `0x00000001`)
- **動作**:
  - C言語の最適化で消されないよう、必ず **`volatile uint32_t *`** キャスト（またはZephyr標準の `sys_write32(val, addr)`）を用いて物理アドレスへ書き込むこと。
- **安全性・教育配慮**:
  - RISC-Vでは非アラインメントアクセス（4の倍数以外のアドレスへの32bitアクセス）が例外（Trap）を引き起こすため、アドレスの4バイト境界チェックを入れ、不正な場合はエラーメッセージを出して弾くこと（またはその挙動をコメントで解説すること）。

## 3. ビルド・検証サポート
- `west build` コマンドの具体例（`-b` オプションや `-- -DBOARD_ROOT=...` の指定方法）を常に明示すること。
- 生成された `zephyr.bin` / `zephyr.hex` をGowin FPGAのメモリ初期化ファイル（`.mi`）に変換するPythonスクリプト等が必要な場合は、`sw/scripts/` 配下に作成して自動化すること。

