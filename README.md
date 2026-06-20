# llm-host-observability

A small **eBPF / bpftrace toolkit** for the question every LLM serving team hits:
*"my GPU is at 30% — why?"* These scripts watch the **host** — the scheduler,
memory, disk, and the syscall boundary to the GPU driver — which is where an
inference server is starved long before the GPU itself is the limit.

Companion to the write-up on **[LeCompute](https://lecompute.fr/kernel-perf/ebpf-perf-inference-llm/)**
(the French-language blog on AI compute infrastructure).

> GPU profilers (Nsight, rocprof) start measuring once work reaches the GPU.
> Everything that stalls the GPU *before* that — a feeder thread waiting on a
> CPU, an mmap'd model thrashing to disk, ioctl contention on the driver — is
> invisible to them and visible here.

## The scripts

| Script | Answers |
|---|---|
| [`runqlat.bt`](runqlat.bt) | Are runnable threads waiting for a CPU? (scheduler starvation) |
| [`pagefault.bt`](pagefault.bt) | Is the mmap'd model thrashing to disk? (major page faults) |
| [`iolatency.bt`](iolatency.bt) | How slow is the disk actually serving reads? |
| [`ioctl-gpu.bt`](ioctl-gpu.bt) | Is the host→GPU driver submission path stalling? |
| [`net-admission.bt`](net-admission.bt) | Is the request stuck upstream of the server? |
| [`cpu-flamegraph.sh`](cpu-flamegraph.sh) | Where does host CPU time go when the GPU is idle? |

Full mapping of bottleneck → probe → meaning in [`PROBES.md`](PROBES.md).

## Run order

When a GPU is under-utilised and you don't know why, work the host top-down:

```bash
sudo bpftrace runqlat.bt           # 1. scheduler — is the feeder starved?
sudo bpftrace iolatency.bt         # 2. disk — are reads slow?
sudo bpftrace pagefault.bt         # 3. memory — is the model paging from disk?
sudo bpftrace ioctl-gpu.bt $(pidof vllm)   # 4. the GPU submission boundary
```

If all four are quiet, the bottleneck really is the GPU kernel — switch to
Nsight Systems / rocprof.

## Requirements

- Linux with **bpftrace** (`apt install bpftrace`, or build from
  [bpftrace](https://github.com/bpftrace/bpftrace)), a kernel with BPF + BTF
  (≥ 5.3, BTF on by default on most distros since ~5.8), and **root**.
- `cpu-flamegraph.sh` additionally needs `linux-perf` and Brendan Gregg's
  [FlameGraph](https://github.com/brendangregg/FlameGraph) scripts on `PATH`.

The scripts are deliberately short and readable — they're meant to be copied,
adapted and pointed at your own stack, not run as a black box. `runqlat.bt` and
`iolatency.bt` follow the canonical BCC/bpftrace implementations; `ioctl-gpu.bt`
is the piece most profilers don't give you: latency on the host→driver path.

## Related

- The article: <https://lecompute.fr/kernel-perf/ebpf-perf-inference-llm/>
- Scheduling the host for inference (sched_ext): <https://lecompute.fr/kernel-perf/sched-ext-ordonnanceur-inference/>
- Open datasets & tools: <https://github.com/Pluenet-Killian/lecompute-benchmarks>
- The blog: <https://lecompute.fr>

## License

MIT — see [LICENSE](LICENSE). Use them, fork them, ship them in your runbooks.
