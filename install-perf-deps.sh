#!/bin/bash
# Script to install dependencies for building Linux perf tool on CentOS Stream 10
# This installs all necessary packages for building a minimal perf binary

set -e

echo "Installing perf build dependencies for CentOS Stream 10..."

# Core build tools
sudo dnf install -y \
    gcc \
    gcc-c++ \
    make \
    flex \
    bison \
    perl \
    python3-devel

# Required libraries for basic perf functionality
# Note: zlib-ng-compat-devel provides zlib.h on newer systems
sudo dnf install -y \
    elfutils-libelf-devel \
    elfutils-devel \
    zlib-ng-compat-devel \
    libcap-devel \
    libtraceevent-devel

# Optional but recommended libraries
sudo dnf install -y \
    audit-libs-devel \
    binutils-devel \
    libunwind-devel \
    numactl-devel \
    openssl-devel \
    slang-devel \
    systemtap-sdt-devel \
    xz-devel \
    zstd

# For musl-based static builds (optional)
sudo dnf install -y \
    musl-libc \
    musl-libc-static \
    musl-gcc \
    musl-devel

echo "All dependencies installed successfully!"
echo ""
echo "To build a minimal perf:"
echo "  cd /path/to/linux/tools/perf"
echo "  make clean"
echo "  make -j\$(nproc) NO_LIBPERL=1 NO_LIBPYTHON=1 NO_SDT=1 NO_JVMTI=1"
echo ""
echo "The perf binary will be at: ./perf"
