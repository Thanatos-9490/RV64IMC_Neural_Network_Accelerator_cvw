#!/bin/bash
# Extract Synthesis Results for Xqnn Project
# Usage: cd $WALLY/synthDC && ./xqnn_scripts/extract_results.sh [run_directory]

set -e

# Default to latest syn_xqnn run
if [ -z "$1" ]; then
    RUN_DIR=$(ls -td runs/syn_xqnn_* 2>/dev/null | head -1)
else
    RUN_DIR="$1"
fi

if [ -z "$RUN_DIR" ] || [ ! -d "$RUN_DIR" ]; then
    echo "Error: No synthesis run found"
    echo "Usage: $0 [run_directory]"
    echo ""
    echo "Available runs:"
    ls -d runs/syn_xqnn_* 2>/dev/null || echo "  None"
    exit 1
fi

REPORTS="$RUN_DIR/reports"
OUTPUT="xqnn_scripts/SYNTHESIS_RESULTS.md"

echo "Extracting results from: $RUN_DIR"
echo "Output: $OUTPUT"
echo ""

# Extract key metrics
AREA=$(grep "Total cell area:" "$REPORTS/area.rpt" 2>/dev/null | awk '{print $4}' | head -1)
GATES_COMB=$(grep "Combinational" "$REPORTS/area.rpt" 2>/dev/null | grep -o '[0-9]\+' | head -1)
GATES_SEQ=$(grep "Noncombinational" "$REPORTS/area.rpt" 2>/dev/null | grep -o '[0-9]\+' | head -1)
TOTAL_GATES=$((GATES_COMB + GATES_SEQ))
ARRIVAL=$(grep "data arrival time" "$REPORTS/timing.rpt" 2>/dev/null | awk '{print $NF}' | head -1)
SLACK=$(grep "slack" "$REPORTS/timing.rpt" 2>/dev/null | grep -v "library" | awk '{print $NF}' | head -1)

# Calculate Fmax
if [ -n "$ARRIVAL" ] && [ "$ARRIVAL" != "0" ]; then
    FMAX=$(echo "scale=0; 1000 / $ARRIVAL" | bc 2>/dev/null || echo "N/A")
else
    FMAX="N/A"
fi

# Generate markdown report
cat > "$OUTPUT" << EOF
# Synthesis Results - Xqnn Project

**Date:** $(date +"%B %d, %Y")  
**Run:** $RUN_DIR  
**Config:** syn_xqnn (rv64imcx + SRAM caches)  
**Technology:** SAED32/28nm  

---

## 📊 Summary

| Metric | Value |
|--------|-------|
| **Total Area** | ${AREA:-N/A} mm² |
| **Total Gates** | ${TOTAL_GATES:-N/A} |
| ├─ Combinational | ${GATES_COMB:-N/A} |
| └─ Sequential | ${GATES_SEQ:-N/A} |
| **Critical Path** | ${ARRIVAL:-N/A} ns |
| **Slack** | ${SLACK:-N/A} ns |
| **Max Frequency** | ${FMAX:-N/A} MHz |

---

## 📈 For IEEE Report

**Table: Hardware Cost (Section 5.3)**

| Configuration | Area (mm²) | Gates | Fmax (MHz) | Critical Path (ns) |
|---------------|-----------|-------|------------|-------------------|
| syn_xqnn (+Xqnn) | ${AREA:-TBD} | ${TOTAL_GATES:-TBD} | ${FMAX:-TBD} | ${ARRIVAL:-TBD} |

**Compare with baseline (rv64imc):**
\`\`\`bash
# Extract baseline (if synthesized)
grep "Total cell area" runs/rv64imc_*/reports/area.rpt
\`\`\`

**Compute overhead:**
\`\`\`
Overhead% = (Xqnn_area - Baseline_area) / Baseline_area × 100
Speedup/Area = 14.31 / (1 + Overhead%/100)
\`\`\`

---

## 📁 Detailed Reports

### Area Report
\`\`\`
Location: $REPORTS/area.rpt
\`\`\`

### Timing Report  
\`\`\`
Location: $REPORTS/timing.rpt
\`\`\`

### Power Report
\`\`\`
Location: $REPORTS/power.rpt
\`\`\`

---

## 🔍 Xqnn Component Analysis

To identify Xqnn unit area, search in area report:

\`\`\`bash
grep -A10 "xqnn" $REPORTS/area.rpt
grep -A10 "qmac" $REPORTS/area.rpt  
grep -A10 "qreq" $REPORTS/area.rpt
\`\`\`

---

*Generated: $(date)*  
*Use this data for IEEE report Section 5.3*
EOF

echo "✅ Results extracted successfully!"
echo ""
echo "Summary:"
echo "  Area: ${AREA:-N/A} mm²"
echo "  Gates: ${TOTAL_GATES:-N/A}"
echo "  Fmax: ${FMAX:-N/A} MHz"
echo ""
echo "Full report: $OUTPUT"
