# Gowin FPGA × RISC-V × Zephyr RTOS 低レイヤハンズオン

1万円前後の FPGA ボード **Sipeed Tang Primer 20K Dock (`GW2A-LV18PG256C8/I7`)** 上にオープンソース RISC-V CPU コア（**VexRiscv**）と最小 SoC を構築し、その上でモダン RTOS **Zephyr RTOS** の Shell コンソールを動かすためのハンズオン教材リポジトリです。

---

## このハンズオンで体験できること

1. **FPGA 上に自作 RISC-V SoC を構築**: Wishbone バス・BSRAM（ROM/SRAM）・NS16550 互換 UART・MMIO GPIO・CLINT タイマを Verilog-2001 でゼロから統合
2. **Zephyr RTOS のカスタムボードポーティング**: DeviceTree (`.dts`)・Kconfig・省メモリ構成で **ROM 34 KB / RAM 4.8 KB** に収めて起動
3. **シリアルコンソール (`md` / `mw`) でハードウェアを直接触る**:
   - `mw 0x40001000 0x0000003f` でオンボード LED を直接点灯（**MMIO 体験**）
   - `md 0x00000000 32` で命令メモリをダンプし、`objdump -d` の逆アセンブル結果との **1 対 1 一致** を確認

---

## ビルド済み生成物からすぐ試す（GitHub Releases）

