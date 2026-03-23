# Building Linux Perf Tool - Minimal Dependencies Guide

This guide explains how to build the Linux perf performance analysis tool with minimal dependencies on **CentOS Stream 10** (and similar RHEL-based distributions).

## Quick Start

### 1. Install Dependencies

```bash
./install-perf-deps.sh
```

This script installs all required packages for building perf.

### 2. Build Perf

```bash
./build-perf-minimal.sh
```

This builds a minimal perf binary at `tools/perf/perf`.

## Detailed Information

### Required Dependencies

#### Core Build Tools
- `gcc` - C compiler
- `gcc-c++` - C++ compiler
- `make` - Build automation
- `flex` - Lexical analyzer generator
- `bison` - Parser generator
- `perl` - Required by build scripts

#### Essential Libraries
- `elfutils-libelf-devel` - ELF file format support (required)
- `elfutils-devel` - DWARF debugging info support
- `zlib-devel` - Compression support
- `libcap-devel` - Linux capabilities support
- `libtraceevent-devel` - Trace event library

#### Optional but Recommended Libraries
- `audit-libs-devel` - Audit subsystem support
- `binutils-devel` - Binary utilities support
- `libunwind-devel` - Stack unwinding support
- `numactl-devel` - NUMA support
- `openssl-devel` - Crypto support
- `slang-devel` - TUI support
- `systemtap-sdt-devel` - Static probes support
- `xz-devel` - LZMA compression support
- `zstd` - Zstandard compression support

#### For Static Builds (Experimental)
- `musl-libc` - Alternative C library
- `musl-libc-static` - Static musl library
- `musl-gcc` - Musl GCC wrapper
- `musl-devel` - Musl development files

### Build Options

The build includes Python support but disables some features to reduce dependencies:

```bash
make -j$(nproc) \
    NO_LIBPERL=1 \      # Disable Perl support
    NO_SDT=1 \          # Disable SystemTap SDT support
    NO_JVMTI=1          # Disable Java JVMTI support
```

**Included:** Python support for scripting and analysis
**Excluded:** Perl, SystemTap SDT, Java JVMTI

### Dynamic Library Dependencies

The build requires these runtime libraries (42 total, including Python):

**Core Libraries:**
- `libc.so.6` - C standard library
- `libm.so.6` - Math library
- `libelf.so.1` - ELF support
- `libdw.so.1` - DWARF support
- `libz.so.1` - Compression

**Additional Dependencies:**
- `libpython3.12.so.1.0` - Python scripting support
- `libslang.so.2` - Terminal UI
- `libnuma.so.1` - NUMA support
- `libtraceevent.so.1` - Trace events
- `libzstd.so.1` - Zstandard compression
- `liblzma.so.5` - LZMA compression
- `libstdc++.so.6` - C++ standard library
- Plus various SSL, curl, and Kerberos libraries

### Binary Information

- **Size:** ~12 MB (binary) + ~11 MB (Python module)
- **Dynamic libraries:** 42
- **Python module:** perf.cpython-312-x86_64-linux-gnu.so
- **Version:** Based on kernel source version (e.g., 7.0-rc5)

## Usage

### Run perf directly
```bash
tools/perf/perf --version
tools/perf/perf list
tools/perf/perf stat ls
```

### Install system-wide
```bash
cd tools/perf
sudo make install
```

Default install location: `/usr/local/bin/perf`

## Notes on Static Builds

**Important:** Full static linking of perf is challenging on modern Linux distributions because:

1. **Missing static libraries:** CentOS Stream 10 doesn't provide static versions of many system libraries (glibc, elfutils, etc.)
2. **NSS complications:** glibc's Name Service Switch (NSS) uses dynamic loading
3. **Security concerns:** Distributions discourage static linking for security/maintenance reasons

**Alternatives:**
- Build with minimal dependencies (this guide)
- Use containers/VMs with all dependencies
- Build custom static versions of required libraries
- Use musl-libc (requires significant build modifications)

## Distribution-Specific Notes

### For CentOS/RHEL 8/9/10
Use the provided scripts as-is.

### For Ubuntu/Debian
Replace `dnf` with `apt` and adjust package names:
- `elfutils-libelf-devel` → `libelf-dev`
- `zlib-devel` → `zlib1g-dev`
- `libcap-devel` → `libcap-dev`
- etc.

### For Fedora
Use `dnf` as shown, package names are similar to CentOS.

## Troubleshooting

### Missing perl error
```bash
sudo dnf install -y perl
```

### Missing library errors during build
Check the error message and install corresponding `-devel` package:
```bash
sudo dnf search <library-name>
sudo dnf install -y <library-name>-devel
```

### Build fails with "No libelf found"
```bash
sudo dnf install -y elfutils-libelf-devel elfutils-devel
```

## Files in This Directory

- `install-perf-deps.sh` - Installs all build dependencies
- `build-perf-minimal.sh` - Builds minimal perf binary
- `PERF-BUILD-README.md` - This file
- `tools/perf/perf` - Built perf binary (after build)

## Reference

- Linux perf documentation: https://perf.wiki.kernel.org/
- Kernel source: https://github.com/torvalds/linux
