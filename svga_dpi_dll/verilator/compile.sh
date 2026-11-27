#!/bin/bash
# Сборка модели Verilator в текущем каталоге.
# Ожидает systemverilog.f и каталог include на четыре уровня выше
# (labs/<группа>/<пример>/run_sim_verilator/sim_01).

set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
top=tb
files=systemverilog.f
inc=../../../../common

while [ $# -gt 0 ]; do
    case "$1" in
        --top)
            top=$2
            shift 2
            ;;
        -f)
            files=$2
            shift 2
            ;;
        -I)
            inc=$2
            shift 2
            ;;
        *)
            echo "unknown arg: $1" >&2
            exit 2
            ;;
    esac
done

verilator \
    --binary \
    --timing \
    --trace \
    --timescale 1ns/1ps \
    --top-module "$top" \
    -Wno-fatal \
    -j 0 \
    -f "$files" \
    -I"$inc" \
    "$here/svga_dpi.cpp" \
    "$here/../vivado/shm_buffer.cpp" \
    -LDFLAGS "-pthread"
