# Quick Start Guide - Building Perf on a New Machine

This guide shows how to use the provided scripts to build Linux perf on a fresh CentOS/RHEL system.

## Files Included

1. **install-perf-deps.sh** - Installs all required dependencies
2. **verify-perf-build.sh** - Verifies all dependencies are installed
3. **build-perf-minimal.sh** - Builds the perf binary
4. **PERF-BUILD-README.md** - Detailed documentation
5. **QUICK-START.md** - This file

## Three-Step Build Process

### Step 1: Install Dependencies
```bash
./install-perf-deps.sh
```

This installs:
- Build tools (gcc, make, flex, bison, perl, python3-devel)
- Required libraries (elfutils, zlib, libcap, libtraceevent)
- Optional libraries (audit, binutils, numa, ssl, slang, etc.)

**Time:** ~2-5 minutes

### Step 2: Verify Installation (Optional)
```bash
./verify-perf-build.sh
```

This checks that all required packages are installed correctly.

**Time:** ~5 seconds

### Step 3: Build Perf
```bash
./build-perf-minimal.sh
```

This compiles perf with Python support enabled, excluding Perl/SDT/JVMTI.

**Time:** ~2-5 minutes (depending on CPU cores)

### Result
```
Binary: tools/perf/perf
Size: ~12 MB
Python module: tools/perf/python/perf.cpython-312-x86_64-linux-gnu.so (~11 MB)
Dynamic libraries: 42
```

## Test the Build

```bash
# Show version
./tools/perf/perf --version

# List available events
./tools/perf/perf list

# Run a simple test
./tools/perf/perf stat ls
```

## Install System-Wide (Optional)

```bash
cd tools/perf
sudo make install
```

Default location: `/usr/local/bin/perf`

## Copy to Another Machine

To replicate this on another machine, copy these files:

```bash
# Required files
install-perf-deps.sh
build-perf-minimal.sh
verify-perf-build.sh

# Optional documentation
PERF-BUILD-README.md
QUICK-START.md
```

Then on the new machine:
1. Clone the Linux kernel source (or copy your fork)
2. Copy the scripts to the kernel root directory
3. Run the three-step process above

## Minimal Copy Command

```bash
# From this machine
scp install-perf-deps.sh build-perf-minimal.sh verify-perf-build.sh user@newmachine:/path/to/linux/

# On new machine
cd /path/to/linux
./install-perf-deps.sh
./build-perf-minimal.sh
```

## Dependencies Recorded

All installed packages are documented in **install-perf-deps.sh**.

Key packages:
- **Core:** gcc, gcc-c++, make, flex, bison, perl, python3-devel
- **Libraries:** elfutils-libelf-devel, elfutils-devel, zlib-ng-compat-devel, libcap-devel, libtraceevent-devel
- **Optional:** audit-libs-devel, binutils-devel, libunwind-devel, numactl-devel, openssl-devel, slang-devel, systemtap-sdt-devel, xz-devel, zstd
- **Static (experimental):** musl-libc, musl-libc-static, musl-gcc, musl-devel

## Notes

### About Static Builds

Full static linking is **not currently supported** due to:
- Missing static versions of system libraries in CentOS Stream 10
- glibc NSS dynamic loading requirements
- Distribution policy against static linking

This build includes Python support (42 dynamic libraries) while excluding Perl, SystemTap SDT, and Java JVMTI.

### OS Compatibility

**Tested on:** CentOS Stream 10

**Should work on:**
- RHEL 8/9/10
- Rocky Linux 8/9
- AlmaLinux 8/9
- Fedora 38+

**For Debian/Ubuntu:** Replace `dnf` with `apt` and adjust package names (see PERF-BUILD-README.md).

## Troubleshooting

### Build fails with missing library
1. Check error message for library name
2. Install with: `sudo dnf install -y <library>-devel`
3. Re-run build script

### Script permission denied
```bash
chmod +x *.sh
```

### Different OS/distribution
See **PERF-BUILD-README.md** for distribution-specific notes.

## Support

For issues or questions:
1. Check PERF-BUILD-README.md for detailed information
2. Review error messages in build output
3. Verify dependencies with verify-perf-build.sh
