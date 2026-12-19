# Project Context: Gowin FPGA × RISC-V × Zephyr 低レイヤハンズオン

## 1. プロジェクトの目的とゴール
1万円前後のGowin FPGAボード上にオープンなRISC-VコアIP（システム構成）を構築し、その上でモダンRTOS「Zephyr」を動作させるハンズオン教材の開発。
最終ゴールは以下の通り：
1. UART経由（TeraTerm）でZephyr Shellコンソールを操作できること。
2. カスタムコマンド `md` (Memory Dump) と `mw` (Memory Write) を実装すること。
3. TeraTermから `mw` でGPIOレジスタを直接叩いてLEDを制御（MMIO体験）し、`md` で命令メモリ領域の逆アセンブル結果との一致を確認できること。

ディレクトリ構成は以下:
```
gowin-riscv-zephyr-handson/
├── GEMINI.md                     # 【1】プロジェクト全体統括・境界整合性ルール
├── docs/
│   └── memory_map.md             # 【2】HW/SW共通のメモリマップ・レジスタ仕様書
├── hw/                           # FPGA / RTL 開発ディレクトリ
│   ├── GEMINI.md                 # 【3】Gowin FPGA & RISC-V SoC 構築ルール
│   ├── rtl/                      # Topモジュール、簡易GPIO/UARTラッパー等
│   ├── ip/                       # Gowin RISC-V Core IP 生成ファイル群
│   └── constraints/              # ピン制約 (.cst) / タイミング制約 (.sdc)
└── sw/                           # Zephyr RTOS 開発ディレクトリ
    ├── GEMINI.md                 # 【4】Zephyr ポーティング & Shell実装ルール
    ├── boards/                   # カスタムボード定義 (DeviceTree, Kconfig)
    │   └── riscv/
    │       └── gowin_soc/
    └── app/                      # コンソール＆メモリ操作アプリ本体
        ├── CMakeLists.txt
        ├── prj.conf
        └── src/
            ├── main.c
            └── cmd_mem.c         # md / mw コマンド実装
```

## 2. ターゲット環境（未確定箇所は作業開始時にユーザーへ確認すること）
- **FPGA Board**: Gowin Tang Nano シリーズ想定（例: Tang Nano 9K / 20K 等）
- **CPU Core**: RISC-V 32bit (RV32I / RV32IMAC 等、Gowin PicoRV32 IP または VexRiscv / AE250 等)
- **RTOS**: Zephyr RTOS (最新LTSまたは安定版)
- **Host Serial**: UART (115200bps, 8N1)

## 3. 最重要ルール：HW/SW間の境界整合性（Single Source of Truth）
- メモリマップ、ベースアドレス、割り込み番号（IRQ）、クロック周波数、UARTボーレート、レジスタビット定義は、必ず **`docs/memory_map.md`** を正とすること。
- `hw/` 側のRTLアドレスデコーダを変更した場合は、必ず `docs/memory_map.md` と `sw/` 側のDeviceTree (`.dts`) の両方を同期して更新すること。

## 4. エージェントの振る舞い指針
- **スモールステップの徹底**: いきなり全機能を結合せず、「①FPGA単体Lチカ → ②RISC-VベアメタルUART出力 → ③Zephyr最小構成ブート → ④Zephyr Shell + `md`/`mw` 実装」の順で段階的に検証可能なコードと手順を提示すること。
- **リソース制約の意識**: 小規模FPGAのSRAM/BSRAM容量（数十KB〜数百KB程度）に収まるよう、ハードウェア回路規模およびZephyrのROM/RAMフットプリントを極力小さく保つこと。
- **ハンズオン記事向けの明快さ**: アドベントカレンダー読者（ソフトウェア寄りのエンジニア）が読んで理解しやすいよう、マジックナンバーを避け、レジスタ操作やアドレス計算には意図が伝わるコメントを添えること。

