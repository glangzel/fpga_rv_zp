# Hardware (FPGA / RTL) Context

このディレクトリでは、Gowin EDA向けのRTL設計、RISC-VコアIPの統合、およびピン制約の管理を行う。

## 設計ルール・コーディング規約
1. **言語仕様**: Verilog-2001 または SystemVerilog（Gowin Synthesisが確実に通る構文に限定すること）。
2. **仕様の参照**: アドレスデコード、クロック周波数、レジスタマップは必ず `../docs/memory_map.md` に準拠すること。
3. **シンプルさの優先**:
   - バス構成（Wishbone / AHB-Lite / AXI4-Lite / PicoRV32 Native Interface）は、選定したRISC-V IPに最も素直に繋がる最小構成とすること。
   - GPIOペリフェラルは、TeraTermの `mw` コマンドから1回の32bitライトでLEDが変化することが直感的にわかるよう、極力シンプルなMMIOレジスタ構成にすること。
4. **ボード固有の物理仕様への配慮**:
   - Gowin Tang Nanoシリーズ等はオンボードLEDが **Active-Low（0で点灯、1で消灯）** であることが多い。回路側で反転させるか、そのままレジスタ値として見せるかを明記すること。
   - リセットボタンの極性およびチャタリング/非同期リセット同期化に配慮すること。

## 成果物と確認事項
- Gowin EDAのGUI操作が必要な手順（IP Core Generatorの設定値など）は、パラメータ一覧を箇条書きで明確に指示すること。
- ピン制約ファイル（`.cst`）を作成する際は、必ず対象ボードの公式回路図ピン番号とI/O規格（`IO_TYPE=LVCMOS33` 等）を明記すること。

