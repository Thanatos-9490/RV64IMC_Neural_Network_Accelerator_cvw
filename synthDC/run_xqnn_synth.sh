#!/bin/tcsh -f
# ============================================================
# run_xqnn_synth.sh  (tcsh)
# Chạy synthesis thực với Synopsys DC + SAED32 cho 2 configs:
#   1. syn_rv64imc_nodiv  → baseline RV64IMC, no DIV (M=0, ZMMUL=1)
#   2. syn_xqnn_nodiv     → RV64IMC + Xqnn, no DIV (M=0, ZMMUL=1)
#
# Lý do dùng nodiv configs:
#   - DIV (radix-4) là critical path bottleneck (135 levels, ~35 ns → 28 MHz)
#   - MUL phải giữ: tfl_srdhm/op_add dùng 32×32→64 bit MUL instruction
#   - DIV không dùng trong ResNet inference (op_avgpool /cnt được GCC
#     compile thành mulh trick với -O2)
#   - Synthesis config đo area/timing, bukan run code; correctness đảm
#     bảo qua simulation với config rv64imc (M=1 đầy đủ)
#
# Kết quả với nodiv: Fmax ~121 MHz, DRC = 0 violations
#
# Sử dụng (chạy từ thư mục synthDC):
#   cd /home/course/ee645510/RV64IMC_neural_network_acceleration_cvw/synthDC
#   tcsh run_xqnn_synth.sh |& tee run_xqnn_synth.log
#
# Lưu ý: LD_PRELOAD fix lỗi Kerberos trên Rocky Linux 8.10
# ============================================================

# Fix Kerberos symbol conflict (Rocky Linux 8.10 / dc_shell 2025.06)
setenv LD_PRELOAD /lib64/libk5crypto.so.3.1

setenv WALLY /home/course/ee645510/RV64IMC_neural_network_acceleration_cvw
setenv SAED32 /usr/cadtool/ee6455/SAED32_EDK
source /usr/cadtool/user_setup/08-synthesis.csh
source /usr/cadtool/user_setup/08-rtl_arch.csh

echo "========================================================"
echo "WALLY      = $WALLY"
echo "SAED32     = $SAED32"
echo "LD_PRELOAD = $LD_PRELOAD"
echo "========================================================"

cd $WALLY/synthDC

echo ""
echo "========================================================"
echo "BƯỚC 1: Synthesis baseline  CONFIG=syn_rv64imc_nodiv"
echo "        M=0 ZMMUL=1 TECH=saed32 FREQ=1000 USESRAM=0"
echo "========================================================"
make synth DESIGN=wallypipelinedcore CONFIG=syn_rv64imc_nodiv TECH=saed32 FREQ=1000 USESRAM=0 MAXOPT=0 SAIFPOWER=0 MAXCORES=4

echo ""
echo "========================================================"
echo "BƯỚC 2: Synthesis Xqnn     CONFIG=syn_xqnn_nodiv"
echo "        M=0 ZMMUL=1 XQNN=1 TECH=saed32 FREQ=1000 USESRAM=0"
echo "========================================================"
make synth DESIGN=wallypipelinedcore CONFIG=syn_xqnn_nodiv TECH=saed32 FREQ=1000 USESRAM=0 MAXOPT=0 SAIFPOWER=0 MAXCORES=4

echo ""
echo "========================================================"
echo "CẢ HAI SYNTHESIS HOÀN THÀNH"
echo "Kết quả nằm trong: $WALLY/synthDC/runs/"
echo "========================================================"

# Trích xuất nhanh kết quả
set BASE_RUN = `ls -td runs/wallypipelinedcore_syn_rv64imc_nodiv_* | head -1`
set XQNN_RUN = `ls -td runs/wallypipelinedcore_syn_xqnn_nodiv_* | head -1`
echo ""
echo "--- Baseline ($BASE_RUN) ---"
grep "Total cell area" $BASE_RUN/reports/area.rep
cat $BASE_RUN/reports/fmax.rep
echo ""
echo "--- Xqnn ($XQNN_RUN) ---"
grep "Total cell area" $XQNN_RUN/reports/area.rep
cat $XQNN_RUN/reports/fmax.rep
