#!/bin/tcsh -f
# ============================================================
# extract_synth_results.sh
# Trích xuất và so sánh kết quả synthesis: baseline vs xqnn
#
# Sử dụng:
#   cd /home/course/ee645510/RV64IMC_neural_network_acceleration_cvw/synthDC
#   tcsh extract_synth_results.sh
# ============================================================

set WALLY = /home/course/ee645510/RV64IMC_neural_network_acceleration_cvw
cd $WALLY/synthDC

echo "========================================================"
echo "SYNTHESIS RESULTS COMPARISON"
echo "========================================================"

# Tìm runs mới nhất cho mỗi config
set BASE_RUN = `ls -td runs/wallypipelinedcore_syn_rv64imc_* 2>/dev/null | head -1`
set XQNN_RUN = `ls -td runs/wallypipelinedcore_syn_xqnn_* 2>/dev/null | head -1`

echo "Baseline (syn_rv64imc) : $BASE_RUN"
echo "Xqnn     (syn_xqnn)    : $XQNN_RUN"
echo ""

foreach RUN ($BASE_RUN $XQNN_RUN)
    if ( -d "$RUN" ) then
        echo "========================================================"
        echo "Run: $RUN"
        echo "========================================================"

        # Area report
        set AREA_REP = "$RUN/reports/area.rep"
        if ( -f "$AREA_REP" ) then
            echo ""
            echo "[AREA]"
            grep -E "Total cell area|Combinational area|Noncombinational area|Net Interconnect area|Number of ports|Number of nets|Number of cells|Number of combinational|Number of sequential" "$AREA_REP" | head -15
        else
            echo "WARNING: area.rep not found in $RUN/reports/"
            ls "$RUN/reports/" 2>/dev/null
        endif

        # Timing report
        set TIMING_REP = "$RUN/reports/timing.rep"
        if ( -f "$TIMING_REP" ) then
            echo ""
            echo "[TIMING - Critical Path]"
            grep -E "data arrival time|data required time|slack|Startpoint|Endpoint" "$TIMING_REP" | head -10
        else
            echo "WARNING: timing.rep not found"
        endif

        # QoR report
        set QOR_REP = "$RUN/reports/qor.rep"
        if ( -f "$QOR_REP" ) then
            echo ""
            echo "[QoR]"
            grep -E "Critical Path Length|Critical Path Slack|Critical Path Clk Period|Total Cell Area|Cell Count|DRC violations" "$QOR_REP" | head -10
        endif

        echo ""
    else
        echo "WARNING: Run directory not found: $RUN"
    endif
end

echo "========================================================"
echo "DONE - See full reports in runs/*/reports/"
echo "========================================================"
