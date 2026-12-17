# Xqnn Synthesis Scripts

**Purpose:** Helper scripts for Xqnn project synthesis  
**Date:** December 17, 2024

---

## 📁 Files in This Directory

### Scripts
- **extract_results.sh** - Extract area/timing from synthesis reports

### Generated Files
- **SYNTHESIS_RESULTS.md** - Generated after extraction

---

## 🚀 Usage

### After Synthesis Completes:

```bash
cd $WALLY/synthDC

# Extract results
./xqnn_scripts/extract_results.sh

# Review
cat xqnn_scripts/SYNTHESIS_RESULTS.md
```

### View Specific Run:

```bash
./xqnn_scripts/extract_results.sh runs/syn_xqnn_wallypipelinedcore_1000MHz
```

---

## 📊 Output Format

The script generates a markdown file with:
- Summary table (Area, Gates, Fmax)
- IEEE report template
- Locations of detailed reports

---

*Part of Xqnn neural network acceleration project*
