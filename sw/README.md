# Software Build & Verification Guide (Step 2〜4)

すべてのアドレス・クロック設定は [`../docs/memory_map.md`](../docs/memory_map.md) に準拠しています。

---

## Step 2: ベアメタル UART + LED テスト

```bash
cd sw/baremetal
make
# 生成された baremetal_test.hex を Gowin EDA プロジェクトの firmware.hex として配置して合成
```

TeraTerm（`115200 bps, 8N1`）で起動メッセージが表示され、キー入力ごとにエコーバックと LED シフトが動けば、CPU・ROM/SRAM・UART0・GPIO0 のハードウェア疎通完了です。

---

## Step 3: Zephyr 最小構成ブート（Shell なし）

Zephyr ワークスペース環境（`ZEPHYR_BASE` および Zephyr SDK が設定済み）で以下を実行します：

```bash
cd sw/app
west build -p always -b gowin_soc -- \
    -DBOARD_ROOT=$(pwd)/.. \
    -DSOC_ROOT=$(pwd)/.. \
    -DCONF_FILE=prj_min.conf

# Verilog $readmemh 用 firmware.hex を生成（Gowin .mi が必要な場合は --format mi）
python3 ../scripts/bin2hex.py \
    --input build/zephyr/zephyr.bin \
    --output build/zephyr/firmware.hex \
    --size 65536
```

---

## Step 4: Zephyr Shell + `md` / `mw` ハンズオン

```bash
cd sw/app
west build -p always -b gowin_soc -- \
    -DBOARD_ROOT=$(pwd)/.. \
    -DSOC_ROOT=$(pwd)/..

# ファームウェア HEX 生成
python3 ../scripts/bin2hex.py \
    --input build/zephyr/zephyr.bin \
    --output build/zephyr/firmware.hex \
    --size 65536

# 逆アセンブル結果の保存（md コマンドとの照合用）
riscv64-zephyr-elf-objdump -d build/zephyr/zephyr.elf | head -n 40
```

### TeraTerm での体験手順（115200 bps, 8N1）

1. **MMIO による LED 制御 (`mw`)**:
   ```text
   gowin:~$ mw 0x40001000 0x00000001   # LED0 点灯
   gowin:~$ mw 0x40001000 0x0000003f   # 全 6 個の LED 点灯
   gowin:~$ mw 0x40001000 0x00000000   # 全消灯
   ```
2. **命令メモリのダンプと逆アセンブル照合 (`md`)**:
   ```text
   gowin:~$ md 0x00000000 32
   ```
   表示された 32-bit ワード列（例: `0x00000000: ...`）が `riscv64-zephyr-elf-objdump -d build/zephyr/zephyr.elf` の先頭機械語と完全一致することを確認できます。
3. **非アラインメントチェックの確認**:
   ```text
   gowin:~$ mw 0x40001001 0x01
   # -> Error: Address 0x40001001 is not 4-byte aligned (RISC-V misaligned access trap).
   ```
