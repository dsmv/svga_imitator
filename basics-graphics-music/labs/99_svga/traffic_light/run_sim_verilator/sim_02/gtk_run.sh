#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
gtkwave dump.vcd
