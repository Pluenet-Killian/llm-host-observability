#!/usr/bin/env bash
#
# cpu-flamegraph.sh — sample on-CPU stacks of the inference host and render a
# flame graph. Shows where host CPU time actually goes (tokenizer, sampler,
# Python glue, framework overhead) when the GPU is starved.
#
# Requires: linux-perf and Brendan Gregg's FlameGraph scripts on PATH
#   (stackcollapse-perf.pl, flamegraph.pl — github.com/brendangregg/FlameGraph).
#
# Companion to https://lecompute.fr/kernel-perf/ebpf-perf-inference-llm/
# Usage: sudo ./cpu-flamegraph.sh <pid> [seconds]
set -euo pipefail

PID="${1:?usage: cpu-flamegraph.sh <pid> [seconds]}"
SECS="${2:-30}"
OUT="flamegraph-${PID}.svg"

echo "sampling pid ${PID} at 99 Hz for ${SECS}s..."
perf record -F 99 -p "$PID" -g --output=/tmp/perf-${PID}.data -- sleep "$SECS"
perf script --input=/tmp/perf-${PID}.data \
  | stackcollapse-perf.pl \
  | flamegraph.pl --title "inference host CPU — pid ${PID}" > "$OUT"
echo "wrote ${OUT}"
