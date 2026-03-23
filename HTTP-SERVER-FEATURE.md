# Perf Report HTTP Server Feature

## Overview

Added HTTP server functionality to `perf report` command, allowing users to view performance analysis reports through a web browser.

## Features

- **Web-based Interface**: View perf reports in a modern, styled HTML interface
- **Dark Theme**: Easy-on-the-eyes dark color scheme
- **Real-time Data**: Serves data directly from perf.data files
- **Configurable Port**: Default port 8080, customizable via `--http-port`
- **Interactive**: Clean table layout with hover effects

## Usage

### Basic Usage
```bash
perf record -a -g -- sleep 1
perf report --http-server
```

Then open http://localhost:8080 in your browser.

### Custom Port
```bash
perf report -i perf.data --http-server --http-port 9090
```

### Command Options
- `--http-server`: Start HTTP server to serve report
- `--http-port <n>`: HTTP server port (default: 8080)

## Implementation Details

### Files Added
1. `tools/perf/util/http-server.h` - HTTP server interface
2. `tools/perf/util/http-server.c` - HTTP server implementation

### Files Modified
1. `tools/perf/builtin-report.c`:
   - Added `use_http` and `http_port` fields to `struct report`
   - Added command-line options for HTTP server
   - Integrated HTTP server into browser selection logic (use_browser = 3)
   - Modified UI mode priority to favor HTTP mode
   - Updated setup_browser logic to skip for HTTP mode

2. `tools/perf/util/Build`:
   - Added http-server.o to build

### Technical Architecture

**HTTP Server (util/http-server.c)**:
- Simple embedded HTTP server using standard POSIX sockets
- Single-threaded with select() for non-blocking I/O
- Generates HTML dynamically from perf session data
- Supports graceful shutdown via SIGINT/SIGTERM

**Report Integration (builtin-report.c)**:
- HTTP mode takes priority over other UI modes
- Skips setup_browser() to prevent use_browser reset
- Passes perf session and entry count to HTTP server

**HTML Output**:
- Modern dark theme with syntax highlighting
- Responsive table layout
- Shows:
  - Data file path
  - Total entries count
  - Per-event analysis
  - Overhead percentages
  - Command names
  - Symbol information

## Browser Selection Logic

The UI mode selection follows this priority:
1. HTTP server mode (`--http-server`) - use_browser = 3
2. GTK mode (`--gtk`) - use_browser = 2
3. TUI mode (`--tui`) - use_browser = 1
4. stdio mode (`--stdio` or default) - use_browser = 0

## Example Output

The HTTP server generates styled HTML with:
- Header: "Perf Report - Performance Analysis"
- Info box: Data file path, total entries
- Event tables: Overhead %, Command, Symbol columns
- Footer: Generation timestamp

## Testing

```bash
# Record sample data
perf record -F 99 -a -- sleep 1

# Start HTTP server
perf report --http-server --http-port 8080 &

# Test with curl
curl http://localhost:8080/

# Or open in browser
firefox http://localhost:8080/
```

## Future Enhancements

Potential improvements:
- Add more detail pages (flamegraphs, call graphs)
- Add filtering/sorting capabilities
- Add export functionality (CSV, JSON)
- Add real-time update support
- Add authentication for remote access
- Add WebSocket support for live data

## Dependencies

No additional dependencies required. Uses only standard POSIX APIs:
- `<sys/socket.h>` - Socket operations
- `<netinet/in.h>` - Internet address family
- `<arpa/inet.h>` - Internet operations

## Compatibility

- Tested on: CentOS Stream 10, Linux kernel 7.0-rc5
- Should work on: Any Linux distribution with standard C library
- Browser support: Any modern web browser (Chrome, Firefox, Safari, Edge)
