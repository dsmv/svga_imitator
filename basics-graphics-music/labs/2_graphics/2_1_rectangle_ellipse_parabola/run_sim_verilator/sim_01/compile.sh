#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
exec ../../../../../../svga_dpi_dll/verilator/compile.sh "$@"
