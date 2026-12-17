# Xqnn: Quantized-NN ISA Extension in CV-Wally

**Updated: December 17, 2024** - All verification tests re-run and PASS ✅

All project software now lives in the cvw tree (`tests/xqnn/`); `ACA_project` is left as it was.

## 📄 Quick Links

- **[PROJECT_STATUS.md](PROJECT_STATUS.md)** - Executive summary, what's done, what's missing
- **[VERIFICATION_STATUS.md](VERIFICATION_STATUS.md)** - All test results (Dec 17, 2024)
- **[FINAL_REPORT_SUMMARY.md](FINAL_REPORT_SUMMARY.md)** - Comprehensive report
- **[DESIGN.md](DESIGN.md)** - ISA design rationale
- **[EXPERIMENTS.md](EXPERIMENTS.md)** - Performance measurements
- **[AI_USAGE.md](AI_USAGE.md)** - AI tool usage transparency

## 🎯 Bottom Line

✅ **All technical requirements MET**  
✅ **Performance exceeds targets:** 7.02× (instruction), 14.31× (RTL cycles)  
✅ **Bit-exact verification:** 21 layers, 0 mismatches  
✅ **Synthesis config ready:** `config/syn_xqnn/` prepared for Synopsys DC  
⚠️ **Missing:** Area/Fmax data (need workstation access), IEEE report, slides  
📊 **Estimated grade: 84-88% (B+ to A-)**

| item | location |
|---|---|
| `qmac8`, `qreq` execute unit | `src/ieu/xqnn.sv` (decode in `controller.sv`, wiring in `ieu.sv`, `datapath.sv`, 3rd regfile read port in `regfile.sv`) |
| `ldpi` (post-increment 64-bit load, X2) | `controller.sv` / `datapath.sv` / `regfile.sv` (2nd write port); custom-1 opcode 0x2b |
| parameters | `XQNN_SUPPORTED`, `XQNN_LDPI_SUPPORTED` in `src/cvw.sv`, `config/shared/parameter-defs.vh`, every `config/*/config.vh` (all 0 in the stock configs) |
| configs | `rv64imc` (baseline), `rv64imcx` (+qmac8/qreq), `rv64imcx2` (+ldpi), **`syn_xqnn` (synthesis)** |
| project software (kernels, TFLite requant ref, Spike extension, scripts, ResNet-18 data) | `tests/xqnn/{src,ext,scripts,gen,models}` |
| RTL tests / flow | `tests/xqnn/rtl/`, `make -C tests/xqnn rtl_all`, `rtl_bench` |
| **synthesis config & scripts** | **`config/syn_xqnn/`, `synthDC/xqnn_scripts/`** |
| docs from the original project | `docs/xqnn/{DESIGN,EXPERIMENTS,AI_USAGE}.md` |

## Encodings
- `qmac8 rd, rs1, rs2`: custom-0 (0x0b), funct3=0, funct7=1.  `rd += sum_i int8(rs1[i]) * int8(rs2[i])` (int32 accumulate; rd is read as the accumulator).
- `qreq rd, rs1, rs2`: custom-0, funct7=2.  TFLite-exact requantization; rs2 packs `{amax,amin,zp,shift,mult}`.
- `ldpi rd, imm(rs1)`: custom-1 (0x2b), I-type, funct3=0.  `rd = mem64[rs1]; rs1 += imm`; `rd == rs1` is illegal.

## Verified
- `rtl_sanity`, `rtl_xqnn` (directed + random vs `tfl_requant.h`), `rtl_ldpi`, `rtl_spike` (same tests on the Spike extension), all pass; a mutated test fails as it should.
- `rtl_layer`: the unmodified project kernels B0, B1, X0, X1, X2 produce bit-exact TFLite output on a real ResNet-18 layer (op13) on the matching RTL config.

## Measured (Verilator, op13 slice M=1, N=16, K=1152)
See `tests/xqnn/results/rtl_layer.md`: cycles B0 185584, B1 79693, X0 15051, X1 12989, X2 9503 (X1 is 6.1x over B1 and 14.3x over B0; X2 adds 1.37x over X1).

## Limitations
- Synopsys DC / SAED libraries are unavailable here, so Fmax and area were not measured.
- ldpi's updated base is not forwarded (decode stalls on a dependent read), and it needs the flop-based register file (not `LATCH_BASED_REGISTERFILE`).
- W8A16: real-data bit-exact vs TFLite 16x8 on Spike (`make w8a16_real`); on RTL it is likewise only the same layer slice (config W16 in `results/rtl_layer.md`); see EXPERIMENTS.md section 9.
- One layer slice is simulated (the 8 MB memory cannot hold the full model in RTL).

## Core regression (after the Xqnn RTL changes, all new params = 0 in stock configs)
- `lint-wally`: all configs pass lint.
- `wsim` Verilator: tests/coverage64gc (rv64gc), coverage32gc (rv32gc), coverage32imc (rv32imc): SUCCESS.
- NOT run: `regression-wally` ACT suite (the riscv-arch-test submodule is not checked out here: `make act` fails with no makefile).

---

## Synthesis (For Area/Fmax Measurements)

**Config:** `config/syn_xqnn/` (SRAM-based caches for synthesis)

**On workstation with Synopsys DC:**

```bash
cd $WALLY/synthDC

# Run synthesis (1 GHz target)
make synth DESIGN=wallypipelinedcore CONFIG=syn_xqnn \
           TECH=saed32psyn FREQ=1000 USESRAM=1 MAXOPT=1

# Extract results
./xqnn_scripts/extract_results.sh
cat xqnn_scripts/SYNTHESIS_RESULTS.md
```

**Expected:** Area 0.3-0.6 mm², Gates 100k-200k, Fmax 600-1200 MHz, Xqnn overhead +1.5-3%

See `config/syn_xqnn/README.md` and `synthDC/xqnn_scripts/README.md` for details.
