# Performance Pattern Catalog

**Quick Reference Guide**  
**Last Updated**: April 1, 2026

---

## How to Use This Catalog

This is a quick reference for performance patterns found in Linux kernel optimizations. Each pattern includes:
- **Name** - What to call it
- **Intent** - What problem it solves
- **Structure** - Code template
- **When to Use** - Applicable scenarios
- **Trade-offs** - Costs and risks
- **Example Commits** - Real implementations

---

## Batching Patterns

### Pattern: Batch with Early Exit

**Intent**: Process multiple items together but stop as soon as work is complete

**Structure**:
```c
for (i = 0; i < max_items; i++) {
    process_item(items[i]);
    items_processed++;
    
    if (work_complete()) {
        break;  // Exit immediately
    }
}
```

**When to Use**:
- Processing variable-length collections
- When total work is data-dependent
- Amortizing setup/teardown costs

**Benefits**:
- ✅ Reduces wasted iterations
- ✅ Better cache behavior (predictable access)
- ✅ Enables compiler optimization

**Trade-offs**:
- ⚠️ More complex loop logic
- ⚠️ Need to track completion state

**Examples**: `a67fe41e214f` (folio PTE processing)

---

### Pattern: PTE Batch Operations

**Intent**: Process multiple page table entries in one operation

**Structure**:
```c
if (folio_test_large(folio)) {
    // Detect contiguous PTEs mapping same folio
    nr = folio_pte_batch(folio, pte, pteval, max_nr);
    
    // Process 'nr' PTEs together
    clear_flush_young_ptes(vma, addr, pte, nr);
} else {
    // Single PTE path
    ptep_clear_flush_young(vma, addr, pte);
}
```

**When to Use**:
- Large folio/page operations
- Contiguous memory regions
- When TLB flushing is expensive

**Benefits**:
- ✅ 33-75% faster (depending on architecture)
- ✅ Reduced TLB flush overhead
- ✅ Better memory access patterns

**Trade-offs**:
- ⚠️ Requires large folio support
- ⚠️ More edge cases (swap, userfaultfd)
- ⚠️ Architecture-specific optimization needed

**Examples**: `52e054f71840`, `07f440c23a19`

---

## Caching Patterns

### Pattern: Flag-Based Presence Tracking

**Intent**: Use flag in hot cache line to avoid loading rarely-used field

**Structure**:
```c
// In hot structure
struct foo {
    unsigned int flags;     // Hot cache line
    // ...
    struct rare *rare_ptr;  // Different cache line
};

// Access pattern
static inline struct rare *get_rare(struct foo *f)
{
    // Check flag first - avoids loading rare_ptr
    if (likely(!(smp_load_acquire(&f->flags) & HAS_RARE)))
        return NULL;
    
    return READ_ONCE(f->rare_ptr);  // Only if present
}
```

**When to Use**:
- Field is NULL/empty 99%+ of the time
- Field is in different cache line
- Fast path needs to know presence, not value

**Benefits**:
- ✅ 4-16% improvement (when applicable)
- ✅ Avoids false sharing
- ✅ Reduces cache line loads

**Trade-offs**:
- ⚠️ Performance is alignment-dependent
- ⚠️ Requires memory ordering discipline
- ⚠️ Initialization more complex

**Examples**: `887e97745ec3` (file locks)

---

### Pattern: Explicit Freelist Placement

**Intent**: Provide explicit location for allocator metadata

**Structure**:
```c
struct my_object {
    // ... active fields ...
    
    union {
        struct rcu_head rcu;    // Used during free
        freeptr_t freelist;     // Used when in freelist
    };
    
    // ... more fields ...
};
```

**When to Use**:
- SLAB_TYPESAFE_BY_RCU caches
- Object size near cache line boundary
- Want to pack more objects per slab

**Benefits**:
- ✅ ~8% density improvement (13 vs 12 per slab)
- ✅ Saves one cache line per object
- ✅ Better memory efficiency

**Trade-offs**:
- ⚠️ Requires SLUB internals knowledge
- ⚠️ Must validate union safety
- ⚠️ Not applicable to all structures

**Examples**: `ed9b70040d7b` (TCP sockets)

---

