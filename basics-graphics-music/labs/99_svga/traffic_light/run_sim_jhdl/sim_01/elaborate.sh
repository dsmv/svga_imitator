#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../env.sh
jhdl run tb.jhdlproj --elaborate-only --cache sim.jcache
