# ビルド・ビットストリーム書き込み手順書

**Tang Primer 20K Dock (`GW2A-LV18PG256C8/I7`) × VexRiscv × Zephyr RTOS** 環境のビルドから実機書き込み・シリアル動作確認までをまとめた手順書です（Ubuntu 24.04 LTS / WSL2 実機検証済み）。

---

## 0. 環境変数の準備

`~/.bashrc` に以下が設定されている前提です：

```bash
export GOWIN_HOME="$HOME/opt/gowin"
export PATH="$GOWIN_HOME/IDE/bin:$GOWIN_HOME/Programmer/bin:$HOME/opt/sbt/bin:$PATH"
alias zephyr-env='source ~/zephyrproject/.venv/bin/activate && source ~/zephyrproject/zephyr/zephyr-env.sh'
```

作業開始時に Zephyr 環境を有効化します：
```bash
zephyr-env
```

---

## 1. VexRiscv CPU IP (`hw/ip/VexRiscv.v`) の生成（初回のみ）

すでに `hw/ip/VexRiscv.v` が配置されている場合はスキップできます。再生成する場合は以下を実行します：

```bash
git clone --depth 1 https://github.com/SpinalHDL/VexRiscv.git /tmp/VexRiscv
cp hw/ip/GenGowinZephyr.scala /tmp/VexRiscv/src/main/scala/vexriscv/demo/
cd /tmp/VexRiscv
sbt "runMain vexriscv.demo.GenGowinZephyr"

# 生成された Verilog とレジスタファイル初期値をリポジトリへコピー
cp /tmp/VexRiscv/VexRiscv.v ~/fp_rv_zp/hw/ip/VexRiscv.v
cp /tmp/VexRiscv/VexRiscv.v_toplevel_RegFilePlugin_regFile.bin ~/fp_rv_zp/
```

---

## 2. ソフトウェアのビルド & `firmware.hex` 変換

用途に応じて Step 2 / Step 3 / Step 4 のいずれかをビルドし、リポジトリ直下に **`firmware.hex`**（64 KB = 16,384 words）を配置します。

### Step 4: Zephyr Shell + `md` / `mw`（通常はこちら）
```bash
cd ~/fp_rv_zp/sw/app
west build -p always -b gowin_soc -d build_shell -- \
  -DBOARD_ROOT=$(pwd)/.. \
  -DSOC_ROOT=$(pwd)/..

# zephyr.bin -> リポジトリ直下の firmware.hex へ変換
python3 ../scripts/bin2hex.py \
  --input build_shell/zephyr/zephyr.bin \
  --output ../../firmware.hex \
  --size 65536
```
- 目安サイズ: ROM 約 `34 KB / 64 KB` (52%)、RAM 約 `4.8 KB / 16 KB` (29%)

> **逆アセンブル結果の確認（`md 0x00000000 32` 照合用）**:
> ```bash
> ~/zephyr-sdk-1.0.1/gnu/riscv64-zephyr-elf/bin/riscv64-zephyr-elf-objdump -d \
>   ~/fp_rv_zp/sw/app/build_shell/zephyr/zephyr.elf | head -n 25
> ```

### Step 3: Zephyr 最小構成ブート（Shell なし）
```bash
cd ~/fp_rv_zp/sw/app
west build -p always -b gowin_soc -d build_min -- \
  -DBOARD_ROOT=$(pwd)/.. \
  -DSOC_ROOT=$(pwd)/.. \
  -DCONF_FILE=prj_min.conf

python3 ../scripts/bin2hex.py \
  --input build_min/zephyr/zephyr.bin \
  --output ../../firmware.hex \
  --size 65536
```

### Step 2: ベアメタル UART + LED テスト
```bash
export PATH="$HOME/zephyr-sdk-1.0.1/gnu/riscv64-zephyr-elf/bin:$PATH"
cd ~/fp_rv_zp/sw/baremetal
make clean && make
cp baremetal_test.hex ../../firmware.hex
```

---

## 3. FPGA ビットストリーム（`.fs`）の合成・配置配線

Ubuntu 24.04 で Gowin EDA CLI (`gw_sh`) を実行する際は、`libfreetype` 競合とヘッドレス Qt 回避のため環境変数を付与します。

### Step 2〜4: VexRiscv SoC（`firmware.hex` 組み込み）
```bash
cd ~/fp_rv_zp
QT_QPA_PLATFORM=minimal LD_PRELOAD=/lib/x86_64-linux-gnu/libfreetype.so.6 \
  gw_sh hw/build_soc.tcl
```
- 出力ビットストリーム: **`impl/pnr/gowin_vexriscv_soc.fs`**
- 目安リソース: Logic `16%`、Register `9%`、BSRAM `42/46 (92%)`、DSP `4/24 (17%)`

### Step 1: FPGA 単体 Lチカ（ハードウェア疎通テスト用）
```bash
cd ~/fp_rv_zp
QT_QPA_PLATFORM=minimal LD_PRELOAD=/lib/x86_64-linux-gnu/libfreetype.so.6 \
  gw_sh hw/build_step1.tcl
```
- 出力ビットストリーム: **`impl/pnr/step1_blinky.fs`**