### Pattern: Per-CPU Data Structures

**Intent**: Eliminate sharing by giving each CPU its own copy

**Structure**:
```c
struct per_cpu_data {
    unsigned long value;
    // ...
} ____cacheline_aligned_in_smp;

DEFINE_PER_CPU(struct per_cpu_data, my_data);

// Access without locks
void update(unsigned long new_val)
{
    __this_cpu_write(my_data.value, new_val);
}
```

**When to Use**:
- High-frequency updates
- Read-mostly with occasional writes
- Lock contention identified in profiling

**Benefits**:
- ✅ Eliminates lock contention
- ✅ Perfect cache locality
- ✅ Scales linearly with CPUs

**Trade-offs**:
- ⚠️ More memory usage (per-CPU copies)
- ⚠️ Aggregation requires iteration
- ⚠️ Migration complexity

**Examples**: `56180dd20c19` (futex), MMCID

---

## Lock Reduction Patterns

### Pattern: Trylock for Remote Resources

**Intent**: Don't wait for locks on remote NUMA nodes

**Structure**:
```c
unsigned long flags;

if (is_local_resource(resource))
    spin_lock_irqsave(&lock, flags);
else if (!spin_trylock_irqsave(&lock, flags))
    return fallback_action();  // Don't wait

// ... critical section ...

spin_unlock_irqrestore(&lock, flags);
```

**When to Use**:
- NUMA systems
- Cross-node resource access
- Lock contention identified

**Benefits**:
- ✅ Reduces cross-NUMA contention
- ✅ Prevents remote CPU stalling
- ✅ Better overall throughput

**Trade-offs**:
- ⚠️ May allocate more resources
- ⚠️ Increases fragmentation
- ⚠️ More complex control flow

**Examples**: `40fd0acc45d0` (SLUB)

---

### Pattern: Single Lock Acquisition

**Intent**: Take lock once for multiple related operations

**Structure**:
```c
// BEFORE: Multiple lock/unlock cycles
for_each_item(item) {
    lock();
    process(item);
    unlock();
}

// AFTER: Single lock for all
lock();
for_each_item(item) {
    process(item);  // All under one lock
}
unlock();
```

**When to Use**:
- Related operations on same data
- Individual operations are fast
- Lock acquisition is expensive

**Benefits**:
- ✅ 10%+ improvement typical
- ✅ Reduces lock overhead
- ✅ Better cache behavior

**Trade-offs**:
- ⚠️ Longer critical section
- ⚠️ More complex error handling
- ⚠️ May need retry logic

**Examples**: `6d864a1b1825` (PID allocation)

---

### Pattern: Lock-Free Read Path

**Intent**: Avoid locks for common read operations

**Structure**:
```c
// Reader
value = READ_ONCE(shared_data);
// Use value (may be stale but safe)

// Writer (rare)
lock();
WRITE_ONCE(shared_data, new_value);
unlock();
```

**When to Use**:
- Read-heavy workload (99%+ reads)
- Stale data is acceptable for readers
- Can use memory ordering primitives

**Benefits**:
- ✅ Readers never block
- ✅ Scales perfectly for reads
- ✅ Minimal overhead

**Trade-offs**:
- ⚠️ Requires careful correctness reasoning
- ⚠️ Readers may see stale data
- ⚠️ Memory ordering complexity

**Examples**: MMCID mode reading

---

## Fast Path Patterns

### Pattern: Likely/Unlikely Hints

**Intent**: Guide compiler branch prediction

**Structure**:
```c
// Common case optimization
if (likely(common_condition)) {
    fast_path();
} else {
    slow_path();
}

// Error handling
if (unlikely(error_condition)) {
    handle_error();
}
return success;
```

**When to Use**:
- Hot paths where profiling confirms prediction
- Clear common case vs exceptional case
- Branch mispredictions identified

**Benefits**:
- ✅ 1-5% improvement on hot paths
- ✅ Better instruction cache usage
- ✅ Helps branch predictor

**Trade-offs**:
- ⚠️ Overuse clutters code
- ⚠️ Wrong hints hurt performance
- ⚠️ Behavior may change over time

**Examples**: Throughout all optimizations

---

### Pattern: Architecture-Specific Overrides

