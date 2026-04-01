# Performance Investigation Index

**Quick Navigation Guide**  
**Last Updated**: April 1, 2026

---

## I Need To...

### Understand What Changed
→ **Start here**: `quick_reference.md`  
→ **Then read**: `performance_commits_summary_2025-2026.md`

### Learn Implementation Techniques
→ **Start here**: `code_pattern_analysis.md`  
→ **Reference**: `pattern_catalog.md`

### Work on Specific Subsystem
→ **Go to**: `subsystem_patterns.md`  
→ **Find your subsystem**: mm/, sched/, net/, block/, fs/

### Find a Specific Pattern
→ **Quick lookup**: `pattern_catalog.md`  
→ **Detailed analysis**: `code_pattern_analysis.md`

### Find Optimization Opportunities
→ **Go to**: `optimization_opportunities.md`  
→ **See**: Bad patterns in current code with line numbers

### Decide If I Should Upgrade
→ **Read**: `quick_reference.md` - "Quick Decision Matrix"

### Benchmark My System
→ **Read**: `quick_reference.md` - "Benchmarks to Run"

### Understand Trade-offs
→ **Read**: `code_pattern_analysis.md` - "Bad Patterns / Trade-offs"

---

## Documents by Size

| Document | Size | Time to Read | Purpose |
|----------|------|--------------|---------|
| `quick_reference.md` | 5.3 KB | 5-10 min | Fast overview |
| `README.md` | 7.9 KB | 10 min | How to use these docs |
| `pattern_catalog.md` | 15 KB | 20-30 min | Pattern reference |
| `subsystem_patterns.md` | 18 KB | 30-40 min | Subsystem-specific |
| `performance_commits_summary_2025-2026.md` | 26 KB | 45-60 min | Full commit analysis |
| `code_pattern_analysis.md` | 30 KB | 60-90 min | Deep code dive |
| `optimization_opportunities.md` | 40 KB | 90-120 min | Current code opportunities |

---

## Documents by Audience

### System Administrators
1. `quick_reference.md` - Understand changes, decide upgrade
2. `performance_commits_summary_2025-2026.md` (sections 10-11) - Recommendations

### Application Developers
1. `quick_reference.md` - Understand impact
2. `performance_commits_summary_2025-2026.md` (section 12) - Recommendations

### Performance Engineers
1. `quick_reference.md` - Quick wins
2. `performance_commits_summary_2025-2026.md` - Full analysis
3. `code_pattern_analysis.md` - Implementation details
4. All other docs - Deep dive

### Kernel Developers
1. `optimization_opportunities.md` - **START HERE** for fixing current code
2. `code_pattern_analysis.md` - Learn techniques from past optimizations
3. `pattern_catalog.md` - Reference while coding
4. `subsystem_patterns.md` - Your subsystem
5. `performance_commits_summary_2025-2026.md` - Context

### Maintainers
1. `optimization_opportunities.md` - Concrete fixes for your subsystem
2. `subsystem_patterns.md` - Your subsystem section
3. `code_pattern_analysis.md` - Pattern details
4. `pattern_catalog.md` - Anti-patterns to review

### Management
1. `quick_reference.md` - Business impact
2. `performance_commits_summary_2025-2026.md` (Executive Summary) - Strategic view

---

## Key Findings Quick Access

### Top 3 Performance Wins
**Location**: `quick_reference.md` - "Top Performance Wins"

- 🥇 75% faster memory reclaim (large folios)
- 🥈 89.7% better scheduler latency
- 🥉 44.7% faster file server throughput

---

### Pattern Taxonomy
**Location**: `code_pattern_analysis.md` - "Pattern Taxonomy"

7 pattern categories:
1. Batching Patterns
2. Caching Patterns
3. Lock Reduction Patterns
4. Data Structure Patterns
5. Fast Path Patterns
6. Per-CPU Patterns
7. Memory Layout Patterns

---

### Pattern Catalog (15 Patterns)
**Location**: `pattern_catalog.md` - Full catalog

**Quick Lookup**:
- Batching: PTE batch operations, batch with early exit
- Caching: Flag-based tracking, explicit freelist, per-CPU
- Locking: Trylock for remote, single acquisition, lock-free read
- Fast Path: Likely/unlikely hints, arch-specific overrides
- Data Structure: List-based tracking, transitional state
- Scheduler: Deadline-aware, throttled hints
- Anti-patterns: 4 patterns to avoid

