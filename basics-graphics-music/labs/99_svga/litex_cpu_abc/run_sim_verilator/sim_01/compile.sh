#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Identifier ROM of the generated SoC. $readmemh looks in this directory.
for init_file in ../../litex/build/litex_soc_m2/gateware/*.init; do
    if [ -f "$init_file" ]; then
        cp "$init_file" .
    fi
done

exec ../../../../../../svga_dpi_dll/verilator/compile.sh "$@"