**Intent**: Generic baseline with platform-specific optimizations

**Structure**:
```c
// Generic implementation (include/linux/foo.h)
#ifndef arch_specific_operation
static inline int arch_specific_operation(args)
{
    // Baseline implementation
    return generic_slow_path(args);
}
#endif

// Architecture override (arch/arm64/include/asm/foo.h)
#define arch_specific_operation arch_optimized_version
static inline int arch_optimized_version(args)
{
    // Fast path for common case
    if (likely(can_use_fast_path(args)))
        return arm64_fast_path(args);
    
    // Fall back to baseline
    return generic_slow_path(args);
}
```

**When to Use**:
- Operations with architecture-specific optimization potential
- TLB, cache, or instruction-set specific features
- Baseline provides correctness, overrides provide speed

**Benefits**:
- ✅ 2-3x improvement possible (ARM64 folios)
- ✅ Leverages platform features
- ✅ Generic code still works

**Trade-offs**:
- ⚠️ Maintenance burden multiplies
- ⚠️ Testing across all architectures
- ⚠️ Can hide performance issues

**Examples**: `07f440c23a19` (clear_flush_young_ptes)

---

## Data Structure Patterns

### Pattern: List-Based User Tracking

**Intent**: Track relationships with lists instead of searching

**Structure**:
```c
// Instead of: for_each_task(t) if (t->mm == target_mm)

struct task_struct {
    struct hlist_node mm_user;  // Link to mm's user list
};

struct mm_struct {
    struct hlist_head users;    // Tasks using this mm
};

// Iterate only relevant tasks
hlist_for_each_entry(task, &mm->users, mm_user) {
    // Process only tasks using this mm
}
```

**When to Use**:
- Need to find all users of a resource
- Full system scan is expensive
- Relationship is 1:N

**Benefits**:
- ✅ O(users) instead of O(all_tasks)
- ✅ Eliminates irrelevant cache line touches
- ✅ 20-30% reduction in overhead

**Trade-offs**:
- ⚠️ Extra pointer per task (8 bytes)
- ⚠️ Must maintain list on changes
- ⚠️ More complex cleanup

**Examples**: `192d852129b1` (MMCID)

---

### Pattern: Transitional State Optimization

**Intent**: Keep state during transitions to avoid re-acquisition

**Structure**:
```c
// Check if transition completed
state = READ_ONCE(object->state);

if (!in_transition(state)) {
    // Transition done - keep resource
    transfer_ownership(resource);
} else {
    // Still transitioning - drop resource
    release_resource(resource);
}
```

**When to Use**:
- State machines with transitions
- Resource acquisition is expensive
- Transition timing is variable

**Benefits**:
- ✅ 30% fewer operations in transitions
- ✅ Increased fast-path utilization
- ✅ Lower latency

**Trade-offs**:
- ⚠️ Racy reads (requires justification)
- ⚠️ More complex state machine
- ⚠️ Subtle correctness reasoning

**Examples**: `4463c7aa11a6` (MMCID transitional CID)

---

## Scheduler-Specific Patterns

### Pattern: Deadline-Aware Selection

**Intent**: Check eligibility before promoting task

**Structure**:
```c
struct task_struct *pick_next_task(struct rq *rq)
{
    // Check buddy candidate
    if (has_buddy && eligible(buddy)) {
        return buddy;  // Only if eligible
    }
    
    // Fall back to normal selection
    return pick_by_deadline(rq);
}
```

**When to Use**:
- EEVDF or deadline-based scheduling
- Want to maintain fairness
- Buddy/hint-based optimizations

**Benefits**:
- ✅ 44% throughput improvement
- ✅ 89% latency improvement (tail)
- ✅ Maintains fairness

**Trade-offs**:
- ⚠️ More complex selection logic
- ⚠️ May reduce buddy effectiveness
- ⚠️ Harder to reason about

**Examples**: `e837456fdca8` (NEXT_BUDDY)

---

### Pattern: Throttled Hint Processing

**Intent**: Treat hints as suggestions, throttle abuse

**Structure**:
```c
if (hint_provided) {
    if (exceeds_budget(task)) {
        // Throttle: ignore hint
        return normal_processing(task);
    }
    
    // Honor hint
    return hint_processing(task);
}
```

