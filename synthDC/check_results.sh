#!/bin/tcsh -f
# check_results.sh — in bảng tóm tắt tất cả synthesis runs

set WALLY = /home/course/ee645510/RV64IMC_neural_network_acceleration_cvw
cd $WALLY/synthDC

echo ""
echo "============================================================"
echo "SYNTHESIS RESULTS SUMMARY  (Synopsys DC X-2025.06, SAED32nm)"
echo "============================================================"
echo ""
printf "%-38s %10s %8s %8s %8s\n" "Config" "LogicArea" "TotCell" "Fmax" "DRC"
printf "%-38s %10s %8s %8s %8s\n" "------" "---------" "-------" "----" "---"

foreach run (`ls -t runs/ | head -10`)
    set cfg = `echo $run | sed 's/wallypipelinedcore_//' | sed 's/_orig_saed32nm_.*//'`
    set area_rep = "runs/$run/reports/area.rep"
    set fmax_rep = "runs/$run/reports/fmax.rep"
    set qor_rep  = "runs/$run/reports/qor.rep"

    if (! -f $area_rep) then
        printf "%-38s %10s\n" $cfg "RUNNING..."
        continue
    endif

    set logic = `grep -E "^Combinational area|^Noncombinational area" $area_rep | awk '{sum += $NF} END {printf "%.0f", sum}'`
    set total = `grep "^Total cell area" $area_rep | awk '{printf "%.0f", $NF}'`
    set fmax  = `grep "^fmax" $fmax_rep | awk '{print $2, $3}'`
    set drc   = `grep "Nets With Violations" $qor_rep | awk '{print $NF}'`

    printf "%-38s %10s %8s %8s %8s\n" $cfg $logic $total "$fmax" $drc
end

echo ""
echo "LogicArea = Combinational + Noncombinational (µm²)"
echo "TotCell   = includes SRAM macros (µm²)"
echo "Fmax      = from fmax.rep"
echo "DRC       = Nets With Violations"
