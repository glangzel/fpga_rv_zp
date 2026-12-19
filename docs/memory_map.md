# SoC Memory Map & Register Specification

> **Single Source of Truth**: HW (`hw/`) と SW (`sw/`) は本仕様書のアドレス・サイズ・クロック・レジスタ定義に厳密に従うこと。

---

## 1. ターゲットハードウェア仕様

| 項目 | 仕様 | 備考 |
| :--- | :--- | :--- |
| **FPGA Board** | Sipeed Tang Primer 20K **Dock** | Core Board + Dock 拡張ボード |
| **FPGA Device** | Gowin `GW2A-LV18PG256C8/I7` | Arora ファミリ / 20,736 LUT4 |
| **On-chip BSRAM** | 46 × 18 Kbit = 828 Kbit（バイト換算 最大 **92 KB**） | ROM + SRAM 合計は **80 KB**（40 BSRAM） |
| **CPU Core IP** | **VexRiscv** (`RV32IM` + `Zicsr` + M-mode CSR) | 標準 RISC-V 特権仕様準拠（Zephyr ネイティブ対応） |
| **Bus Architecture** | 32-bit Wishbone (Simple Single-Master) | VexRiscv iBus / dBus を調停して接続 |
| **System Clock (`clk_sys`)** | **27,000,000 Hz** (27 MHz) | オンボード水晶発振器（Pin `H11`） |
| **UART Baudrate** | **115200 bps** (8N1) | Dock オンボード BL702 USB-UART ブリッジ経由 |

### BSRAM リソース配分（GW2A-18: 全 46 ブロック）

| メモリ領域 | サイズ | 消費 BSRAM | 用途 |
| :--- | :--- | :--- | :--- |
| **ROM** (Instruction / RO Memory) | **64 KB** (`0x10000`) | 32 ブロック | 命令・定数格納（`.text`, `.rodata`、`md` 逆アセンブル確認対象） |
| **SRAM** (Main Data RAM) | **16 KB** (`0x04000`) | 8 ブロック | データ・スタック・ヒープ（`.data`, `.bss`, stack） |
| **合計** | **80 KB** | **40 / 46 ブロック** | 残り 6 ブロックは予備（余裕あり） |

---

## 2. アドレスマップ

上位アドレス `addr[31:28]` と `addr[19:12]` によるシンプルなデコード構成。

| Region | Start Address | End Address | Size | Access | Zephyr Compatible / 用途 |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **ROM (BSRAM)** | `0x0000_0000` | `0x0000_FFFF` | 64 KB | R/X | Reset Vector: `0x0000_0000` (`md` ダンプ対象) |
| **SRAM (BSRAM)** | `0x2000_0000` | `0x2000_3FFF` | 16 KB | R/W | `mmio-sram` / Zephyr RAM |
| **UART0 (NS16550互換)** | `0x4000_0000` | `0x4000_0FFF` | 4 KB | R/W | `ns16550` (`reg-shift = <2>`, `reg-io-width = <1>`) |
| **GPIO0 (LED / KEY)** | `0x4000_1000` | `0x4000_1FFF` | 4 KB | R/W | LED 制御用 MMIO レジスタ (`mw` 操作対象) |
| **CLINT (Machine Timer)** | `0x4001_0000` | `0x4001_FFFF` | 64 KB | R/W | `riscv,machine-timer` (SiFive CLINT 互換オフセット) |

---

## 3. ペリフェラルレジスタ仕様

### 3.1 UART0 — NS16550 互換ミニマル UART (Base: `0x4000_0000`)

Zephyr 標準の `ns16550` ドライバをそのまま利用できるよう、32-bit 境界配置（`reg-shift = <2>`）の NS16550 互換レジスタを採用する。
ボーレートはハードウェア既定値で **115200 bps**（`27,000,000 / 115200 ≒ 234` クロック/bit）に固定初期化されており、DLAB による分周比書き込みも受理する（ポーリング動作対応）。

| Offset | Register | Access | Bit 定義・説明 |
| :--- | :--- | :--- | :--- |
| `0x00` | `RBR` / `THR` (`DLL`) | R / W | Read: 受信データ `[7:0]`（読み出しで `LSR.DR` クリア）<br>Write: 送信データ `[7:0]`（書き込みで送信開始）<br>※`LCR[7]=1` (DLAB) 時は分周比下位バイト `DLL` |
| `0x04` | `IER` (`DLM`) | R / W | 割り込み許可レジスタ（`[0]`: RX 割り込み許可）。`LCR[7]=1` 時は `DLM` |
| `0x08` | `IIR` / `FCR` | R / W | Read (`IIR`): 割り込み識別（`0x01`: 割り込みなし / `0x04`: RX データあり）<br>Write (`FCR`): FIFO 制御（互換ダミー受理） |
| `0x0C` | `LCR` | R / W | ライン制御（`[7]`: DLAB ビット） |
| `0x10` | `MCR` | R / W | モデム制御（互換レジスタ） |
| `0x14` | `LSR` | RO | ラインステータス：<br>`[0]` **DR** (`1`: 受信データあり)<br>`[5]` **THRE** (`1`: 送信バッファ空き)<br>`[6]` **TEMT** (`1`: 送信完了・アイドル) |
| `0x18` | `MSR` | RO | モデムステータス（固定 `0x00`） |
| `0x1C` | `SCR` | R / W | スクラッチパッドレジスタ |

