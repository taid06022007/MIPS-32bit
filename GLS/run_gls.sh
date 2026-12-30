#!/usr/bin/env bash
# Script chạy Gate-Level Simulation (GLS) trên Cadence Xcelium 
# Cách dùng (tại thư mục GLS/):
#   ./run_gls.sh             # Chạy Timing GLS có SDF (mặc định) + tạo waves.shm
#   ./run_gls.sh sdf         # Giống trên (Timing GLS có SDF)
#   ./run_gls.sh zerodelay   # Chạy Zero-Delay GLS (bỏ qua SDF/timing check)
#   ./run_gls.sh gui         # Chạy Timing GLS có SDF + mở SimVision GUI
#   ./run_gls.sh view        # Mở lại waves.shm đã chạy trước đó
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

module load xcelium/25.03.001

MODE="${1:-sdf}"

if [ "$MODE" = "view" ]; then
    simvision waves.shm &
    exit 0
fi

MODE_ARGS=""
if [ "$MODE" = "zerodelay" ]; then
    MODE_ARGS="-nospecify -notimingchecks"
else
    # Biên dịch file SDF từ Genus sang .sdf.X trước khi back-annotate vào xrun
    echo "=== Compiling SDF: mips32_soc_top.sdf -> mips32_soc_top.sdf.X ==="
    xmsdfc -iocondsort -compile mips32_soc_top.sdf -output mips32_soc_top.sdf.X
    MODE_ARGS="-sdf_cmd_file sdf.cmd -sdf_verbose -maxdelays"
    if [ "$MODE" = "gui" ]; then
        MODE_ARGS="$MODE_ARGS -linedebug -gui"
    fi
fi

# -override_timescale 1ns/1ps bắt buộc vì freepdk-45nm/stdcells.v không có `timescale
XRUN_OPTS="\
    -64bit -clean \
    -access +rwc \
    -define CADENCE \
    -define USE_SRAM_MACRO \
    -define GLS \
    -timescale 1ns/1ps \
    -override_timescale \
    -top tb_mips32_soc \
    -f filelist_gls.f \
    -l xrun_gls_${MODE}.log"

echo "=== Launching Cadence Xcelium GLS (mode=$MODE) ==="
xrun $XRUN_OPTS $MODE_ARGS