---

### Subsystem Breakdown
**Location**: `subsystem_patterns.md` - All subsystems

- Memory Management (mm/)
- Scheduler (kernel/sched/)
- Networking (net/)
- Block Layer (block/)
- Filesystems (fs/)
- Locking Infrastructure
- Cross-Subsystem Patterns

---

### Commit References
**Location**: `performance_commits_summary_2025-2026.md` - Appendix A

All key commits with hashes organized by subsystem.

**How to examine**:
```bash
git show <commit-hash>
```

---

## Reading Paths

### Path 1: Quick Understanding (15 minutes)
1. `quick_reference.md` - Read entire document
2. `README.md` - Skim "Key Findings Summary"
3. Done - you understand main changes

---

### Path 2: Technical Overview (1 hour)
1. `quick_reference.md` - Read entire document
2. `performance_commits_summary_2025-2026.md`:
   - Executive Summary
   - Sections 1-5 (subsystems)
   - Section 9 (quantitative summary)
3. `pattern_catalog.md` - Skim pattern names
4. Done - you understand techniques used

---

### Path 3: Implementation Deep Dive (3 hours)
1. `quick_reference.md` - Quick context
2. `code_pattern_analysis.md` - Read fully
3. `pattern_catalog.md` - Study relevant patterns
4. `subsystem_patterns.md` - Your subsystem section
5. Examine specific commits with git
6. Done - you can implement similar optimizations

---

### Path 4: Subsystem-Specific (1 hour)
1. `subsystem_patterns.md` - Your subsystem section
2. `pattern_catalog.md` - Patterns used in your subsystem
3. `code_pattern_analysis.md` - Relevant subsystem section
4. Git examine specific commits
5. Done - you understand your subsystem's optimizations

---

## Pattern Learning Path

### Beginner: Learn One Pattern
1. Choose from `pattern_catalog.md`
2. Read pattern description
3. See example in `code_pattern_analysis.md`
4. Examine commit: `git show <hash>`
5. Try applying to your code

**Recommended first patterns**:
- Batch with Early Exit (simple, big impact)
- Likely/Unlikely Hints (easy to apply)
- Flag-Based Tracking (common need)

---

### Intermediate: Learn Pattern Category
1. Choose category from `code_pattern_analysis.md` - "Pattern Taxonomy"
2. Read all patterns in category
3. Study examples in `subsystem_patterns.md`
4. Compare implementations across subsystems
5. Identify where to apply in your code

**Recommended categories**:
- Batching Patterns (highest impact)
- Lock Reduction Patterns (scalability)
- Fast Path Patterns (common need)

---

### Advanced: Master All Patterns
1. Read `code_pattern_analysis.md` fully
2. Study `pattern_catalog.md` as reference
3. Review `subsystem_patterns.md` for all subsystems
4. Examine commits for each pattern
5. Understand trade-offs and anti-patterns
6. Apply systematically to your subsystem

---

## Search Guide

### Find By Keyword

**"batching"**:
- `code_pattern_analysis.md` - Batching Patterns section
- `pattern_catalog.md` - Batch patterns
- `subsystem_patterns.md` - MM section (folio batching)

**"lock"** / **"contention"**:
- `code_pattern_analysis.md` - Lock Reduction Patterns
- `pattern_catalog.md` - Lock patterns
- `subsystem_patterns.md` - Locking Infrastructure

**"cache"**:
- `code_pattern_analysis.md` - Caching Patterns, Cache-Line Awareness
- `pattern_catalog.md` - Caching patterns
- `subsystem_patterns.md` - Cross-Subsystem (cache awareness)

**"per-CPU"**:
- `code_pattern_analysis.md` - Per-CPU Patterns
- `pattern_catalog.md` - Per-CPU pattern
- `subsystem_patterns.md` - Cross-Subsystem (per-CPU)

**"scheduler"**:
- `subsystem_patterns.md` - Scheduler section
- `code_pattern_analysis.md` - Scheduler section
- `pattern_catalog.md` - Scheduler-specific patterns

