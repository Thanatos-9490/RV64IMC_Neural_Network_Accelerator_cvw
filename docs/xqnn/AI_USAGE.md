# AI usage

An AI coding assistant wrote most of the code and docs in this repo under the
team's direction.  Concretely it was used for: the Spike extension, the kernels,
the TFLite lowering/export scripts, the profiling scripts and these documents.

How results are protected from AI error:

- Every number in `docs/EXPERIMENTS.md` comes from `results/processed/summary.md`,
  which is generated from Spike output by `scripts/summarize.py`.
- Correctness is judged against an *external* reference (the TFLite interpreter
  with reference kernels), not against the AI's own code: `make layers`.
- The two instruction counters (PC histogram vs full -l trace) were cross-checked
  and the first disagreement (a symbol-range bug) was found and fixed before use.
- A negative control confirms the bit-exact check can fail.
- Earlier AI-written claims that turned out wrong were corrected, not hidden:
  a one-rounding `qreq` (0.11% off TFLite), a TinyMaix "full model" claim valid
  only for a toy model, and a W8A16 accumulator bound that was mis-computed.

The team should independently re-run `make` and `make profile` before submission.
