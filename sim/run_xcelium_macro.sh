#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
module load xcelium/25.03.001
MODE="${1:-batch}"
if [ "$MODE" = "view" ]; then
    simvision waves.shm &
    exit 0
fi
GUI_ARGS=""
if [ "$MODE" = "gui" ]; then
    GUI_ARGS="-linedebug -gui"
fi

XRUN_OPTS="\
    -64bit -clean \
    -access +rwc \
    -define CADENCE \
    -define USE_SRAM_MACRO \
    -timescale 1ns/1ps \
    -top tb_mips32_soc \
    -f filelist_macro.f \
    -l xrun_macro.log"

echo "=== Launching Cadence Xcelium WITH SRAM MACROS (mode=$MODE) ==="
xrun $XRUN_OPTS $GUI_ARGS
