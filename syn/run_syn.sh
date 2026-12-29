#!/bin/bash
set -e
module purge
module load cds/1.0
module load ddi/25.10.000
# Moi duong dan luon xuat phat tu thu muc syn/
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"
# Truyen tham so chu ky clock vao process genus (mac dinh 10.0 ns)
export CLK_PERIOD=${1:-10.0}
mkdir -p logs outputs reports ../GLS
genus -files run_genus.tcl -log logs/genus_${CLK_PERIOD}ns.log
