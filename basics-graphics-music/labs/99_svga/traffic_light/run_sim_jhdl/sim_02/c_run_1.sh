#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ../env.sh
jhdl run tb.jhdlproj --cache sim.jcache +test_id=1
