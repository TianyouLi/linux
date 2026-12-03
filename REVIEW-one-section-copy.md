# The one-section copy: notes for review

Status: 2026-12-03. Notes for reviewing the patch below this file on this branch; they are not
part of the patch and are not sent with it (the patch is the commit `fs/namespace: publish a
copied mount tree in one mount_lock section`; this file is the commit above it).

| | Version |
|---|---|
| Patch | `fs/namespace: publish a copied mount tree in one mount_lock section`, the commit below this file's |
| Kernel base | the VFS tree's `vfs-7.5.mount`, `63fab288c315` (the branch Christian Brauner queues mount changes on for 7.5) |
| Earlier base, for the history | Linux 7.4-rc5, `fe6ff8d5d675` |
| Sandboxes | bubblewrap 0.11.2 (bundled with Codex) and 0.13.1 (latest); util-linux 2.37.4 `unshare` |
| Agents | Codex (codex-cli 0.163.0, a fresh bubblewrap sandbox per tool call); Claude Code with its sandbox on (sandbox-runtime 0.0.81) |
| Test tools | stress-ng 0.22.02 (static build), run as the kernel test robot runs it; `unshare` loops (both in appendix B) |

## 1. Where the problem comes from

AI coding agents run every shell command they issue (a "tool call") in a fresh sandbox, so that
the command can read the project but not change the rest of the system. Codex does it by default
and Claude Code when its sandbox is on; both use bubblewrap. A bubblewrap sandbox is built from
Linux namespaces, and in particular from a new **mount namespace**: a private copy of the host's
table of mounted filesystems. So every tool call creates a mount namespace, copies the host's
mount tree into it (twice, see section 3), and tears it down when the command exits.

In the kernel every mount namespace on the host shares two global locks:
- `namespace_sem`, a read-write semaphore. Creating, changing and tearing down any mount
  namespace takes it for writing, so those operations run one at a time on the whole host.
- `mount_lock`, a sequence lock (a spinlock plus a sequence count). Writers change the mount
  trees and the mount hash under it; lock-free readers (path walks crossing a mount) retry when
  the count changes.

With many agents on one machine (a hosted coding-agent service runs hundreds to thousands of
agents per virtual machine), tool calls queue behind each other on these locks while the CPUs
are mostly idle.

## 2. Is the problem real?

