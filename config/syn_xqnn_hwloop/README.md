# syn_xqnn Configuration

**Purpose:** Synthesis-friendly configuration for Xqnn project  
**Based on:** rv64imcx (with qmac8 + qreq extensions)  
**Modified for:** Synopsys Design Compiler with SAED32/28nm

---

## 🔧 Configuration Details

### ISA Extensions
- **XQNN_SUPPORTED = 1** - qmac8 (8×INT8 MAC) + qreq (requantization)
- **XQNN_LDPI_SUPPORTED = 0** - ldpi not included (optional)

### Memory System
**Modified for synthesis:**
- **DCACHE_SUPPORTED = 1** (changed from 0)
- **ICACHE_SUPPORTED = 1** (changed from 0)
- **DTIM_SUPPORTED = 0** (changed from 1)

**Cache Configuration:**
- I-Cache: 16KB (4-way × 4KB), 64B lines
- D-Cache: 16KB (4-way × 4KB), 64B lines
- Uses SAED32 SRAM macros

**Rationale:**
- Tutorial requires SRAM-based caches for synthesis
- DTIM (Tightly Integrated Memory) conflicts with caches
- SRAM macros provide accurate area/timing estimation

---

## 🚀 Synthesis Commands

### Design Compiler:

```bash
cd $WALLY/synthDC

# Full synthesis (1 GHz target)
make synth DESIGN=wallypipelinedcore \
           CONFIG=syn_xqnn \
           TECH=saed32psyn \
           FREQ=1000 \
           USESRAM=1 \
           MAXOPT=1
```

### RTL Architect:

```bash
# Generate NDM libraries first (one-time)
make sramndm

# Run RTL Architect
make rtlarch DESIGN=wallypipelinedcore \
             CONFIG=syn_xqnn \
             TECH=saed32 \
             FREQ=1000 \
             USESRAM=1 \
             RTLARCH_MODE=full
```

---

## 📊 Expected Results

| Metric | Expected Range |
|--------|---------------|
| Area | 0.3-0.6 mm² |
| Gates | 100k-200k |
| Fmax | 600-1200 MHz |

**Xqnn Overhead vs rv64imc baseline:** +1.5-3% area

---

## 🔍 Comparison with rv64imcx

| Parameter | rv64imcx | syn_xqnn |
|-----------|----------|----------|
| DCACHE_SUPPORTED | 0 | **1** |
| ICACHE_SUPPORTED | 0 | **1** |
| DTIM_SUPPORTED | 1 | **0** |
| XQNN_SUPPORTED | 1 | 1 |
| Memory | DTIM/IROM | SRAM caches |
| Use case | Simulation | **Synthesis** |

---

## 📝 Notes

- This config is **synthesis-only** (not for simulation)
- For RTL simulation, use `rv64imcx` or `rv64imcx2`
- Results include cache area in total measurement
- Extract results: `synthDC/xqnn_scripts/extract_results.sh`

---

*Created: December 17, 2024*  
*Part of Xqnn neural network acceleration project*