### 3.2 GPIO0 — LED / ボタン制御レジスタ (Base: `0x4000_1000`)

TeraTerm から `mw` コマンド 1 発で LED を直感的に操作できる最小 MMIO 構成。

| Offset | Register | Access | Reset | Bit 定義・説明 |
| :--- | :--- | :--- | :--- | :--- |
| `0x00` | `DATA_OUT` | R/W | `0x0000_0000` | `[5:0]` オンボード LED0〜LED5 出力制御（`1`: 点灯 / `0`: 消灯） |
| `0x04` | `DIR` | R/W | `0x0000_003F` | `[5:0]` 方向設定（`1`: 出力、リセット直後から LED 出力有効） |
| `0x08` | `DATA_IN` | RO | `0x0000_0000` | `[0]` ユーザーボタン `KEY0` 入力状態（`1`: 押下 / `0`: 非押下） |

#### LED の論理極性（Active-Low 対策）
Tang Primer 20K Dock のオンボード LED（6個）は **Active-Low（FPGA ピン `0` で点灯、`1` で消灯）** である。
ハンズオンでの直感的な MMIO 体験のため、**RTL 側で極性を反転**して出力する：
- `assign led_n = ~(data_out[5:0] & dir[5:0]);`
- これにより、リセット直後から追加設定なしで以下が可能：
  - `mw 0x40001000 0x00000001` → **LED0 点灯**
  - `mw 0x40001000 0x0000003f` → **全 6 個の LED 点灯**
  - `mw 0x40001000 0x00000000` → **全消灯**

### 3.3 CLINT — RISC-V Machine Timer (Base: `0x4001_0000`)

Zephyr 標準の `riscv,machine-timer`（SiFive CLINT 互換）に準拠した 64-bit タイマ。
`mtime` は `clk_sys` (27 MHz) で毎クロックインクリメントされ、`mtime >= mtimecmp` のときに VexRiscv の `timerInterrupt`（Machine Timer Interrupt: `mcause = 7`）をアサートする。

| Offset | Register | Access | Reset | 説明 |
| :--- | :--- | :--- | :--- | :--- |
| `0x0000` | `MSIP` | R/W | `0x0000_0000` | `[0]` Machine Software Interrupt Pending |
| `0x4000` | `MTIMECMP_LO` | R/W | `0xFFFF_FFFF` | `mtimecmp[31:0]` |
| `0x4004` | `MTIMECMP_HI` | R/W | `0xFFFF_FFFF` | `mtimecmp[63:32]` |
| `0xBFF8` | `MTIME_LO` | R/W | `0x0000_0000` | `mtime[31:0]` (27 MHz フリーランカウンタ下位) |
| `0xBFFC` | `MTIME_HI` | R/W | `0x0000_0000` | `mtime[63:32]` (27 MHz フリーランカウンタ上位) |

---

## 4. 割り込み（IRQ）仕様

RISC-V 標準 M-mode 割り込み（`mie` / `mip` / `mcause`）を使用。

| Interrupt Cause | 名称 | 接続先 |
| :--- | :--- | :--- |
| `3` (MSI) | Machine Software Interrupt | `CLINT.MSIP[0]` |
| `7` (MTI) | Machine Timer Interrupt | `CLINT` (`mtime >= mtimecmp`) |
| `11` (MEI) | Machine External Interrupt | `UART0` RX 割り込み（ポーリング運用時はマスク可） |

---

## 5. 物理ピン配置（Tang Primer 20K Dock）

`hw/constraints/tang_primer_20k.cst` の正となる公式回路図ピン定義（全ピン `IO_TYPE=LVCMOS33`）。

| 信号名 | FPGA ピン | 方向 | 備考 |
| :--- | :--- | :--- | :--- |
| `sys_clk` | `H11` | IN | 27 MHz オンボードクリスタル |
| `sys_rst_n` | `T10` | IN | オンボードボタン `KEY0`（押下で Low、Active-Low） |
| `uart_tx` | `M11` | OUT | BL702 USB-UART 接続（FPGA → PC） |
| `uart_rx` | `T13` | IN | BL702 USB-UART 接続（PC → FPGA） |
| `led_n[0]` | `C13` | OUT | オンボード LED0（Active-Low） |
| `led_n[1]` | `A13` | OUT | オンボード LED1（Active-Low） |
| `led_n[2]` | `N16` | OUT | オンボード LED2（Active-Low） |
| `led_n[3]` | `N14` | OUT | オンボード LED3（Active-Low） |
| `led_n[4]` | `L14` | OUT | オンボード LED4（Active-Low） |
| `led_n[5]` | `L16` | OUT | オンボード LED5（Active-Low） |