Gowin EDA や Zephyr のビルド環境を構築せずに実機で動かせるよう、ビルド済みの FPGA ビットストリーム（`.fs`）および OS イメージ（`.elf` / `.bin` / `.hex`）を [**GitHub Releases**](https://github.com/glangzel/fpga_rv_zp/releases) で直接配布しています。

### 配布ファイル一覧

| ファイル名 | 用途 |
| :--- | :--- |
| **`gowin_vexriscv_soc.fs`** | **【メイン】** VexRiscv SoC + Zephyr Shell (`md` / `mw`) 組み込み済み FPGA ビットストリーム |
| **`zephyr_shell.elf`** | Zephyr Shell ELF イメージ（`objdump -d` で `md 0x00000000 32` と照合する用） |
| **`zephyr_shell.bin`** / **`firmware.hex`** | Zephyr Shell フラットバイナリ / ROM 初期化用 32-bit HEX |
| **`step1_blinky.fs`** | Step 1: FPGA 単体 Lチカ疎通テスト用ビットストリーム |
| **`zephyr_min.elf`** / **`zephyr_min.bin`** | Step 3: Zephyr 最小構成（Shell なし）イメージ |
| **`baremetal_test.elf`** / **`baremetal_test.hex`** | Step 2: ベアメタル UART + LED 疎通テスト用イメージ |

### 最短クイックスタート

1. [Releases](https://github.com/glangzel/fpga_rv_zp/releases) から `gowin_vexriscv_soc.fs` をダウンロードします。
2. Tang Primer 20K Dock へ書き込みます（詳細は [`docs/build_and_flash.md`](docs/build_and_flash.md) を参照）：
   ```bash
   # SRAM へ書き込み（openFPGALoader）
   openFPGALoader -b tangprimer20k gowin_vexriscv_soc.fs

   # 外部 SPI Flash へ永続書き込み（Gowin programmer_cli 推奨）
   programmer_cli -d GW2A-18C -r 8 --fsFile gowin_vexriscv_soc.fs
   ```
3. ボード上の **`LED0`（1 個のみ）が点灯**したら、シリアル端末（TeraTerm または `picocom -b 115200 /dev/ttyUSB1`、`115200 bps / 8N1`）を開いて `KEY0`（リセット）を押します。
4. `gowin:~$` プロンプト上で `mw 0x40001000 0x0000003f`（LED 全点灯）や `md 0x00000000 32`（ROM 逆アセンブル照合）を体験できます（詳細は [`docs/usage.md`](docs/usage.md)）。

---

## ドキュメント一覧

- [`docs/memory_map.md`](docs/memory_map.md) — HW/SW 共通のメモリマップ・レジスタ定義・ピン配置（Single Source of Truth）
- [`docs/build_and_flash.md`](docs/build_and_flash.md) — ソースからのビルド手順・書き込み（`programmer_cli` / `openFPGALoader`）・トラブルシューティング
- [`docs/usage.md`](docs/usage.md) — 起動シーケンス・シリアルコンソール操作ガイド・MMIO / 逆アセンブル照合の体験メニュー

---

## SoC アーキテクチャ

```mermaid
flowchart LR
    CPU["VexRiscv CPU<br/>(RV32IM + Zicsr / M-mode CSR)"]
    ARB["2-to-1 Wishbone Arbiter<br/>(dBus 優先)"]
    ROM["ROM (64 KB BSRAM)<br/>0x0000_0000"]
    SRAM["SRAM (16 KB BSRAM)<br/>0x2000_0000"]
    UART["UART0 (NS16550互換)<br/>0x4000_0000<br/>115200 bps"]
    GPIO["GPIO0 (LED0..5 / KEY0)<br/>0x4000_1000"]
    CLINT["CLINT (Machine Timer)<br/>0x4001_0000"]

    CPU -->|"iBus / dBus"| ARB
    ARB --> ROM
    ARB --> SRAM
    ARB --> UART
    ARB --> GPIO
    ARB --> CLINT
    CLINT -.->|"MTI (IRQ 7)"| CPU
    UART -.->|"MEI (IRQ 11)"| CPU
```

> 詳細なアドレスマップ・レジスタ定義・ピン配置は [`docs/memory_map.md`](docs/memory_map.md)（HW/SW 共通の Single Source of Truth）を参照してください。

### 実機ビルド実績（Tang Primer 20K Dock / `GW2A-18C`）

| 項目 | 実測値 | 上限 / 割合 |
| :--- | :--- | :--- |
| **FPGA Logic (LUT + ALU)** | `3,210` | `20,736` (**16%**) |
| **FPGA Register (FF)** | `1,447` (Latch: `0`) | `16,173` (**9%**) |
| **FPGA BSRAM** | `42` (ROM 32 + SRAM 8 + RegFile 2) | `46` (**92%**) |
| **FPGA DSP** | `4` | `24` (**17%**) |
| **Zephyr Shell ROM (`zephyr.bin`)** | `33,988 B` | `64 KB` (**51.9%**) |
| **Zephyr Shell RAM** | `4,784 B` | `16 KB` (**29.2%**) |

---

## ディレクトリ構成

```text
.
├── docs/
│   ├── memory_map.md              # HW/SW 共通メモリマップ・レジスタ・ピン仕様書
│   ├── build_and_flash.md         # ビルド・ビットストリーム書き込み手順書
│   └── usage.md                   # 起動〜シリアルコンソール操作ガイド
├── hw/
│   ├── rtl/
│   │   ├── step1_blinky.v         # Step 1: FPGA 単体 Lチカ検証用 Top
│   │   ├── soc_top.v              # Step 2~4: VexRiscv SoC Top モジュール
│   │   ├── wb_ram.v               # BSRAM 推論 32-bit Wishbone ROM/SRAM
│   │   ├── wb_uart_ns16550.v      # NS16550 互換ミニマル UART (115200 bps)
│   │   ├── wb_gpio.v              # LED / KEY0 MMIO レジスタ (Active-Low 反転)
│   │   └── wb_clint.v             # SiFive CLINT 互換 Machine Timer
│   ├── ip/
│   │   ├── GenGowinZephyr.scala   # SpinalHDL VexRiscv ジェネレータ設定
│   │   └── README.md              # VexRiscv.v 生成 & Gowin EDA 手順
│   ├── constraints/
│   │   ├── tang_primer_20k.cst    # ピン制約 (Tang Primer 20K Dock)
│   │   └── tang_primer_20k.sdc    # タイミング制約 (27 MHz)
│   ├── build_step1.tcl            # Gowin EDA CLI ビルド (Step 1)
│   └── build_soc.tcl              # Gowin EDA CLI ビルド (Step 2~4)
└── sw/
    ├── baremetal/                 # Step 2: ベアメタル UART + LED 疎通テスト
    ├── boards/riscv/gowin_soc/    # Zephyr カスタムボード定義 (.dts / defconfig)
    ├── soc/riscv/gowin_vexriscv/  # Zephyr カスタム SoC 定義
    ├── app/                       # Step 3~4: Zephyr Shell + md/mw アプリ本体
    │   ├── prj.conf               # Step 4: Shell + md/mw 省メモリ設定
    │   ├── prj_min.conf           # Step 3: 最小構成ブート確認用設定
    │   └── src/
    │       ├── main.c
    │       └── cmd_mem.c          # md / mw コマンド実装
    └── scripts/
        └── bin2hex.py             # .bin -> Verilog .hex / Gowin .mi 変換
```

---

## 動作環境・前提ツール（Ubuntu 24.04 LTS 検証済み）

- **FPGA ボード**: Sipeed Tang Primer 20K Dock (`GW2A-LV18PG256C8/I7`)
- **Gowin EDA**: Education 版 (`gw_sh` / `gw_ide`)
- **書き込みツール**: `openFPGALoader`
- **VexRiscv 生成**: OpenJDK 17 + `sbt`
- **Zephyr ビルド**: Zephyr RTOS (v4.5+ 検証済み) + Zephyr SDK (`riscv64-zephyr-elf`)
- **シリアル端末**: `picocom` または TeraTerm (`115200 bps, 8N1`)

---

## スモールステップ実行手順

### Step 1: FPGA 単体 Lチカ検証
物理ピン（27 MHz クロック・KEY0 リセット・LED0〜5）と書き込みフローを確認します。

```bash
# Gowin EDA CLI で合成・配置配線（Ubuntu 24.04 では libfreetype / QT 指定を推奨）
QT_QPA_PLATFORM=minimal LD_PRELOAD=/lib/x86_64-linux-gnu/libfreetype.so.6 \
  gw_sh hw/build_step1.tcl

# Tang Primer 20K Dock へ書き込み
openFPGALoader -b tangprimer20k impl/pnr/step1_blinky.fs
```

### Step 2: `VexRiscv.v` 生成 & ベアメタル UART 疎通テスト
1. [`hw/ip/README.md`](hw/ip/README.md) に従い `hw/ip/VexRiscv.v` を生成します。
2. ベアメタルファームウェアをビルドして `firmware.hex` を配置します：
   ```bash
   cd sw/baremetal && make
   cp baremetal_test.hex ../../firmware.hex
   cd ../..
   ```
3. `gw_sh hw/build_soc.tcl` で合成 → `openFPGALoader` で書き込み、`picocom -b 115200 /dev/ttyUSB1` でエコーバック＆LED シフトを確認します。

### Step 3: Zephyr 最小構成ブート（Shell なし）
```bash
source ~/zephyrproject/.venv/bin/activate
source ~/zephyrproject/zephyr/zephyr-env.sh

cd sw/app
west build -p always -b gowin_soc -d build_min -- \
  -DBOARD_ROOT=$(pwd)/.. -DSOC_ROOT=$(pwd)/.. -DCONF_FILE=prj_min.conf
```

### Step 4: Zephyr Shell + `md` / `mw` 実機体験
```bash
cd sw/app
west build -p always -b gowin_soc -d build_shell -- \
  -DBOARD_ROOT=$(pwd)/.. -DSOC_ROOT=$(pwd)/..

# zephyr.bin -> firmware.hex (64 KB) 変換
python3 ../scripts/bin2hex.py \
  --input build_shell/zephyr/zephyr.bin \
  --output ../../firmware.hex \
  --size 65536

# FPGA ビットストリーム合成 & 書き込み
cd ../..
QT_QPA_PLATFORM=minimal LD_PRELOAD=/lib/x86_64-linux-gnu/libfreetype.so.6 \
  gw_sh hw/build_soc.tcl
openFPGALoader -b tangprimer20k impl/pnr/gowin_vexriscv_soc.fs
```
*(※電源断後も保持する場合は Gowin 公式 `programmer_cli -d GW2A-18C -r 8 --fsFile impl/pnr/gowin_vexriscv_soc.fs` で外部 SPI Flash へ書き込んでください。詳細は [`docs/build_and_flash.md`](docs/build_and_flash.md) を参照。)*

シリアル端末（`picocom -b 115200 /dev/ttyUSBx` または TeraTerm）で以下を体験できます：

> Linux/Picocom使用の場合は、 `lsusb` 等のコマンドを使用してデバイス名を特定できます。

```text
gowin:~$ help
Available commands:
  help  : Prints the help message.
  md    : Memory dump: md <hex_addr> [bytes]
  mw    : Memory write (32-bit): mw <hex_addr> <hex_val>

gowin:~$ md 0x00000000 32
0x00000000: 00000297 01428293 30529073 0040006f  |......B.s.R0o.@.|
0x00000010: 311030ef fb010113 00512223 00612423  |.0.1....#"Q.#$a.|

gowin:~$ mw 0x40001000 0x0000003f
Wrote 0x0000003f -> [0x40001000]

gowin:~$ mw 0x40001001 0x01
Error: Address 0x40001001 is not 4-byte aligned (RISC-V misaligned access trap).
```

`riscv64-zephyr-elf-objdump -d sw/app/build_shell/zephyr/zephyr.elf` の先頭命令列と `md 0x00000000 32` の出力が完全一致します：
```text
00000000 <__start>:
   0:	00000297          	auipc	t0,0x0
   4:	01428293          	addi	t0,t0,20 # 14 <_isr_wrapper>
   8:	30529073          	csrw	mtvec,t0
   c:	0040006f          	j	10 <__reset>
```

---

## ハマりどころ・設計メモ

- **なぜ Gowin PicoRV32 ではなく VexRiscv か**:
  PicoRV32 は RISC-V 標準の M-mode CSR（`mtvec`, `mstatus`, `mcause` 等）を非実装のため、標準 Zephyr が起動直後の `csrw mtvec` で不正命令トラップを起こします。VexRiscv で `mtvecAccess = CsrAccess.READ_WRITE` + `mscratchGen = true` を有効にすることで、無改造の Zephyr RTOS がそのまま動作します。
- **Tang Primer 20K Dock の LED ピン制約**:
  `LED0 (C13)` と `LED1 (A13)` はそれぞれ `DONE` / `READY` 兼用ピンのため、Gowin EDA で `use_done_as_gpio = 1` および `use_ready_as_gpio = 1` の有効化が必要です（`hw/build_*.tcl` に設定済み）。
- **Ubuntu 24.04 での Gowin EDA CLI 実行**:
  同梱 `libfreetype.so.6` の競合とヘッドレス Qt 対策として `QT_QPA_PLATFORM=minimal LD_PRELOAD=/lib/x86_64-linux-gnu/libfreetype.so.6` を付けて実行します。