Yes:
- **Two independent reports**, both worked around in user space; the kernel locks were never
  changed:
  - [e2b-dev/runtime #3012](https://github.com/e2b-dev/runtime/issues/3012) (2026-06): sandbox set-up on a 512-core host went from 100 ms with one
    sandbox at a time to 1,063 ms with 100, serialised on `namespace_sem` in `copy_mnt_ns()`
    (kernel 6.6);
  - [tamnd/hivebox #183](https://github.com/tamnd/hivebox/issues/183) (2026-10): container creation slowed as the host's mount table grew to
    4,683 entries, from copying it under `namespace_sem`.
- **A benchmark replaying agent tool calls at a realistic pace** (agents thinking between calls
  as recorded traces do, 60 % of agents active): with 2,048 agents, about 370 sandboxes per second, every
  sandboxed call is 8 to 13 ms slower than alone and uses 39 % more kernel CPU; calls without a
  sandbox do not change.
- **Without any benchmark**: loops of `unshare -m true` (appendix B) show the same host-wide ceiling, about
  4,000 to 4,400 mount namespaces per second, reached by 32 loops with the host about 90 % idle.

Two caveats. The test machine is favourable: its mount table has about 35 entries, while container
hosts have hundreds to thousands, and every copy and teardown scales with that count. And the
back-to-back loops used for the analysis run about ten times faster than the realistic pace;
they show the mechanism, not a deployment.

**Which kernel has the problem.** The locks exist once per kernel, so what matters is the kernel
that creates the namespaces:

| Deployment | Kernel that creates the namespaces | Affected |
|---|---|---|
| hosted coding agents, many per virtual machine, often in containers | that virtual machine's | yes: the benchmark's case |
| a Kubernetes node running many pods | the node's | yes |
| one microVM per sandbox (E2B, Firecracker) | the host, which builds a jail for each microVM | yes: the E2B report |
| coding agents on a developer's machine | that machine, few agents | hardly |

## 3. The call chains

Notation: `>>` takes a host-wide lock, `<<` releases it. Function names are those of
`vfs-7.5.mount`; line numbers are left out because they move between trees.

### 3.1 One sandbox, from the agent to the kernel

```
──────────────────────────────── user space ────────────────────────────────
agent (Codex): one tool call
 └ codex-linux-sandbox → bwrap ... -- bash -c <command>        (twice per call: a preflight and the real one)
    bubblewrap 0.11.2, main():
     1  clone(CLONE_NEWNS | CLONE_NEWUSER | ...)       new mount namespace: copy of the whole tree
     2  mount(NULL, "/", MS_SLAVE | MS_REC)            cut propagation from the host
     3  mount("tmpfs", ...), pivot_root(...)           a new, empty root
     6  mount("/oldroot/", "/newroot/", MS_BIND | MS_REC)   second copy of the whole tree
     8  mount(..., MS_REMOUNT | MS_RDONLY), per submount
    10  umount2("oldroot", MNT_DETACH)                 the first copy goes away
    12  exec the command; its exit tears the namespace down
─────────────────────────────── kernel space ───────────────────────────────
 1  clone → copy_process → copy_namespaces → copy_mnt_ns → copy_tree       (3.2)
 6  mount → path_mount → do_loopback → __do_loopback → copy_tree           (3.2)
10  umount2 → path_umount → do_umount → umount_tree
12  exit → put_mnt_ns → umount_tree → namespace_unlock → final puts        (3.3)
```

So one sandbox takes `namespace_sem` for writing about ten times and copies the host's mount
tree twice (why twice, and why the first copy is detached: appendix A), and a Codex tool call
builds two sandboxes. Every copy goes through `copy_tree()`.
(Bubblewrap 0.13.1 does steps 7 and 8 with the new mount API, but still copies the tree twice.)

### 3.2 The copy, before the patch

```
copy_mnt_ns()                                   (or __do_loopback(), propagate_mnt())
>> guard(namespace_excl)                        namespace_sem for write, held to the end
   copy_tree(src_root, dentry, flag)
    ├ clone_mnt(src_root)                       the root of the copy
    │  ├ alloc_vfsmnt()                         struct mount, mount ID, per-CPU counters (all possible CPUs)
    │  └ setup_mnt()
>> │      guard(mount_locked_reader)            mount_lock: add the clone to its superblock's list
<< │
    └ for each mount below, N - 1 of them:
       ├ clone_mnt()                            as above, mount_lock once
>>     ├ lock_mount_hash()                      mount_lock for write
       │  copy MNT_LOCKED; join the expiry list (automounts); attach_mnt(): link to its parent, hash it
<<     └ unlock_mount_hash()
<< namespace_unlock()
```

A copy of an N-mount tree takes `mount_lock` 2N - 1 times, all while holding `namespace_sem`: N
times as a locked reader to add each clone to its superblock's list, N - 1 times as a writer to
attach each clone below the root (the root is attached by the caller). A locked reader
(`read_seqlock_excl()`) takes the same spinlock exclusively, only without changing the sequence
count, so each of the 2N - 1 acquisitions queues for the same lock. For a 35-mount tree: 69.

### 3.3 The teardown, the other side of the contention

```
put_mnt_ns()                                    the last task of the namespace exits
>> guard(namespace_excl); guard(mount_writer)
   umount_tree(ns->root)                        detach every mount
<< namespace_unlock()                           up_write first, then:
    └ the final put of each unmounted mount
>>     under mount_lock: mnt_get_count() sums the mount's per-CPU counters over all possible CPUs;
<<     if nothing else holds it, finish it off   (vfs-7.5.mount: up to 16 such mounts per hold)
```

The final puts are the main holders of `mount_lock` while namespaces are created and destroyed:
on 7.4-rc5, 128 of the 141 µs per namespace that the lock is held.
Since `7eb84d54fac5` each sum covers two per-CPU counters, which made them longer.

## 4. Where the time goes

### 4.1 How a teardown delays a copy, in the code

Two tasks, in two different mount namespaces. Task A is the last task of namespace X and exits;
task B creates namespace Y (an `unshare`, or the `clone` of a new sandbox).

```
Task A: tears down namespace X                    Task B: creates namespace Y
──────────────────────────────────────            ──────────────────────────────────────
put_mnt_ns(X)
>> guard(namespace_excl)      namespace_sem       (B waits in down_write(&namespace_sem))
>> guard(mount_writer)        mount_lock
   umount_tree(X->root)       detach every mount, queue them on `unmounted`
<< mount_writer released
<< namespace_unlock()
     up_write(&namespace_sem)  ───────────────►  copy_mnt_ns(Y)
     mntput_unmounted(&head)                      >> guard(namespace_excl)   B now holds namespace_sem
       loop, 16 mounts per hold:                     copy_tree()
>>       lock_mount_hash()     ◄─── contended ───►     clone_mnt() → setup_mnt()
           mntput_unheld():                       >>      guard(mount_locked_reader)   spins on mount_lock
             mnt_get_count()   sum over all CPUs      lock_mount_hash()             spins again, to attach
             mntput_final_locked()                 ... 2N - 1 times for an N-mount tree
<<       unlock_mount_hash()
       held mounts: synchronize_rcu_expedited(),
       then mntput() → mntput_no_expire_slowpath():
>>       lock_mount_hash(); mnt_get_count(); ...
<<       unlock_mount_hash()
                                                  << namespace_unlock()      only now can the next
                                                                             namespace operation run
```

The order is what couples them:
- `namespace_unlock()` releases `namespace_sem` **before** the final puts
  (`up_write(&namespace_sem)`, then `mntput_unmounted()`). A's puts run outside `namespace_sem`,
  so they overlap with B's copy; with many namespaces exiting, several such tasks put their
  mounts at the same time.
- The final puts and the copy meet only on `mount_lock`. A holds it for the sum over all CPUs in
  `mnt_get_count()` (two per-CPU counters since `7eb84d54fac5`), for up to 16 mounts per hold on
  `vfs-7.5.mount`, one mount per hold before.
- B takes `mount_lock` 2N - 1 times **while it holds `namespace_sem`**: each time a teardown holds
  `mount_lock`, B spins, and every other task that wants `namespace_sem` (another copy, another
  `put_mnt_ns()`, every mount call of a sandbox being built) waits in `down_write()` behind B.
  Time the teardowns spend in `mount_lock`, outside `namespace_sem`, is turned into
  `namespace_sem` hold time through the copier.
- `guard(mount_locked_reader)` is no cheaper for B than `lock_mount_hash()`: both take the same
  spinlock exclusively (the reader only leaves the sequence count alone).

With the patch, B takes `mount_lock` once per copy, in `publish_copy()`, so it can be caught
behind a teardown once instead of 2N - 1 times.

### 4.2 Measured

Measured by sampling only (no probes), 32 loops creating and destroying namespaces, per namespace
(7.4-rc5):

| | |
|---|---|
| `mount_lock` held | 141 µs; busy 46 % of the time |
| — by teardown's final puts | 128 µs |
| — by the copy (69 acquisitions for a 35-mount tree) | 4.3 µs |
| the copier waiting for `mount_lock` while it holds `namespace_sem` | 107 µs |

The copy itself holds `mount_lock` for very little; it waits, 69 times per namespace, behind other
namespaces' final puts, and while it waits it still holds `namespace_sem`, so every other task
that wants to create, change or tear down a mount namespace waits behind it. A wait also costs
several times a hold, although the lock is not saturated: handing the lock (its cache line, the
queue nodes, the sequence count) from CPU to CPU and socket to socket is expensive. So the
number of acquisitions matters as much as their length.

Measured with copies and teardowns driven separately at set rates (a small tool of our own), at
3,100 of each per second, the copier waits for `mount_lock` 44 µs per namespace on 7.4-rc5 and
34 µs on `vfs-7.5.mount`.

## 5. The change

### 5.1 What it does

```
copy_tree(src_root, dentry, flag)
>> (namespace_sem for write, held by the caller; now asserted)
   dst_root = __clone_mnt(src_root)              no lock: the clone is private
   err = make_copy(dst_root, src_root, flag, &pending)
    └ for each mount below:
       __clone_mnt()                             no lock
       copy MNT_LOCKED (READ_ONCE: the original's flags may be rewritten, never MNT_LOCKED)
       remember where it goes: mnt_parent, mnt_mp; queue it on pending (through mnt_child)
       copy_expiry(): join the original's expiry list (automounts only, takes mount_lock)
   a single mount and no error:
>>    guard(mount_locked_reader)                 as clone_mnt() does: add it to its superblock's list
   otherwise:
>>    guard(mount_writer)                        one mount_lock section
      publish_copy(): add every clone to its superblock's list and attach it, in cloning order;
                      on an error, umount_tree() takes the published copy apart in the same section
<<
```

`clone_mnt()` keeps its behaviour for its other callers (`__clone_mnt()` plus adding the clone to
its superblock's list). The copy of an N-mount tree now takes `mount_lock` once instead of
2N - 1 times; the lists end up exactly as before (same clones, same order on the superblock's
list, the parent's list and the mount hash).

### 5.2 Why this change, and not another

- **It removes the copier's waits at their source.** The copy does not need `mount_lock` for most
  of what it did under it: until the tree is published nobody else can reach the clones. One
  section is enough to make the whole tree visible at once.
- **It is local.** One function (`copy_tree()`) and its helpers in one file; no new lock, no
  change to the teardown, to the final put's protocol, or to any user-visible behaviour.
- **What was considered and not taken:**
  - *Allocating the copied tree's per-CPU counters in bulk* (tried first, 2026-10): +14 to +16 %
    namespaces per second, but it shortened the copy's own work while the main cause at the
    target load is the wait behind teardown; abandoned 2026-11-30.
  - *Batching the final puts* (several mounts per `mount_lock` section): teardown cheaper by up to
    17 %, but the copier's one acquisition then waits behind a whole batch (−4 to −10 % when each
    namespace is created and destroyed in turn), and giving way to waiters undoes the batching,
    since most waiters are other final puts. Upstream `vfs-7.5.mount` now batches the unheld
    mounts (16 per hold); the patch's gain is measured with that in place.
  - *Splitting `namespace_sem` per namespace*: propagation between peer groups crosses
    namespaces; a much larger change that needs the maintainers' agreement.
  - *Empty mount namespaces, `OPEN_TREE_NAMESPACE`* (mainline since 7.0): they avoid the copy,
    but they are a user-space change in the sandboxes, which we do not own; bubblewrap does not
    use them yet.

### 5.3 Why it is safe

Until `publish_copy()`, the clones are reachable only from `copy_tree()`, which holds
`namespace_sem` for write throughout (every caller does: `copy_mnt_ns()`, `do_loopback()`,
`get_detached_copy()`, `create_new_namespace()`, propagation from `attach_recursive_mnt()`):
- they are in no namespace, so `statmount()`, `listmount()` and `/proc/*/mountinfo` cannot see
  them, and nothing looks them up by ID;
- they are not hashed, so no path walk reaches them;
- the only other ways in are the originals' peer groups, which are protected by `namespace_sem`
  (`Documentation/filesystems/sharedsubtree.rst`), and, for automounts, an expiry list, which
  already holds mounts that are not mounted yet (an automount is put on it before it is attached)
  and whose walker skips them;
- a clone not yet on its superblock's list cannot hide a writer from
  `sb_prepare_remount_readonly()`, as it has no users yet, nor let its superblock go away, as it
  holds an active reference (`s_active`).

A copy of a single mount, which propagation makes for every mount added under a shared mount,
takes `mount_lock` exactly as before (as a locked reader, without changing the sequence count).

Checked (QEMU, debug builds with KASAN, lockdep, list debugging and fault injection, on the base
and the patch): namespace, propagation and recursive-bind trees; every allocation failing in turn
(fail-nth, several hundred failed copies per run); statmount, listmount and read-only remounts
racing the copies; 200 bubblewrap sandboxes; stress-ng; no kernel report. The mount-area kernel
selftests (104 tests) give identical results on base and patch.

## 6. Results

The commit message's numbers: the final code (`7.4.0-rc1-v75final-gnr+`) against `vfs-7.5.mount`
(`7.4.0-rc1-v75base-gnr+`) on a two-socket Xeon 6767P (256 CPUs; cores at 3.0 GHz and uncore at
2.2 GHz, both fixed; idle states up to C1; SELinux off), 34 mounts, cold boots interleaved, means
over boots (of five rounds of 10 s each for the loops, of medians of three runs for stress-ng):

| | base | patch | | over every pairing of boots |
|---|---|---|---|---|
| `unshare -m true`, 1 loop, per second | 706 | 703 | unchanged | −3.9 to +1.6 % |
| — 8 loops | 2,003 | 2,056 | +3 % | +0.7 to +4.0 % |
| — 32 loops | 1,897 | 2,198 | **+16 %** | +7.7 to +28.0 % |
| — 128 loops | 1,807 | 2,177 | **+21 %** | +5.5 to +36.3 % |
| — 256 loops | 1,797 | 2,247 | **+25 %** | +10.9 to +37.4 % |
| stress-ng `unshare`, per second | 72.2 | 83.1 | **+15 %** | +11.9 to +18.5 % |
| stress-ng `clone` | 1,430 | 1,743 | **+22 %** | +20.7 to +23.2 % |
| stress-ng `umount` | 3,212 | 3,136 | −2 %, code placement (section 7) | −3.8 to −1.0 % |

Three boots per kernel for the loops, two for stress-ng; statmount was not run there. The uncore
must be fixed: left to the firmware, it sat at its 1.2 GHz floor (the CPUs are about 3 % busy) and
the gains were +7 to +9 %. Boots of the same kernel differ by up to 15 % from 32 loops up
(cross-socket traffic), so the comparison is over boots, not within one.

On a two-socket Xeon Platinum 8380 (160 CPUs), one cold boot per kernel, medians of three runs:

| | base | patch | |
|---|---|---|---|
| `unshare -m true`, 1 loop, per second | 1,036 | 1,043 | +1 % |
| — 8 loops | 4,005 | 4,066 | +2 % |
| — 32 loops | 4,374 | 5,080 | **+16 %** |
| — 128 loops | 4,016 | 4,707 | **+17 %** |
| stress-ng `unshare`, per second | 145.7 | 171.3 | **+18 %** |
| stress-ng `clone` | 2,592 | 2,767 | +7 % |
| stress-ng `umount` | 3,283 / 3,273 / 3,297 | 3,206 / 3,209 / 3,233 | −2 %, as much as a control that only moves the code (section 7) |
| stress-ng `statmount` | 24,274 / 23,397 | 22,945 | within the base's own 3.6 % between boots |

Open-loop measurements (copies and teardowns at set rates, with the same small tool; not in the commit message):
the copier's wait for `mount_lock` falls from 34 to 4.6 µs per namespace; created and destroyed
back to back, 28 % more namespaces per second.

On 7.4-rc5 (before upstream batched the final puts) the same change gave +35 % on the loops at
32 and 128, and +8 to +11 % on stress-ng `unshare` and `clone`.

## 7. Open points

- **stress-ng `umount` −2 %: settled, code placement.** Real and consistent (four pairs of boots),
  but a control kernel with no change in behaviour, the base plus an unused function of 832 bytes
  at the end of `fs/namespace.c`, which moves the code after that file as the patch does, is
  −2.0 % (base 3,287, control 3,221, patch 3,231 per second). stress-ng `umount` is serialised by
  `namespace_sem` (86 % of its cycles wait for it), so the holder's speed is the throughput, and
  the holder's code is sensitive to where it sits; the profiles show the same mix of code on all
  three kernels, uniformly slower on the control and the patch.
- **The base's long waits** under stress-ng `unshare` (minutes on 7.4-rc5, about 100 s on
  `vfs-7.5.mount`): mainline behaviour, on the teardown side; to be looked at separately.
- **A realistic mount table** (hundreds to thousands of mounts, as on container hosts) has not
  been measured; the copy's cost and the patch's gain both grow with it.
- **Not yet posted**: no mailing list has seen this patch yet.

## Appendix A. Why a bubblewrap sandbox copies the mount tree twice

**The first copy comes with the namespace.** A new mount namespace is made by `clone()` or
`unshare()` with `CLONE_NEWNS`, and that copies the caller's whole mount table into it
(`copy_mnt_ns()` → `copy_tree()`). Bubblewrap does not want the host's tree, but gets it: the
namespace starts with it. (Since 7.0, `CLONE_EMPTY_MNTNS` and `OPEN_TREE_NAMESPACE` can start
from an empty table; bubblewrap does not use them yet.)

**Bubblewrap builds the sandbox's root from nothing.** The root starts empty and receives only what
the command line asks for: every `--bind`, `--ro-bind` or `--tmpfs` takes one piece of the host's
tree. The steps (numbered as in section 3.1):

| Step | Call | What it does |
|---|---|---|
| 1 | `clone(CLONE_NEWNS \| ...)` | the new namespace, with the **first copy**: the whole host tree |
| 2 | `mount(NULL, "/", MS_SLAVE \| MS_REC)` | cut propagation, so that nothing done here reaches the host |
| 3 | `mount("tmpfs", "/tmp")`, with directories `newroot` and `oldroot` in it | an empty in-memory filesystem to build on |
| 4 | `mount("newroot", "newroot", MS_BIND \| MS_REC)` | make `newroot` a mount point of its own, so that it can become the root later |
| 5 | `pivot_root("/tmp", "oldroot")` | the tmpfs becomes the root; the whole host tree (the first copy) moves under `/oldroot` |
| 6 | `mount("/oldroot/", "/newroot/", MS_BIND \| MS_REC)` | `--ro-bind / /`: a recursive bind of the tree under `/oldroot` onto `/newroot`; a recursive bind is `copy_tree()`, the **second copy** |
| 8 | `MS_REMOUNT \| MS_RDONLY` on each mount under `/newroot` | make the sandbox's copy read-only |
| 9, 10 | `mount("oldroot", MS_REC \| MS_PRIVATE)`, `umount2("oldroot", MNT_DETACH)` | **detach the first copy** |
| 11 | `pivot_root(".", ".")`, `umount2(".", MNT_DETACH)` | `newroot` becomes the root; the tmpfs under it is detached |

**Why a second copy rather than reusing the first.** Bubblewrap handles every argument the same
way: bind the requested part of `/oldroot` into `/newroot`. A sandbox may ask for `/usr` alone, or
for a few directories and a tmpfs; with `--ro-bind / /`, the most common case, the requested part
is the whole tree, so it is copied again. And the sandbox's view must be read-only, while the
mounts of the first copy are writable.

**Why the first copy is detached.** Once the new root is built, `/oldroot` still holds the whole,
writable host tree; left there, a program in the sandbox could reach the host's files through it,
around the read-only view and the isolation. Step 10 detaches it, step 11 the tmpfs, and the
sandbox's root is the second copy alone. Both `umount2()` calls take `namespace_sem` for writing,
and every detached mount goes through a final put, adding to the load on `mount_lock`.

So, for the kernel, one sandbox is two copies of the whole tree, one detached tree (step 10) and,
when the command exits, the teardown of the other (`put_mnt_ns()`); a Codex tool call builds two
sandboxes. Its preflight sandbox starts from `--tmpfs /` and binds a few directories, so its
second copy covers only those subtrees.

## Appendix B. `unshare`, the command and the system call

**What it is for.** Linux namespaces give a process its own private view of one kind of system
resource: the mounted filesystems, the process IDs, the network stack, the host name, user and
group IDs, and so on. By default a new process shares every namespace with its parent, and so
with the rest of the system; "unshare" means to stop sharing one of them. This is the building
block of containers and sandboxes: Docker, Podman and Kubernetes put each container in its own
set of namespaces, systemd gives services a private `/tmp` or a read-only view of the system
(`PrivateTmp=`, `ProtectSystem=`), and bubblewrap and Flatpak build their sandboxes the same way.

A **mount namespace** is the private copy of the mount table. Inside it a process can mount,
unmount, bind or hide directories, or make the whole tree read-only, and nothing outside sees it;
when the namespace goes away, so do its mounts. That is how a sandbox gives a command a view of the
filesystem different from the host's without touching the host.

**The system call.** `unshare(flags)` moves the calling process into new namespaces of the kinds
named in `flags`, without creating a new process: `CLONE_NEWNS` a new mount namespace,
`CLONE_NEWUSER` a new user namespace, `CLONE_NEWPID`, `CLONE_NEWNET` and so on. With
`CLONE_NEWNS` the kernel goes through `copy_mnt_ns()` and so `copy_tree()`, exactly as
`clone(CLONE_NEWNS)` does for a new process (bubblewrap's step 1). The namespace lives as long as
some process is in it; when the last one exits, `put_mnt_ns()` tears it down.

**The command.** `unshare` is also a small command from util-linux, installed on almost every
distribution, that calls the system call and then runs a program inside the new namespaces:

| Option | Meaning |
|---|---|
| `-m` | a new mount namespace |
| `-U` | a new user namespace, so that an unprivileged user may create the others |
| `-r` | inside it, map the user to root |
| `--propagation private` | the default with `-m`: make every mount of the new namespace private, so that nothing done in it reaches the host (one `mount(none, "/", MS_REC \| MS_PRIVATE)`) |

So `unshare -m true` (as root), or `unshare -Urm true` (as any user), is the smallest life of a
mount namespace: create it (a copy of the mount tree), make its mounts private (a walk over the
tree), run `true`, which does nothing, and tear the namespace down when `true` exits. Three
passes through `namespace_sem` for writing and no application logic, which is why it is the
reproducer: what a sandbox does to the mount tables, without the sandbox.

**The reproducer in the commit message.** N copies of this loop run at once for 10 s, as root,
and the namespaces created per second are counted:

```sh
# N concurrent loops of unshare -m true for 10 seconds; prints namespaces per second
N=32
for i in $(seq $N); do
    ( end=$((SECONDS + 10)); n=0
      while [ $SECONDS -lt $end ]; do unshare -m true; n=$((n + 1)); done
      echo $n ) &
done | awk '{ s += $1 } END { print s / 10, "namespaces per second" }'
```

With one loop there is no contention, so the patch changes nothing; with 32 and 128 loops,
creations and teardowns overlap and the copier waits behind teardowns (section 4).

**stress-ng `unshare`.** A different program with a similar effect: stress-ng 0.22.02, the stress
tool the kernel test robot runs, has an `unshare` stressor. Each instance forks up to 32 child
processes per round; each child calls the `unshare()` system call, with one `CLONE_*` flag at a
time or with random combinations of them (`CLONE_NEWNS` among them), and exits, so its new
namespaces are torn down. Run as the robot runs it, one instance per CPU for 60 s, it creates and
destroys mount namespaces from many processes at once; its result is "bogo operations" per second.
