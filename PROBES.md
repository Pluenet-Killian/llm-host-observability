# Probe reference

The four host-side blind spots of an LLM inference server, the eBPF probe that
exposes each, and what a bad reading means. GPU profilers (Nsight, rocprof) start
measuring *after* work reaches the GPU — everything in this table happens before
that, on the host, where the GPU is most often starved.

| Blind spot | Script | Probe(s) | A bad reading means |
|---|---|---|---|
| **CPU scheduling** | `runqlat.bt` | `sched:sched_wakeup`, `sched:sched_switch` | The feeder thread waits in the run queue; the host can't keep the GPU fed even when it's idle. Fix with `chrt`, `cpuset`, fewer noisy neighbours. |
| **Host memory / paging** | `pagefault.bt` | `software:major-faults`, `exceptions:page_fault_user` | Major faults climbing = an mmap'd model is thrashing to disk instead of running from RAM. |
| **Disk I/O** | `iolatency.bt` | `block:block_rq_issue`, `block:block_rq_complete` | Long device-service tails = paging or checkpoint/dataset reads stalling the pipeline. |
| **Host → GPU boundary** | `ioctl-gpu.bt` | `syscalls:sys_enter_ioctl`, `sys_exit_ioctl` | ioctl latency spikes = the submission path to the driver is the choke point (lock contention, busy CPU, driver). |
| **Request admission** | `net-admission.bt` | `syscalls:sys_enter_recvfrom/recvmsg` (+ exit) | Time spent here = the bottleneck is upstream (client, LB, network); more GPUs won't help. |
| **On-CPU time** | `cpu-flamegraph.sh` | `perf record -g` | Shows *where* host CPU goes (tokenizer, sampler, framework glue) when the GPU is starved. |

## eBPF vs GPU profilers — who sees what

| | eBPF / bpftrace (this toolkit) | Nsight Systems / rocprof |
|---|---|---|
| Vantage point | The **host**: scheduler, memory, I/O, syscalls, driver boundary | The **GPU**: kernels, occupancy, memory, NVLink |
| Sees a starved GPU's *cause* | ✅ yes | ❌ no (GPU just looks idle) |
| Overhead | Low, always-on safe | Higher, session-based |
| When to reach for it | "GPU is at 30% and I don't know why" | "the kernel itself is slow" |

They're complementary. Start host-side (this toolkit) to find out whether the GPU is even the problem, then go GPU-side if it is.

## Notes

- `runqlat.bt` and `iolatency.bt` are general-purpose and need no arguments.
- `ioctl-gpu.bt` and `net-admission.bt` take an optional PID — pass your inference
  server's PID to cut the noise: `sudo bpftrace ioctl-gpu.bt $(pidof vllm)`.
- Major page faults are the disk-backed ones; `page_fault_user` alone counts
  minor faults too, so `pagefault.bt` reports the `software:major-faults` count
  as the signal that matters.
