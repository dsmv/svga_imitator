#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../env.sh
#../../../../../../svga_dpi_dll/jhdl/compile_dpi.sh
jhdl run tb.jhdlproj --analyze-only --cache sim.jcache
