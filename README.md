# Command Center

A Windows Task Manager-inspired system monitor for Linux, built with Flutter. Clean, fast, and no bloat — just the essentials.

![Processes](docs/screenshots/01-processes.png)

## Features

### Processes
- Grouped into **Apps**, **Background processes**, and **System processes** — like Windows Task Manager
- Apps detected via X11 window list, displayed with window titles
- Expandable process trees (e.g. Chrome shows all renderer sub-processes)
- Sortable columns with live CPU usage bars
- Configurable columns — right-click header to add/remove: PID, Status, CPU, Memory, User, Ports, Command, Exe Path, PPID
- Tooltip on Command and Exe Path columns
- Type-to-search with instant filtering
- End Task / Kill selected process

![Performance](docs/screenshots/02-performance.png)

### Performance
- Real-time CPU usage chart with per-core breakdown (60s history)
- Memory usage chart with Total/Used/Available/Swap details
- Disk I/O throughput — Read/Write charts from `/proc/diskstats`
- Disk space usage per mount point
- Network throughput — Receive/Send charts
- Summary cards: CPU%, Memory%, Swap%, Uptime, Load average

![Services](docs/screenshots/03-services.png)

### Services
- Lists all systemd services — both system and user scope
- Includes disabled/dead services (not just active ones)
- Start / Stop / Restart controls (uses `pkexec` for system services)
- Filter chips: System, User, Running, Stopped, Failed
- Status indicators with colored dots
- Scope badges (system/user)
- PID, Memory, Description columns

## Architecture

- **Frontend**: Flutter desktop (Linux)
- **System data**: Direct reads from `/proc` filesystem (no external dependencies)
- **Process list**: Runs in a separate `Isolate` with sync I/O to keep UI responsive
- **Window detection**: `xprop` to read `_NET_CLIENT_LIST` for app identification
- **Port detection**: `ss -tlnp` for listening ports per process
- **User resolution**: Parsed from `/etc/passwd` at startup (no subprocess per UID)
- **Disk info**: Cached with 5s TTL to avoid unnecessary `df` calls

## Requirements

- Linux with X11
- Flutter SDK 3.24+
- GTK3 development libraries

## Build & Run

```bash
flutter pub get
flutter build linux
./build/linux/x64/release/bundle/task_manager
```

## Development

```bash
flutter run -d linux
```
