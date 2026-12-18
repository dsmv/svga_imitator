#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../env.sh
exec jhdlw --jhdl run tb.jhdlproj +test_id=0