**When to Use**:
- Hints/flags that are often violated
- Need to prevent abuse
- Want optimization without unfairness

**Benefits**:
- ✅ Better fairness
- ✅ Prevents pathological cases
- ✅ Still gets optimization benefit

**Trade-offs**:
- ⚠️ Runtime tracking overhead
- ⚠️ More complex decision logic
- ⚠️ Unpredictable behavior

**Examples**: WF_SYNC throttling

---

## Anti-Patterns (Avoid)

### ❌ Racy Reads Without Documentation

```c
// BAD: No explanation why racy read is safe
value = object->field;
if (value > 0) {
    // ... use value
}

// GOOD: Documented racy read
// Safe because: <detailed explanation of invariants>
value = READ_ONCE(object->field);
if (value > 0) {
    // ...
}
```

---

### ❌ Optimization Without Measurement

```c
// BAD: Assume this will be faster
inline void foo() { /* complex optimization */ }

// GOOD: Measure before and after
// Benchmark: baseline=100ns, optimized=95ns (+5%)
inline void foo() { /* simple optimization */ }
```

---

### ❌ Complex Error Paths in Hot Code

```c
// BAD: Complicated retry logic in hot path
if (failure && !retried && other_condition && ...) {
    // Complex state machine
}

// GOOD: Simple fast path, complex slow path
if (likely(success)) {
    return fast_path();
}
return complex_slow_path();  // Cold code
```

---

### ❌ Over-Optimization of Rare Cases

```c
// BAD: Optimize for rare error case
if (unlikely(error_case)) {
    // Lots of optimization effort here
}

// GOOD: Focus on common case
if (likely(common_case)) {
    // Optimize this path
}
handle_error();  // Simple error handling
```

---

## Pattern Selection Guide

### Choose Batching When:
- ✅ Processing collections of similar items
- ✅ Setup/teardown cost is significant
- ✅ Items can be processed independently
- ❌ Don't use if: Items are usually single, or have many edge cases

### Choose Caching When:
- ✅ Same data accessed repeatedly
- ✅ Computation is expensive
- ✅ Staleness is acceptable
- ❌ Don't use if: Data changes frequently, or memory is constrained

### Choose Lock Reduction When:
- ✅ Lock contention identified in profiling
- ✅ Can split data or use per-CPU
- ✅ Correctness can be maintained
- ❌ Don't use if: No contention, or makes correctness unclear

### Choose Fast Path When:
- ✅ 99%+ of calls take same path
- ✅ Fast path is significantly simpler
- ✅ Profiling confirms benefit
- ❌ Don't use if: Cases are 50/50, or adds too much code

---

## Measurement Checklist

Before declaring an optimization successful:

- [ ] Measured on multiple hardware configurations
- [ ] Tested across multiple reboots (alignment variance)
- [ ] Profiled both fast and slow paths
- [ ] Checked for regression in related workloads
- [ ] Measured tail latency, not just average
- [ ] Verified correctness under stress testing
- [ ] Documented why optimization works
- [ ] Identified and documented trade-offs

---

## Common Pitfalls

1. **Alignment Dependency**: File lock optimization varied 4-16% based on alignment
   - **Fix**: Test across multiple runs, document variance

2. **Assuming API Contracts Hold**: WF_SYNC is violated frequently
   - **Fix**: Design for reality, not documentation

3. **Over-Engineering Error Paths**: PID retry logic is complex
   - **Fix**: Keep error handling simple

4. **Missing Edge Cases**: Folio batching doesn't work with userfaultfd
   - **Fix**: Document limitations clearly

5. **Platform Assumptions**: Generic code gets 33%, ARM64 gets 75%
   - **Fix**: Provide generic fallback, encourage arch-specific

---

## Further Reading

- **Full analysis**: `code_pattern_analysis.md`
- **Subsystem breakdown**: `subsystem_patterns.md`
- **Commit summary**: `performance_commits_summary_2025-2026.md`
- **Quick reference**: `quick_reference.md`

---

**Last Updated**: April 1, 2026  
**Pattern Count**: 15 core patterns + anti-patterns
