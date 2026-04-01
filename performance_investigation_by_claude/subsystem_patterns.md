# Performance Patterns by Subsystem

**Organization**: Subsystem-specific pattern analysis  
**Purpose**: Quick lookup for subsystem maintainers and developers  
**Date**: April 1, 2026

---

## Table of Contents

1. [Memory Management (mm/)](#memory-management-mm)
2. [Scheduler (kernel/sched/)](#scheduler-kernelsched)
3. [Networking (net/)](#networking-net)
4. [Block Layer (block/)](#block-layer-block)
5. [Filesystems (fs/)](#filesystems-fs)
6. [Locking Infrastructure](#locking-infrastructure)
7. [Cross-Subsystem Patterns](#cross-subsystem-patterns)

---

## Memory Management (mm/)

### Summary
- **Focus**: Large folio optimization, SLUB allocator improvements
- **Performance Gains**: 33-75% in reclamation workloads
- **Key Technique**: Batching operations to amortize costs
- **Main Trade-off**: Architecture-specific code maintenance

---

### Good Patterns Used

#### ✅ Pattern: Folio Batch Detection
**Files**: `mm/rmap.c`, `include/linux/pgtable.h`  
**Commits**: `a67fe41e214f`, `52e054f71840`

**Implementation**:
```c
// Detect how many contiguous PTEs map the same folio
if (folio_test_large(folio)) {
    unsigned long end_addr = pmd_addr_end(address, vma->vm_end);
    unsigned int max_nr = (end_addr - address) >> PAGE_SHIFT;
    pte_t pteval = ptep_get(pvmw.pte);
    
    nr = folio_pte_batch(folio, pvmw.pte, pteval, max_nr);
}
```

**Why It Works**:
- Detects contiguous mappings automatically
- Processes up to 512 PTEs in one operation
- Enables TLB flush batching

**Results**: 33% faster on ARM64 (generic), 75% faster (arch-specific)

---

#### ✅ Pattern: Early Exit on Completion
**Files**: `mm/rmap.c`  
**Commits**: `a67fe41e214f`

**Implementation**:
```c
ptes += nr;  // Accumulate processed PTEs

if (ptes == pvmw.nr_pages) {
    page_vma_mapped_walk_done(&pvmw);
    break;  // All PTEs processed - exit immediately
}
```

**Why It Works**:
- Avoids unnecessary walk continuation
- Reduces loop overhead
- Better cache behavior (predictable termination)

---

#### ✅ Pattern: Conditional Lock Strength (SLUB)
**Files**: `mm/slub.c`  
**Commits**: `40fd0acc45d0`

**Implementation**:
```c
static void *get_partial(..., bool allow_spin)
{
    if (allow_spin)
        spin_lock_irqsave(&n->list_lock, flags);
    else if (!spin_trylock_irqsave(&n->list_lock, flags))
        return NULL;  // Remote allocation - fail fast
}
```

**Why It Works**:
- Local: spinning acceptable (CPU idle anyway)
- Remote: trylock prevents contributing to contention
- Falls back to new slab allocation

**Results**: 10-20% reduction in lock contention (multi-socket)

---

#### ✅ Pattern: Explicit Freelist Placement
**Files**: `include/net/sock.h`  
**Commits**: `ed9b70040d7b`

**Implementation**:
```c
struct sock {
    // ... fields ...
    union {
        struct rcu_head sk_rcu;
        freeptr_t       sk_freeptr;  // Explicit SLUB freelist
    };
};
```

**Why It Works**:
- Avoids SLUB adding freelist in new cache line
- Union safe: `sk_rcu` only during free, freelist only when freed
- Packs 13 objects instead of 12 per slab

**Results**: ~8% density improvement for TCPv6 sockets

---

### Bad Patterns / Trade-offs

#### ⚠️ Complexity: Edge Case Proliferation
**Issue**: `folio_pte_batch()` has many bailout conditions

```c
// Must return 1 (no batching) for these cases:
if (folio_test_anon(folio) && folio_test_swapbacked(folio))
    return 1;
if (pte_unused(pte))
    return 1;
if (userfaultfd_wp(vma))
    return 1;
// ... more cases ...
```

**Cost**: 
- Each special case reduces optimization coverage
- Userfaultfd workloads can't use batching
- More branches in hot path
- Maintenance burden for each new flag

---

#### ⚠️ Architecture Burden
**Issue**: Full benefit requires arch-specific implementations

**Generic** (basic batching):
```c
for (;;) {
    young |= ptep_clear_flush_young(vma, addr, ptep);
    if (--nr == 0) break;
}
```

**ARM64** (TLB optimization):
```c
// Coalesces TLB operations for contiguous PTEs
return contpte_clear_flush_young_ptes(vma, addr, ptep, nr);
```

**Cost**:
- 5+ architectures need custom implementations
- Testing multiplies by platforms
- Generic fallback gives false sense of optimization (only 33% vs 75%)

---

### MM-Specific Recommendations

**DO**:
- ✅ Batch operations for large folios when possible
- ✅ Provide architecture override hooks for critical paths
- ✅ Use trylock for cross-NUMA operations
- ✅ Check for early completion in loops

**DON'T**:
- ❌ Batch without handling edge cases (swap, userfaultfd)
- ❌ Assume generic implementation gets full benefit
- ❌ Ignore NUMA topology in allocation paths

---

## Scheduler (kernel/sched/)

### Summary
- **Focus**: EEVDF refinement, intelligent preemption, reducing global operations
- **Performance Gains**: 44% throughput, 89% latency improvements
- **Key Technique**: Deadline-aware decisions, per-CPU ownership
- **Main Trade-off**: Increased decision complexity

---

### Good Patterns Used

#### ✅ Pattern: Deadline-Aware Buddy Selection
**Files**: `kernel/sched/fair.c`  
**Commits**: `e837456fdca8`

**Implementation**:
```c
if (sched_feat(PICK_BUDDY) &&
    cfs_rq->next && entity_eligible(cfs_rq, cfs_rq->next)) {
    return cfs_rq->next;  // Only if eligible
}
```

**Why It Works**:
- Aligns NEXT_BUDDY with EEVDF principles
- Prevents premature preemption (buddy has later deadline)
- Still allows optimization when appropriate

**Results**:
- dbench: 44.7% faster at high concurrency
- schbench: 89.7% better 99.9th percentile latency

---

#### ✅ Pattern: List-Based User Tracking (MMCID)
**Files**: `kernel/sched/sched.h`, `include/linux/mm_types.h`  
**Commits**: `192d852129b1`

**Before**:
```c
// Walk all tasks in system
for_each_task(t) {
    if (t->mm == target_mm)
        update_cid(t);
}
```

**After**:
```c
// Walk only tasks using this mm
hlist_for_each_entry(task, &mm->mm_cid.user_list, mm_cid.node) {
    update_cid(task);
}
```

**Why It Works**:
- O(users) instead of O(all_tasks)
- Typical: 10-100 threads/mm vs 1000s system-wide
- No cache line pollution from unrelated tasks

**Results**: 20-30% reduction in mode switch overhead

---

#### ✅ Pattern: Transitional State Fast Path (MMCID)
**Files**: `kernel/sched/core.c`  
**Commits**: `4463c7aa11a6`

**Implementation**:
```c
mode = READ_ONCE(mm->mm_cid.mode);
cid = cid_from_transit_cid(prev->mm_cid.cid);

if (!cid_in_transit(mode) && cid < READ_ONCE(mm->mm_cid.max_cids)) {
    // Fixup done - transfer ownership instead of dropping
    prev->mm_cid.cid = cid;
} else {
    mm_drop_cid(mm, cid);
    prev->mm_cid.cid = MM_CID_UNSET;
}
```

**Why It Works**:
- If mode transition completes, keep CID
- Avoids bitmap operations for drop+reacquire
- Racy read safe (runqueue lock held)

**Results**: 30% fewer bitmap operations

---

#### ✅ Pattern: WF_SYNC as Hint, Not Contract
**Files**: `kernel/sched/fair.c`  
**Commits**: `e837456fdca8`

**Implementation**:
```c
if (wake_flags & WF_SYNC)
    preempt_action = preempt_sync(rq, wake_flags, pse, se);

// In preempt_sync: check if waker exceeded budget
if (waker_runtime_excessive(se))
    return PREEMPT_WAKEUP_NONE;  // Throttle
```

**Why It Works**:
- WF_SYNC frequently violated in practice
- Throttling prevents abuse
- Still gets optimization when valid

---

### Bad Patterns / Trade-offs

#### ⚠️ Preemption Complexity Explosion
**Issue**: More preemption action types

```c
enum preempt_wakeup_action {
    PREEMPT_WAKEUP_NONE,
    PREEMPT_WAKEUP_RESCHED,
    PREEMPT_WAKEUP_SHORT,
    PREEMPT_WAKEUP_PICK,
};
```

**Cost**:
- Decision tree grown significantly
- Harder to reason about behavior
- Testing surface increased
- More subtle fairness issues

---

#### ⚠️ Racy Reads in Critical Code
**Issue**: MMCID reads mode without lock

```c
mode = READ_ONCE(mm->mm_cid.mode);  // Racy read
// ... use mode ...
```

**Cost**:
- Subtle correctness reasoning required
- "Safe because runqueue lock held" - not obvious
- Future maintainers may not understand
- Documentation burden

---

#### ⚠️ Fairness Variance
**Issue**: Some concurrency levels show worse fairness

```
dbench results:
Amean  7:     855.32 -> 1331.07 (-55.62%)  # WORSE
Amean  30:  13919.53 -> 4579.44 (+67.10%)  # BETTER
```

**Cost**:
- Unpredictable behavior at certain loads
- Some tasks get worse latency
- Trade-off not always acceptable

---

### Scheduler-Specific Recommendations

**DO**:
- ✅ Check eligibility/deadline before promoting tasks
- ✅ Use per-CPU or per-mm data structures to avoid global walks
- ✅ Treat hints (WF_SYNC) as suggestions with throttling
- ✅ Optimize for common case, maintain fairness

**DON'T**:
- ❌ Trust API contracts (WF_SYNC is violated)
- ❌ Do racy reads without careful documentation
- ❌ Optimize average at expense of worst-case fairness
- ❌ Add preemption logic without measuring variance

---

## Networking (net/)

### Summary
- **Focus**: XDP improvements, TCP fast path, zero-copy paths
- **Performance Gains**: Variable (workload-dependent)
- **Key Technique**: Inlining, bulk operations, per-CPU caching
- **Main Trade-off**: Platform-specific optimizations

---

### Good Patterns Used

#### ✅ Pattern: Extended NAPI Cache
**Files**: `net/core/skbuff.c`  
**Commits**: `21664814b89e`

**Implementation**:
```c
// Extend napi_skb_cache to process context
// (Previously only in NAPI context)
```

**Why It Works**:
- Reduces SKB allocation/free overhead
- Cache locality for packet processing
- Works for more contexts now

---

#### ✅ Pattern: Always Inline Hot Functions
**Files**: `include/linux/skbuff.h`  
**Commits**: `c75734b585c6`

**Implementation**:
```c
static __always_inline void skb_frag_unref(...)
{
    // Inline to eliminate function call overhead
}

static __always_inline void __skb_frag_unref(...)
{
    // Critical path - always inline
}
```

**Why It Works**:
- Eliminates call overhead in hot path
- Enables additional compiler optimizations
- Better instruction cache utilization

---

#### ✅ Pattern: Per-CPU Reference Counting
**Files**: `net/core/devmem.c`  
**Commits**: `5c024716f52b`

**Implementation**:
```c
// Convert devmem binding refcount to percpu_ref
struct percpu_ref binding_ref;

// Each CPU maintains local count
percpu_ref_get(&binding_ref);  // No contention
```

**Why It Works**:
- Eliminates atomic operations in hot path
- Scales linearly with CPUs
- Synchronization only when freeing

---

### Net-Specific Recommendations

**DO**:
- ✅ Use per-CPU caches for frequent allocations (SKBs)
- ✅ Inline hot path functions aggressively
- ✅ Leverage XDP for bypass when applicable
- ✅ Use `percpu_ref` for high-frequency counters

**DON'T**:
- ❌ Add per-packet overhead (batch when possible)
- ❌ Assume zero-copy works everywhere
- ❌ Over-inline cold code

---

## Block Layer (block/)

### Summary
- **Focus**: Crypto optimization, async management
- **Performance Gains**: Reduced encryption overhead
- **Key Technique**: Bulk allocation, stack allocation
- **Main Trade-off**: Memory usage vs latency

---

### Good Patterns Used

#### ✅ Pattern: Bulk Allocation
**Files**: `block/blk-crypto-fallback.c`  
**Commits**: `3d939695e682`

**Implementation**:
```c
// Use mempool_alloc_bulk for multiple pages
int n = mempool_alloc_bulk(pool, GFP_NOIO, nr_pages, pages);
```

**Why It Works**:
- Single mempool interaction for multiple allocations
- Better cache behavior
- Reduced overhead for large I/O

---

#### ✅ Pattern: Stack Allocation for Small Objects
**Files**: `block/blk-crypto-fallback.c`  
**Commits**: `3d939695e682`

**Implementation**:
```c
// Use on-stack skcipher requests
SYNC_SKCIPHER_REQUEST_ON_STACK(req, tfm, ...);
```

**Why It Works**:
- Eliminates heap allocation overhead
- Better cache locality
- Safe for synchronous operations

---

### Block-Specific Recommendations

**DO**:
- ✅ Use bulk allocation APIs when processing multiple items
- ✅ Stack allocate small, short-lived structures
- ✅ Batch crypto operations when possible

**DON'T**:
- ❌ Allocate individually in loops
- ❌ Use stack for large or long-lived data

---

## Filesystems (fs/)

### Summary
- **Focus**: Spread across XFS, ext4, Btrfs, F2FS
- **Performance Gains**: 10-30% in targeted operations
- **Key Technique**: Async operations, optimized allocation
- **Main Trade-off**: Feature-specific optimizations

---

### Patterns by Filesystem

#### XFS
**Pattern**: Parent pointer speedup  
**Files**: `fs/xfs/`  
**Commits**: `d693534513d8`

---

#### Ext4
**Pattern**: mballoc optimization (all inode formats)  
**Files**: `fs/ext4/mballoc.c`  
**Commits**: `3574c322b1d0`

---

#### Btrfs
**Pattern**: Async checksumming  
**Files**: `fs/btrfs/bio.c`  
**Commits**: `3afa17bf243c`

**Implementation**:
```c
struct btrfs_bio {
    // ... fields ...
    struct btrfs_bio_async_csum *async_csum;  // NEW
};
```

**Why It Works**:
- Checksums computed asynchronously
- Doesn't block I/O pipeline
- Better parallelism

---

#### F2FS
**Pattern**: Optimized NAT loading  
**Files**: `fs/f2fs/checkpoint.c`  
**Commits**: `1db4b3609aa1`

---

### Filesystem-Specific Recommendations

**DO**:
- ✅ Use async operations when possible (checksums, allocation)
- ✅ Optimize allocation paths (hot path)
- ✅ Batch metadata updates

**DON'T**:
- ❌ Block I/O pipeline unnecessarily
- ❌ Synchronous operations in fast path

---

## Locking Infrastructure

### Summary
- **Focus**: Reducing lock contention and overhead
- **Performance Gains**: 4-16% (highly variable)
- **Key Technique**: Flag-based tracking, single acquisition
- **Main Trade-off**: Complexity vs performance

---

### Good Patterns Used

#### ✅ Pattern: Flag-Based Lock Presence
**Files**: `fs/locks.c`, `include/linux/fs.h`  
**Commits**: `887e97745ec3`

**Implementation**:
```c
static inline struct file_lock_context *
locks_inode_context(const struct inode *inode)
{
    if (likely(!(smp_load_acquire(&inode->i_opflags) & IOP_FLCTX)))
        return NULL;
    return READ_ONCE(inode->i_flctx);
}
```

**Why It Works**:
- Flag in hot cache line (`i_opflags`)
- Pointer in different cache line (`i_flctx`)
- Avoids false sharing with `i_readcount`
- Most inodes never have locks

**Results**: 4-16% (alignment-dependent)

---

#### ✅ Pattern: Single Lock for All Levels
**Files**: `kernel/pid.c`  
**Commits**: `6d864a1b1825`

**Before**: Lock for each namespace level  
**After**: Lock once, allocate all levels

**Results**: 10%+ in thread creation

---

### Locking-Specific Recommendations

**DO**:
- ✅ Use flags to track rare fields (avoid deref)
- ✅ Take locks once for multiple operations
- ✅ Use trylock for remote resources
- ✅ Consider per-CPU for high contention

**DON'T**:
- ❌ Assume performance will be consistent (alignment matters)
- ❌ Optimize initialization at expense of fast path
- ❌ Add locks without measuring contention

---

## Cross-Subsystem Patterns

### Patterns Appearing in Multiple Subsystems

#### 1. Batching + Early Exit
- **MM**: Folio PTE processing
- **Scheduler**: Eligibility checks
- **Networking**: Packet processing

---

#### 2. Conditional Lock Strength
- **MM**: SLUB remote allocation (trylock)
- **Locking**: PID allocation (retry with GFP_KERNEL)

---

#### 3. Per-CPU Data Structures
- **Scheduler**: MMCID per-CPU CID management
- **Networking**: Devmem reference counting
- **MM**: (Implicit in many paths)

---

#### 4. Architecture-Specific Optimizations
- **MM**: clear_flush_young_ptes (ARM64, x86)
- **Networking**: Platform-specific XDP
- **Block**: Architecture-specific crypto

---

#### 5. Racy Reads with Justification
- **Scheduler**: MMCID mode reading
- **Locking**: File lock flag checking
- **MM**: (Various reference count checks)

---

### Universal Recommendations

**DO** (Across All Subsystems):
- ✅ Measure before and after optimization
- ✅ Test across multiple configurations
- ✅ Document subtle correctness reasoning
- ✅ Provide fallbacks for generic code
- ✅ Focus on common case (fast path)

**DON'T** (Across All Subsystems):
- ❌ Optimize without profiling first
- ❌ Assume alignment/cache behavior
- ❌ Add complexity to slow paths
- ❌ Trust API contracts blindly
- ❌ Over-engineer for rare cases

---

## Quick Pattern Lookup

| Need | Pattern | Subsystems | Performance |
|------|---------|------------|-------------|
| Process multiple items | Batching | MM, Net | 2-4x |
| Avoid lock contention | Per-CPU | Sched, Net | Linear scaling |
| Skip expensive deref | Flag tracking | Locking, MM | 4-16% |
| Platform optimization | Arch overrides | MM, Net | 2-3x vs generic |
| Reduce lock overhead | Single acquisition | Locking | 10-20% |
| Scale reference counting | percpu_ref | Net | Linear scaling |

---

## Conclusion

Performance patterns in the Linux kernel show clear trends:

1. **Batching dominates** in MM and block layers
2. **Per-CPU scales** best for high contention
3. **Cache awareness** matters in all hot paths
4. **Architecture-specific** optimizations provide 2-3x over generic
5. **Measurement critical** - results vary 4-16% by alignment

**Most Effective Pattern**: Batching with early exit (MM: 75% improvement)  
**Most Scalable Pattern**: Per-CPU data structures (linear scaling)  
**Most Subtle Pattern**: Racy reads with correctness reasoning  
**Highest Maintenance**: Architecture-specific overrides

---

**See Also**:
- `pattern_catalog.md` - Pattern reference guide
- `code_pattern_analysis.md` - Detailed code analysis
- `performance_commits_summary_2025-2026.md` - Full report

**Last Updated**: April 1, 2026
