#!/bin/bash
# Script to build a minimal Linux perf tool
# This builds perf with reduced dependencies (no Perl, Python, SDT, JVMTI)

set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PERF_DIR="${SCRIPT_DIR}/tools/perf"

echo "Building minimal perf..."
echo "Working directory: ${PERF_DIR}"

cd "${PERF_DIR}"

# Clean previous build
echo "Cleaning previous build..."
make clean > /dev/null 2>&1 || true

# Build perf with reduced dependencies (includes Python, excludes Perl/SDT/JVMTI)
echo "Building perf (this may take a few minutes)..."
make -j$(nproc) \
    NO_LIBPERL=1 \
    NO_SDT=1 \
    NO_JVMTI=1

if [ -f "${PERF_DIR}/perf" ]; then
    echo ""
    echo "Build successful!"
    echo "Binary location: ${PERF_DIR}/perf"
    echo "Binary size: $(ls -lh ${PERF_DIR}/perf | awk '{print $5}')"
    echo ""
    echo "Version: $(${PERF_DIR}/perf --version)"
    echo ""
    echo "Dynamic library count: $(ldd ${PERF_DIR}/perf 2>/dev/null | wc -l)"
    echo ""
    echo "To install system-wide: sudo make install"
    echo "Or run directly: ${PERF_DIR}/perf <command>"
else
    echo "Build failed!"
    exit 1
fi