**"memory"** / **"mm"**:
- `subsystem_patterns.md` - Memory Management section
- `code_pattern_analysis.md` - Memory Management section
- `pattern_catalog.md` - Multiple patterns (batching, caching)

---

## Git Command Reference

All documents reference commits. Here's how to examine them:

### View Commit
```bash
git show <commit-hash>
```

### View Specific File in Commit
```bash
git show <commit-hash>:path/to/file
```

### Find Commit in History
```bash
git log --all --grep="<search-term>"
```

### Check If Commit in Your Branch
```bash
git branch --contains <commit-hash>
```

### Show Commit with Context
```bash
git show -p <commit-hash>
```

---

## Example Workflows

### Workflow: "I want to optimize memory allocation"

1. Read `subsystem_patterns.md` - Memory Management section
2. Note patterns used: Batching, Trylock for remote, Explicit freelist
3. Read `pattern_catalog.md` - Study these patterns
4. Read `code_pattern_analysis.md` - See implementations
5. Examine commits: `40fd0acc45d0` (SLUB trylock)
6. Apply similar techniques to your allocator

---

### Workflow: "I found lock contention in profiling"

1. Read `pattern_catalog.md` - Lock Reduction Patterns
2. Choose applicable pattern (trylock, per-CPU, single acquisition)
3. Read `code_pattern_analysis.md` - Pattern details
4. Check `subsystem_patterns.md` - See if similar case exists
5. Examine relevant commits
6. Implement and measure

---

### Workflow: "I want to optimize scheduler"

1. Read `subsystem_patterns.md` - Scheduler section
2. Understand EEVDF changes and MMCID optimizations
3. Read `code_pattern_analysis.md` - Scheduler section
4. Study deadline-aware selection, WF_SYNC throttling
5. Examine `e837456fdca8` (NEXT_BUDDY)
6. Understand trade-offs (fairness variance)

---

### Workflow: "Should we upgrade to 7.0?"

1. Read `quick_reference.md` - "Quick Decision Matrix"
2. Match your workload to benefits
3. Check "Risk Assessment" section
4. Review "When to Update" priorities
5. Run suggested benchmarks
6. Make decision based on data

---

## FAQ

**Q: Which document should I read first?**  
A: `quick_reference.md` - It's only 5.3 KB and gives you the overview.

**Q: I want to understand the code - where?**  
A: `code_pattern_analysis.md` - Actual code examples and detailed analysis.

**Q: I'm working on the scheduler - where?**  
A: `subsystem_patterns.md` - Find "Scheduler (kernel/sched/)" section.

**Q: How do I find a specific pattern?**  
A: `pattern_catalog.md` - Organized by pattern type with quick lookup.

**Q: Are there patterns to avoid?**  
A: Yes - `pattern_catalog.md` has "Anti-Patterns" section, and `code_pattern_analysis.md` has "Bad Patterns / Trade-offs" for each subsystem.

**Q: How do I examine the actual commits?**  
A: Use `git show <commit-hash>` with hashes from the documents.

**Q: What's the single biggest win?**  
A: Large folio batching (75% faster) - see `code_pattern_analysis.md` MM section.

**Q: What pattern appears most often?**  
A: Batching - appears in MM, networking, block, scheduler.

---

## Contributing

To add your own analysis:

1. Examine additional commits
2. Add to appropriate document
3. Follow existing format
4. Include code examples
5. Measure performance impact
6. Document trade-offs

---

## Document Relationships

```
quick_reference.md ─────→ Fast overview
       │
       ├─→ performance_commits_summary_2025-2026.md ─→ Full context
       │
       └─→ code_pattern_analysis.md ─┬─→ Deep dive
                    │                 │
                    │                 └─→ Implementation details
                    │
                    ├─→ pattern_catalog.md ─→ Quick reference
                    │
                    └─→ subsystem_patterns.md ─→ Specific subsystems
```

---

**Start Here**: `quick_reference.md`  
**Questions?**: Read `README.md`  
**Deep Dive?**: `code_pattern_analysis.md`

---

**Last Updated**: April 1, 2026  
**Total Size**: ~112 KB across 6 documents  
**Time Investment**: 15 minutes (quick) to 3 hours (deep)
