#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./obj_dir/Vtb +test_id=0 +dump
