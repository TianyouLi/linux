#!/bin/bash
# Script to verify that all dependencies are installed and perf can be built
# This is useful for testing on a new machine

set -e

echo "=== Perf Build Environment Verification ==="
echo ""

# Check OS
echo "1. Checking OS..."
if [ -f /etc/os-release ]; then
    . /etc/os-release
    echo "   OS: $PRETTY_NAME"
else
    echo "   WARNING: Could not detect OS"
fi
echo ""

# Check required commands
echo "2. Checking required build tools..."
REQUIRED_TOOLS=("gcc" "g++" "make" "flex" "bison" "perl" "python3")
MISSING_TOOLS=()

for tool in "${REQUIRED_TOOLS[@]}"; do
    if command -v $tool &> /dev/null; then
        echo "   ✓ $tool found"
    else
        echo "   ✗ $tool NOT FOUND"
        MISSING_TOOLS+=("$tool")
    fi
done
echo ""

# Check required libraries
echo "3. Checking required development libraries..."
REQUIRED_LIBS=(
    "elfutils-libelf-devel"
    "elfutils-devel"
    "libcap-devel"
    "libtraceevent-devel"
    "python3-devel"
)
MISSING_LIBS=()

for lib in "${REQUIRED_LIBS[@]}"; do
    if rpm -q $lib &> /dev/null; then
        echo "   ✓ $lib installed"
    else
        echo "   ✗ $lib NOT INSTALLED"
        MISSING_LIBS+=("$lib")
    fi
done

# Check zlib (can be zlib-devel or zlib-ng-compat-devel)
if rpm -q zlib-devel &> /dev/null || rpm -q zlib-ng-compat-devel &> /dev/null; then
    echo "   ✓ zlib-devel (or compatible) installed"
else
    echo "   ✗ zlib-devel NOT INSTALLED"
    MISSING_LIBS+=("zlib-devel")
fi
echo ""

# Check optional libraries
echo "4. Checking optional libraries..."
OPTIONAL_LIBS=(
    "audit-libs-devel"
    "binutils-devel"
    "libunwind-devel"
    "numactl-devel"
    "openssl-devel"
    "slang-devel"
)

for lib in "${OPTIONAL_LIBS[@]}"; do
    if rpm -q $lib &> /dev/null; then
        echo "   ✓ $lib installed"
    else
        echo "   - $lib not installed (optional)"
    fi
done
echo ""

# Summary
echo "=== Summary ==="
if [ ${#MISSING_TOOLS[@]} -gt 0 ] || [ ${#MISSING_LIBS[@]} -gt 0 ]; then
    echo "❌ Missing required dependencies!"
    echo ""
    if [ ${#MISSING_TOOLS[@]} -gt 0 ]; then
        echo "Missing tools: ${MISSING_TOOLS[*]}"
    fi
    if [ ${#MISSING_LIBS[@]} -gt 0 ]; then
        echo "Missing libraries: ${MISSING_LIBS[*]}"
    fi
    echo ""
    echo "Run: ./install-perf-deps.sh"
    exit 1
else
    echo "✅ All required dependencies are installed!"
    echo ""
    echo "You can now build perf with: ./build-perf-minimal.sh"
fi
