#!/usr/bin/env python3
"""Write a hex_parser text image of a little-endian RAM binary.

Digits are the file bytes in order. The hardware swaps each 32-bit group
into a little-endian word. The tail is padded with zeros to a multiple of 4.
"""

import pathlib
import sys


def main() -> None:
    src = pathlib.Path(sys.argv[1])
    dst = pathlib.Path(sys.argv[2])
    data = src.read_bytes()
    if len(data) % 4:
        data += bytes(4 - (len(data) % 4))
    text = data.hex()
    lines = [text[i:i + 64] for i in range(0, len(text), 64)]
    dst.write_text(("\n".join(lines) + "\n") if lines else "")
    print(f"{dst}  {len(data)} bytes")


if __name__ == "__main__":
    main()
