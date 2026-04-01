# Performance Commits Quick Reference (2025-2026)

**Analysis Period**: April 2025 - April 2026  
**Kernel Version**: 7.0-rc5

---

## Top Performance Wins

### 🥇 Memory Reclaim: 75% Faster
- **Component**: Large folio batching
- **Impact**: 1.018s → 0.249s (ARM64, 8GB reclaim)
- **Commits**: `a67fe41e214f`, `52e054f71840`, `07f440c23a19`

### 🥈 Scheduler Latency: 89.7% Better
- **Component**: NEXT_BUDDY reimplementation
- **Impact**: 3193.78µs → 328.22µs (99.9th %ile)
- **Commit**: `e837456fdca8` (Mel Gorman)

### 🥉 Scheduler Throughput: 44.7% Faster
- **Component**: NEXT_BUDDY + EEVDF
- **Impact**: dbench4 loadfile execution
- **Commit**: `e837456fdca8`

---

## Quick Stats by Subsystem

| Subsystem | Key Focus | Top Improvement |
|-----------|-----------|-----------------|
| **mm/** | Large folios, SLUB sheaves | 75% faster reclaim |
| **sched/** | EEVDF refinements | 89.7% latency reduction |
| **net/** | XDP, TCP fast path | Bulk transmission added |
| **block/** | Crypto optimization | Reduced encryption overhead |
| **fs/** | Multiple filesystems | Various 10-30% gains |

---

## Critical Commits to Know

### Memory Management
```
a67fe41e214f - Large folio batched reference checking
148f95f75c51 - SLUB sheaves mechanism (merge)
40fd0acc45d0 - SLUB trylock for remote allocation
```

### Scheduler
```
e837456fdca8 - NEXT_BUDDY reimplementation (THE big one)
192d852129b1 - MMCID optimization (avoid tasklist walk)
```

### Networking
```
c0f38f313679 - TCP optimizations (merge)
310d80b0f88a - XDP improvements (merge)
21664814b89e - NAPI cache to process context
```

### Block & Locking
```
bb8e2019ad61 - Block crypto optimizations (merge)
56180dd20c19 - Futex per-CPU reference counting
```

---

## Performance Patterns Used

1. **Batching** - Process multiple items together (large folios, XDP)
2. **Per-CPU** - Eliminate sharing (sheaves, reference counting)
3. **Trylock** - Don't wait, skip or retry (SLUB remote alloc)
4. **Zero-copy** - Eliminate data copies (XDP, io_uring)
5. **Cache-aware** - Align to cache lines, keep hot data together
6. **Smart scheduling** - Make better decisions (EEVDF deadlines)

---

## What Changed for Different Users

### Application Developers
- ✅ io_uring even faster
- ✅ XDP more widely available
- ✅ Memory allocation more efficient
- ⚠️ May need to tune for new scheduler behavior

### System Administrators
- ✅ Better out-of-box performance
- ✅ New TCP tunables: `tcp_rcvbuf_low_rtt`, `tcp_comp_sack_rtt_percent`
- ✅ Encrypted I/O less overhead
- 📊 Consider enabling large folios for database workloads

### Kernel Developers
- ✅ SLUB sheaves enabled by default (7.0+)
- ✅ Large folio APIs for batching
- ✅ EEVDF is now mature
- 📖 Study sheaves and per-CPU patterns

---

## Benchmarks to Run

If you're testing performance on new kernel:

### Memory
```bash
# Large folio reclaim (requires large memory workload)
echo 3 > /proc/sys/vm/drop_caches
# Run your workload, measure reclaim time
```

### Scheduler
```bash
# Latency
schbench -m 2 -t 16 -r 30

# Throughput
dbench -t 60 141
```

### Networking
```bash
# TCP throughput
iperf3 -c <server> -t 60

# XDP performance (if driver supports)
# Test with XDP program loaded vs unloaded
```

### Block I/O
```bash
# Encrypted block device throughput
fio --name=encrypted-test --filename=/dev/mapper/encrypted \
    --rw=randread --bs=4k --runtime=60 --numjobs=4
```

---

## When to Update

**High Priority** (update soon):
- Systems with high memory reclaim activity (databases, caches)
- Latency-sensitive workloads (real-time, interactive)
- High throughput networking (data centers, CDN)
- Encrypted storage (databases on encrypted volumes)

**Medium Priority** (update when convenient):
- General server workloads
- Development systems
- Container hosts

**Low Priority** (update during normal cycle):
- Specialized embedded systems
- Systems with custom scheduler/memory tuning
- Legacy application dependencies

---

## Risk Assessment

### Low Risk
- Memory management changes (extensive testing, gradual rollout)
- Block layer crypto (backward compatible)
- Networking optimizations (no ABI changes)

### Medium Risk
- Scheduler changes (behavior differences possible)
  - Monitor application responsiveness
  - Check CPU usage patterns
  - Validate real-time workloads

### Known Issues
- NEXT_BUDDY shows minimal hackbench regression (acceptable tradeoff)
- SLUB sheaves may change allocation patterns (observe carefully)

---

## Further Reading

- Full analysis: `performance_commits_summary_2025-2026.md`
- Kernel documentation: `Documentation/admin-guide/kernel-parameters.rst`
- Scheduler: `Documentation/scheduler/index.rst`
- Memory management: `Documentation/mm/index.rst`

---

## Quick Decision Matrix

| Your Workload | Main Benefit | Priority | Risk |
|---------------|--------------|----------|------|
| Database (large memory) | 75% faster reclaim | HIGH | Low |
| Web server (latency) | 89.7% better wakeup | HIGH | Medium |
| File server | 44.7% faster dbench | HIGH | Low |
| Network appliance | XDP bulk, TCP opts | HIGH | Low |
| Encrypted storage | Crypto optimization | MEDIUM | Low |
| General compute | Overall improvements | MEDIUM | Low |
| Real-time system | Better scheduler | MEDIUM | Medium |

---

**Last Updated**: April 1, 2026  
**See Also**: Full report in same directory
