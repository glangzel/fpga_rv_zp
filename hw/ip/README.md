# VexRiscv CPU IP 準備 & Gowin EDA ビルド手順

本 SoC では、Zephyr RTOS が標準対応している **VexRiscv**（`RV32IM` + `Zicsr` + M-mode CSR + Wishbone バス）を 1 ファイルの Verilog (`VexRiscv.v`) として `hw/ip/` に配置し、Gowin EDA で合成します。

---

## 1. `VexRiscv.v` の生成手順（SpinalHDL）

ホスト PC（Linux / WSL2 / macOS）で JDK 11+ と `sbt` を使って、本 SoC のポート定義に完全一致する `VexRiscv.v` を生成します。

```bash
git clone https://github.com/SpinalHDL/VexRiscv.git
cd VexRiscv
```

`src/main/scala/vexriscv/demo/GenFull.scala`（または以下の専用ジェネレータ）を用いて、**リセットベクタ `0x0000_0000` / Wishbone 出力 / M-mode CSR 有効** の設定で生成します：

```bash
# Wishbone 版 VexRiscv を生成（例: GenFullNoMmuNoCache ベース、またはカスタム設定）
sbt "runMain vexriscv.demo.GenSmallestNoCsr" # ← ※注意: CSR 無効版は Zephyr 不可！
```

Zephyr 対応の推奨プラグイン構成（`hw/ip/GenGowinZephyr.scala` として `VexRiscv/src/main/scala/vexriscv/demo/` にコピーして実行）：

- `IBusSimplePlugin(resetVector = 0x00000000L, ...)` → `.toWishbone()`
- `DBusSimplePlugin(...)` → `.toWishbone()`
- `CsrPlugin(CsrPluginConfig.small(mtvecInit = 0x00000000L))`（`mstatus`, `mtvec`, `mepc`, `mcause`, `mie`, `mip`, `mscratch`, `mret` 有効）
- `MulPlugin` / `DivPlugin`（RV32IM 対応、GW2A-18 の DSP を活用可能）

生成された `VexRiscv.v` を **`hw/ip/VexRiscv.v`** にコピーしてください。

> **ヒント**: `hw/ip/GenGowinZephyr.scala` を本ディレクトリに同梱してあります。これを `VexRiscv/src/main/scala/vexriscv/demo/` にコピーして以下を実行するだけで、ポート名が `soc_top.v` と 100% 一致する `VexRiscv.v` が生成されます。
> ```bash
> cp hw/ip/GenGowinZephyr.scala VexRiscv/src/main/scala/vexriscv/demo/
> cd VexRiscv && sbt "runMain vexriscv.demo.GenGowinZephyr"
> cp VexRiscv.v ../hw/ip/VexRiscv.v
> ```

---

## 2. Gowin EDA プロジェクト設定（Tang Primer 20K Dock）

1. **New Project** → FPGA Design Project を作成
2. **Device 選択**:
   - Series: `GW2A`
   - Device: `GW2A-18` (または `GW2A-18C` — お手元のチップ刻印を確認)
   - Package: `PBGA256`
   - Speed: `C8/I7`
   - Part Number: `GW2A-LV18PG256C8/I7`
3. **ソースファイルの追加**:
   - **Step 1（FPGA 単体 Lチカ）時**:
     - `hw/rtl/step1_blinky.v`（Top Module: `step1_blinky`）
     - `hw/constraints/tang_primer_20k.cst`
     - `hw/constraints/tang_primer_20k.sdc`
   - **Step 2〜4（VexRiscv SoC）時**:
     - `hw/rtl/soc_top.v`（Top Module: `soc_top`）
     - `hw/rtl/wb_ram.v`
     - `hw/rtl/wb_uart_ns16550.v`
     - `hw/rtl/wb_gpio.v`
     - `hw/rtl/wb_clint.v`
     - `hw/ip/VexRiscv.v`
     - `hw/constraints/tang_primer_20k.cst`
     - `hw/constraints/tang_primer_20k.sdc`
4. **ファームウェア初期化ファイル (`firmware.hex`) の配置**:
   - `sw/scripts/bin2hex.py` で生成した `firmware.hex` を Gowin プロジェクトの合成ディレクトリ（または `soc_top.v` の `ROM_INIT` パラメータのパス）に配置する。
5. **Synthesize → Place & Route → Gowin Programmer で書き込み**。
