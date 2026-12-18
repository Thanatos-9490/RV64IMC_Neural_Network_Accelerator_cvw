# CV-Wally RTL flow for the Xqnn extension; included by tests/xqnn/Makefile (targets rtl_*).
#   conda activate aca_term_prj ; source $(WALLY)/setup.sh ; make -C tests/xqnn rtl_all
WALLY   ?= $(abspath ../..)
XQ      := $(abspath .)
RB      := $(XQ)/build_rtl
RCC     := riscv64-unknown-elf-gcc
RFLAGS  := -O2 -march=rv64imc_zicsr -mabi=lp64 -mcmodel=medany -nostdlib -static -ffreestanding \
           -fno-tree-loop-distribute-patterns -T$(WALLY)/examples/C/common/test.ld -I$(XQ)/src -I$(RB)
LAYER   ?= op13
SLICE_N ?= 16
SLICE_M ?= 2
# config -> RTL configuration (config/<name>/config.vh)
RTLCFG_0 = rv64imc
RTLCFG_1 = rv64imc
RTLCFG_2 = rv64imcx
RTLCFG_3 = rv64imcx
RTLCFG_5 = rv64imcx2
RTLCFG_7  = rv64imcx      # X3: 2x2 register blocking (no ldpi needed)
RTLCFG_8  = rv64imcx      # W16: W8A16 qmac16
RTLCFG_9  = rv64imcx3     # X4: X1 + hardware zero-overhead loop
CFGNAME_0 = B0
CFGNAME_1 = B1
CFGNAME_2 = X0
CFGNAME_3 = X1
CFGNAME_5 = X2
CFGNAME_7 = X3
CFGNAME_8 = W16
CFGNAME_9 = X4

$(RB)/%_test.elf: rtl/%_test.c rtl/crt.S src/tfl_requant.h
	@mkdir -p $(RB)
	$(RCC) $(RFLAGS) -o $@ rtl/$*_test.c rtl/crt.S -lgcc

$(RB)/layer_desc.h: scripts/gen_layer_slice.py $(wildcard gen/layers.json)
	python3 scripts/gen_layer_slice.py $(LAYER) $(RB)

# one ELF per (config, report): $(RB)/layer_c<cfg>_r<report>.elf
$(RB)/layer_c%.elf: rtl/layer_slice.c rtl/crt.S $(RB)/layer_desc.h src/layer_kernels.c
	$(RCC) $(RFLAGS) -DCFG_ONLY=$(word 1,$(subst _r, ,$*)) -DREPORT=$(word 2,$(subst _r, ,$*)) -DSLICE_N=$(SLICE_N) -DSLICE_M=$(SLICE_M) \
	    -o $@ rtl/layer_slice.c src/layer_kernels.c rtl/crt.S $(RB)/layer_data.S -lgcc

rtl_sanity: $(RB)/sanity_test.elf
	wsim rv64imc $< --sim verilator
rtl_xqnn: $(RB)/xqnn_test.elf
	wsim rv64imcx $< --sim verilator
rtl_ldpi: $(RB)/ldpi_test.elf
	wsim rv64imcx2 $< --sim verilator
rtl_spike: $(RB)/xqnn_test.elf $(RB)/ldpi_test.elf
	spike --extlib=ext/libqmac8.so --extension=qmac8 --isa=rv64imc_zicsr $(RB)/xqnn_test.elf
	spike --extlib=ext/libqmac8.so --extension=qmac8 --isa=rv64imc_zicsr $(RB)/ldpi_test.elf
# correctness of the real kernels B0 B1 X0 X1 X2 on real layer data, each on its own RTL config
rtl_layer: $(RB)/layer_desc.h
	@for c in 0 1 2 3 5 7 8; do $(MAKE) -s $(RB)/layer_c$${c}_r0.elf; done
	wsim rv64imc $(RB)/layer_c0_r0.elf $(RB)/layer_c1_r0.elf --sim verilator
	wsim rv64imcx $(RB)/layer_c2_r0.elf $(RB)/layer_c3_r0.elf $(RB)/layer_c7_r0.elf $(RB)/layer_c8_r0.elf --sim verilator
	wsim rv64imcx2 $(RB)/layer_c5_r0.elf --sim verilator

rtl_hwloop: $(RB)/layer_desc.h
	@$(MAKE) -s $(RB)/layer_c9_r0.elf
	wsim rv64imcx3 $(RB)/layer_c9_r0.elf --sim verilator

# hardware cycle / instret / CPI table -> results/rtl_layer.md
rtl_bench: $(RB)/layer_desc.h
	python3 scripts/rtl_bench.py $(WALLY) $(XQ) $(LAYER) $(SLICE_N)
rtl_all: rtl_sanity rtl_xqnn rtl_ldpi rtl_spike rtl_layer
.PHONY: rtl_hwloop
.PHONY: rtl_sanity rtl_xqnn rtl_ldpi rtl_spike rtl_layer rtl_bench rtl_all
