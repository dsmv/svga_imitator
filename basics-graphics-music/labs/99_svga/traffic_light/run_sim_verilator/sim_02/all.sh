#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./compile.sh
: > global.txt
./c_run_0.sh
./c_run_1.sh
cat global.txt
