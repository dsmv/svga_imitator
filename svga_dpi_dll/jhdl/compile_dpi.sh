#!/bin/bash
# Shared library of the SVGA DPI functions for JanusHDL (jhdl --sv-lib).
set -euo pipefail
cd "$(dirname "$0")"

g++ -shared -fPIC -std=c++17 -O2 \
    -o svga_dpi.so \
    svga_dpi.cpp \
    ../vivado/shm_buffer.cpp \
    -pthread
