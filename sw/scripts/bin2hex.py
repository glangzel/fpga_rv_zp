#!/usr/bin/env python3
"""
Convert a flat binary image (zephyr.bin / baremetal_test.bin) into:
  - Verilog $readmemh 32-bit word hex file (firmware.hex) for hw/rtl/wb_ram.v
  - Gowin BSRAM initialization file (.mi) when --format mi is specified

Source of Truth: docs/memory_map.md (ROM size = 64 KB = 16384 x 32-bit words)
"""

import argparse
import struct
import sys
from pathlib import Path


def convert_bin(input_path: Path, output_path: Path, rom_size: int, fmt: str) -> None:
    data = input_path.read_bytes()
    if len(data) > rom_size:
        raise ValueError(
            f"Input binary ({len(data)} bytes) exceeds ROM size ({rom_size} bytes)!"
        )

    # Pad to 4-byte boundary (and optionally full ROM size for Gowin .mi)
    pad_len = (4 - (len(data) % 4)) % 4
    data_padded = data + (b"\x00" * pad_len)

    total_words = rom_size // 4
    words = []
    for offset in range(0, len(data_padded), 4):
        (word,) = struct.unpack_from("<I", data_padded, offset)
        words.append(word)

    # Pad remaining ROM words with 0x00000000 so $readmemh / Gowin .mi initializes cleanly
    if len(words) < total_words:
        words.extend([0] * (total_words - len(words)))

    output_path.parent.mkdir(parents=True, exist_ok=True)
    with output_path.open("w", encoding="ascii", newline="\n") as f:
        if fmt == "mi":
            f.write("#File_format=Hex\n")
            f.write(f"#Address_depth={total_words}\n")
            f.write("#Data_width=32\n")
        for w in words:
            f.write(f"{w:08x}\n")

    print(
        f"[bin2hex] {input_path} ({len(data)} B) -> {output_path} "
        f"({total_words} words, format={fmt})"
    )


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Convert RISC-V binary to Verilog .hex or Gowin .mi"
    )
    parser.add_argument("--input", "-i", required=True, type=Path, help="Input .bin file")
    parser.add_argument("--output", "-o", required=True, type=Path, help="Output .hex / .mi file")
    parser.add_argument(
        "--size",
        type=int,
        default=65536,
        help="Target ROM size in bytes (default: 65536 = 64 KB)",
    )
    parser.add_argument(
        "--format",
        choices=["hex", "mi"],
        default="hex",
        help="Output format: 'hex' for Verilog $readmemh, 'mi' for Gowin BSRAM IP",
    )
    args = parser.parse_args()

    try:
        convert_bin(args.input, args.output, args.size, args.format)
    except Exception as exc:
        print(f"[bin2hex] Error: {exc}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