---

## 4. 実機（Tang Primer 20K Dock）への書き込み

### 4.1 WSL2 へ USB をマウント（Windows PowerShell 管理者）
```powershell
usbipd list
# 0403:6010 (FT2232C/D/H) の BUSID を確認してアタッチ
usbipd attach --wsl --busid <BUSID>
```

### 4.2 方法 A: Gowin 公式 `programmer_cli` で書き込む（推奨・SRAM / Flash 両対応）

Linux の `ftdi_sio` が JTAG 側 (`1-1:1.0`) を掴んでいるため、JTAG 側のみ一時的に切り離して実行します（UART 側 `/dev/ttyUSB1` はそのまま残ります）。

```bash
# 1) JTAG 側インターフェースを ftdi_sio から切り離す（USB 接続ごとに 1 回）
echo -n "1-1:1.0" | sudo tee /sys/bus/usb/drivers/ftdi_sio/unbind

# 2-a) SRAM へ書き込み（高速・電源断で消える）
programmer_cli -d GW2A-18C -r 2 \
  --fsFile ~/fp_rv_zp/impl/pnr/gowin_vexriscv_soc.fs

# 2-b) 外部 SPI Flash へ永続書き込み（電源断後も自動起動）
programmer_cli -d GW2A-18C -r 8 \
  --fsFile ~/fp_rv_zp/impl/pnr/gowin_vexriscv_soc.fs
```
- 書き込みが成功して Zephyr が起動すると、ボード上の **`LED0`（1個のみ）が点灯**します。

### 4.3 方法 B: `openFPGALoader` で書き込む（SRAM 専用）
```bash
openFPGALoader -b tangprimer20k ~/fp_rv_zp/impl/pnr/gowin_vexriscv_soc.fs
```
> [!WARNING]
> Ubuntu 24.04 の apt 版 `openFPGALoader` はバージョンが古く、外部 SPI Flash 書き込み（`-f`）で `Jedec ID: ff` / `CRC Error` を起こしてコンフィグ状態がロックすることがあります。**SPI Flash への永続書き込みには必ず方法 A (`programmer_cli -r 8`) または Windows 版 Gowin Programmer を使用してください。**

---

## 5. シリアルコンソール接続 & 動作確認

- **シリアル設定**: `115200 bps / 8bit / パリティなし / ストップビット 1 / フロー制御なし (8N1)`

### Windows TeraTerm で接続する場合（最も安定・おすすめ）
1. Windows PowerShell で USB を Windows 側へ戻す（SRAM の内容は電源が切れなければ保持されます）：
   ```powershell
   usbipd detach --busid <BUSID>
   ```
2. TeraTerm で該当 COM ポートを `115200 bps, 8N1` で開く。
3. `Enter`（または起動バナーから見たい場合はボードの **`KEY0`** ボタン）を押す。

### WSL2 (`picocom`) でそのまま接続する場合
```bash
# programmer_cli 実行直後に文字化けする場合は、先に 1-1:1.1 を再初期化
echo -n "1-1:1.1" | sudo tee /sys/bus/usb/drivers/ftdi_sio/unbind
echo -n "1-1:1.1" | sudo tee /sys/bus/usb/drivers/ftdi_sio/bind

picocom -b 115200 -d 8 -p n -f n /dev/ttyUSB1
# 終了: Ctrl+A -> Ctrl+X
```

### 動作確認コマンド例（`gowin:~$ ` プロンプト上）
```text
help                       # コマンド一覧 (help / md / mw)
md 0x00000000 32           # 命令メモリ先頭 32B をダンプ（objdump -d と照合）
mw 0x40001000 0x0000003f   # オンボード LED 6 個を全点灯
mw 0x40001000 0x00000015   # 1 つ飛ばしで点灯 (0b010101)
mw 0x40001000 0x00000000   # 全消灯
mw 0x40001001 0x01         # 4 バイト非アラインメント保護のエラー確認
```

---

## 6. トラブルシューティング

| 症状 | 原因 | 対処法 |
| :--- | :--- | :--- |
| **`LED1` のみ点灯して起動しない** | 外部 Flash 破損等で `CRC Error` ロック状態 | `programmer_cli -d GW2A-18C -r 10`（Bulk Erase）を実行後、`-r 2` または `-r 8` で再書き込み |
| **`programmer_cli` で `Cable failed to open`** | `ftdi_sio` が `1-1:1.0` を掴んでいる | `echo -n "1-1:1.0" \| sudo tee /sys/bus/usb/drivers/ftdi_sio/unbind` を実行 |
| **`picocom` で文字化けする (`RtCBs...`)** | `programmer_cli` 直後に `ftdi_sio` 分周比がズレた | `1-1:1.1` を `unbind` → `bind` してから `picocom -b 115200 -d 8 -p n -f n /dev/ttyUSB1` |
| **`openFPGALoader` で `mpsse_read` エラー** | `picocom` を開いたまま書き込みを実行した | `picocom` を閉じてから書き込みを実行する |
