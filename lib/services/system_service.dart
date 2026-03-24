import 'dart:io';
import 'dart:isolate';
import '../models/process_info.dart';

// Data passed to isolate for process reading
class _ProcRequest {
  final Map<int, List<int>> prevCpuTimes; // pid -> [utime, stime]
  final int prevTotalCpu;
  final Map<String, String> uidMap;
  final Map<int, String> windowPids; // pid -> window title
  final Set<String> systemUsers;

  _ProcRequest({
    required this.prevCpuTimes,
    required this.prevTotalCpu,
    required this.uidMap,
    required this.windowPids,
    required this.systemUsers,
  });
}

class _ProcResult {
  final List<ProcessInfo> processes;
  final Map<int, List<int>> cpuTimes;
  final int totalCpu;

  _ProcResult({
    required this.processes,
    required this.cpuTimes,
    required this.totalCpu,
  });
}

// Runs in isolate — all sync I/O, no UI blocking
_ProcResult _readProcessesSync(_ProcRequest req) {
  final processes = <ProcessInfo>[];
  const pageSize = 4096;

  // Read total CPU
  final statStr = File('/proc/stat').readAsStringSync();
  final cpuLine = statStr.split('\n').first;
  final cpuParts =
      cpuLine.split(RegExp(r'\s+')).skip(1).map(int.parse).toList();
  final totalCpu = cpuParts.fold(0, (a, b) => a + b);
  final totalDelta = totalCpu - req.prevTotalCpu;

  final newCpuTimes = <int, List<int>>{};

  final dir = Directory('/proc');
  for (final entity in dir.listSync()) {
    if (entity is! Directory) continue;
    final name = entity.path.split('/').last;
    final pid = int.tryParse(name);
    if (pid == null) continue;

    try {
      final stat = File('/proc/$pid/stat').readAsStringSync();

      // Parse stat
      final commStart = stat.indexOf('(');
      final commEnd = stat.lastIndexOf(')');
      if (commStart < 0 || commEnd < 0) continue;
      final comm = stat.substring(commStart + 1, commEnd);
      final afterComm = stat.substring(commEnd + 2).split(' ');
      if (afterComm.length < 22) continue;

      final state = afterComm[0];
      final ppid = int.parse(afterComm[1]);
      final utime = int.parse(afterComm[11]);
      final stime = int.parse(afterComm[12]);
      final rss = int.parse(afterComm[21]);

      newCpuTimes[pid] = [utime, stime];

      // CPU%
      double cpuPercent = 0;
      final prev = req.prevCpuTimes[pid];
      if (prev != null && totalDelta > 0) {
        final procDelta = (utime - prev[0]) + (stime - prev[1]);
        cpuPercent = (procDelta / totalDelta) * 100;
      }

      // Get UID from status
      String user = '';
      String uid = '';
      try {
        final statusStr = File('/proc/$pid/status').readAsStringSync();
        final uidIdx = statusStr.indexOf('\nUid:');
        if (uidIdx >= 0) {
          final uidLine = statusStr.substring(
              uidIdx + 1, statusStr.indexOf('\n', uidIdx + 1));
          uid = uidLine.split(RegExp(r'\s+'))[1];
          user = req.uidMap[uid] ?? uid;
        }
      } catch (_) {}

      // cmdline
      String cmdline = '';
      try {
        cmdline = File('/proc/$pid/cmdline')
            .readAsStringSync()
            .replaceAll('\x00', ' ')
            .trim();
      } catch (_) {}

      // exe path
      String exePath = '';
      try {
        exePath = Link('/proc/$pid/exe').resolveSymbolicLinksSync();
      } catch (_) {}

      final memBytes = rss * pageSize;

      // Categorize: app (has window), system (system user), background (rest)
      final windowTitle = req.windowPids[pid];
      ProcessCategory category;
      if (windowTitle != null) {
        category = ProcessCategory.app;
      } else if (req.systemUsers.contains(user)) {
        category = ProcessCategory.system;
      } else {
        category = ProcessCategory.background;
      }

      processes.add(ProcessInfo(
        pid: pid,
        ppid: ppid,
        name: comm,
        user: user,
        cpuPercent: cpuPercent,
        memoryBytes: memBytes,
        status: _stateStr(state),
        command: cmdline.isNotEmpty ? cmdline : comm,
        exePath: exePath,
        windowTitle: windowTitle,
        category: category,
      ));
    } catch (_) {}
  }

  return _ProcResult(
    processes: processes,
    cpuTimes: newCpuTimes,
    totalCpu: totalCpu,
  );
}

String _stateStr(String s) {
  switch (s) {
    case 'R':
      return 'Running';
    case 'S':
      return 'Sleeping';
    case 'D':
      return 'Disk Sleep';
    case 'Z':
      return 'Zombie';
    case 'T':
      return 'Stopped';
    case 'I':
      return 'Idle';
    default:
      return s;
  }
}

class SystemService {
  Map<int, List<int>> _prevCpuTimes = {};
  int _prevTotalCpu = 0;
  int _prevIdleCpu = 0;
  List<int> _prevPerCpuTotal = [];
  List<int> _prevPerCpuIdle = [];
  int _prevNetRecv = 0;
  int _prevNetSent = 0;
  int _lastNetRecv = 0;
  int _lastNetSent = 0;
  int _prevDiskReadSectors = 0;
  int _prevDiskWriteSectors = 0;
  int _lastDiskReadBytes = 0;
  int _lastDiskWriteBytes = 0;

  // Cached
  Map<String, String> _uidMap = {};
  Map<String, DiskInfo>? _cachedDisks;
  DateTime? _lastDiskCacheTime;

  static const _systemUsers = <String>{
    'root',
    'daemon',
    'bin',
    'sys',
    'sync',
    'games',
    'man',
    'lp',
    'mail',
    'news',
    'uucp',
    'proxy',
    'www-data',
    'backup',
    'list',
    'irc',
    'gnats',
    'nobody',
    'systemd-network',
    'systemd-resolve',
    'messagebus',
    'systemd-timesync',
    'syslog',
    'avahi',
    'colord',
    'dnsmasq',
    'geoclue',
    'kernoops',
    'nm-openconnect',
    'nm-openvpn',
    'polkitd',
    'rtkit',
    'sshd',
    'whoopsie',
    'cups-pk-helper',
    'lightdm',
    'gdm',
    'pulse',
    'usbmux',
    'fwupd-refresh',
    '_apt',
    'tss',
    'tcpdump',
  };

  SystemService() {
    _loadUidMap();
  }

  void _loadUidMap() {
    try {
      final passwd = File('/etc/passwd').readAsStringSync();
      for (final line in passwd.split('\n')) {
        final parts = line.split(':');
        if (parts.length >= 3) {
          _uidMap[parts[2]] = parts[0]; // uid -> username
        }
      }
    } catch (_) {}
  }

  /// Get PIDs that have X11 windows via xprop
  Map<int, String> _getWindowPids() {
    final windowPids = <int, String>{};
    try {
      // Get window list from root
      final result = Process.runSync(
          'xprop', ['-root', '_NET_CLIENT_LIST'],
          environment: {'DISPLAY': ':0'});
      final output = result.stdout as String;
      if (!output.contains('window id')) return windowPids;

      // Extract window IDs
      final match = RegExp(r'window id #(.+)').firstMatch(output);
      if (match == null) return windowPids;
      final wids = match
          .group(1)!
          .split(',')
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      for (final wid in wids) {
        try {
          // Get PID
          final pidResult = Process.runSync(
              'xprop', ['-id', wid, '_NET_WM_PID'],
              environment: {'DISPLAY': ':0'});
          final pidOut = (pidResult.stdout as String).trim();
          final pidMatch = RegExp(r'=\s*(\d+)').firstMatch(pidOut);
          if (pidMatch == null) continue;
          final pid = int.parse(pidMatch.group(1)!);

          // Get window name
          final nameResult = Process.runSync(
              'xprop', ['-id', wid, '_NET_WM_NAME'],
              environment: {'DISPLAY': ':0'});
          final nameOut = (nameResult.stdout as String).trim();
          final nameMatch = RegExp(r'=\s*"(.*)"').firstMatch(nameOut);
          final title = nameMatch?.group(1) ?? '';

          // Keep the longest/best title per PID
          if (!windowPids.containsKey(pid) ||
              title.length > (windowPids[pid]?.length ?? 0)) {
            windowPids[pid] = title;
          }
        } catch (_) {}
      }
    } catch (_) {}
    return windowPids;
  }

  /// Get listening ports per PID via `ss`
  Map<int, List<int>> _getPortsByPid() {
    final ports = <int, List<int>>{};
    try {
      final result = Process.runSync('ss', ['-tlnp']);
      for (final line in (result.stdout as String).split('\n').skip(1)) {
        // Extract port from Local Address:Port
        final portMatch = RegExp(r':(\d+)\s').firstMatch(line);
        // Extract pid
        final pidMatch = RegExp(r'pid=(\d+)').firstMatch(line);
        if (portMatch != null && pidMatch != null) {
          final port = int.parse(portMatch.group(1)!);
          final pid = int.parse(pidMatch.group(1)!);
          ports.putIfAbsent(pid, () => []).add(port);
        }
      }
    } catch (_) {}
    return ports;
  }

  Future<List<ProcessInfo>> getProcesses() async {
    // Get window PIDs on main thread (needs DISPLAY env)
    final windowPids = _getWindowPids();
    // Get port mappings
    final portsByPid = _getPortsByPid();

    final req = _ProcRequest(
      prevCpuTimes: _prevCpuTimes,
      prevTotalCpu: _prevTotalCpu,
      uidMap: _uidMap,
      windowPids: windowPids,
      systemUsers: _systemUsers,
    );

    final result = await Isolate.run(() => _readProcessesSync(req));

    _prevCpuTimes = result.cpuTimes;
    _prevTotalCpu = result.totalCpu;

    // Attach port info (can't do in isolate since it needs Process.runSync)
    final processes = result.processes.map((p) {
      final ports = portsByPid[p.pid];
      if (ports != null && ports.isNotEmpty) {
        return ProcessInfo(
          pid: p.pid,
          ppid: p.ppid,
          name: p.name,
          user: p.user,
          cpuPercent: p.cpuPercent,
          memoryBytes: p.memoryBytes,
          status: p.status,
          command: p.command,
          windowTitle: p.windowTitle,
          category: p.category,
          ports: ports,
          exePath: p.exePath,
        );
      }
      return p;
    }).toList();

    return processes;
  }

  SystemStats getSystemStatsSync() {
    // CPU — sync read, fast for /proc
    final statContent = File('/proc/stat').readAsStringSync();
    final lines = statContent.split('\n');

    final cpuLine = lines.first;
    final cpuParts =
        cpuLine.split(RegExp(r'\s+')).skip(1).map(int.parse).toList();
    final totalCpu = cpuParts.fold(0, (a, b) => a + b);
    final idleCpu = cpuParts[3];

    double cpuPercent = 0;
    if (_prevTotalCpu > 0) {
      final totalDelta = totalCpu - _prevTotalCpu;
      final idleDelta = idleCpu - _prevIdleCpu;
      if (totalDelta > 0) {
        cpuPercent = ((totalDelta - idleDelta) / totalDelta) * 100;
      }
    }

    // Per-CPU
    final perCpuLines = lines
        .where((l) => l.startsWith('cpu') && !l.startsWith('cpu '))
        .toList();
    final perCpuPercent = <double>[];
    for (int i = 0; i < perCpuLines.length; i++) {
      final parts = perCpuLines[i]
          .split(RegExp(r'\s+'))
          .skip(1)
          .map(int.parse)
          .toList();
      final total = parts.fold(0, (a, b) => a + b);
      final idle = parts[3];

      double pct = 0;
      if (i < _prevPerCpuTotal.length && _prevPerCpuTotal[i] > 0) {
        final td = total - _prevPerCpuTotal[i];
        final id = idle - _prevPerCpuIdle[i];
        if (td > 0) pct = ((td - id) / td) * 100;
      }
      perCpuPercent.add(pct);
    }

    _prevPerCpuTotal = perCpuLines.map((l) {
      final parts = l.split(RegExp(r'\s+')).skip(1).map(int.parse).toList();
      return parts.fold(0, (a, b) => a + b);
    }).toList();
    _prevPerCpuIdle = perCpuLines.map((l) {
      final parts = l.split(RegExp(r'\s+')).skip(1).map(int.parse).toList();
      return parts[3];
    }).toList();

    _prevTotalCpu = totalCpu;
    _prevIdleCpu = idleCpu;

    // Memory
    final memInfo = File('/proc/meminfo').readAsStringSync();
    int memTotal = 0, memAvailable = 0;
    int swapTotal = 0, swapFree = 0;
    for (final line in memInfo.split('\n')) {
      final parts = line.split(RegExp(r'\s+'));
      if (parts.length < 2) continue;
      final val = int.tryParse(parts[1]) ?? 0;
      final kb = val * 1024;
      switch (parts[0]) {
        case 'MemTotal:':
          memTotal = kb;
        case 'MemAvailable:':
          memAvailable = kb;
        case 'SwapTotal:':
          swapTotal = kb;
        case 'SwapFree:':
          swapFree = kb;
      }
    }
    final memUsed = memTotal - memAvailable;

    // Disks — cache for 5 seconds
    final now = DateTime.now();
    if (_cachedDisks == null ||
        _lastDiskCacheTime == null ||
        now.difference(_lastDiskCacheTime!).inSeconds >= 5) {
      _cachedDisks = _readDisksSync();
      _lastDiskCacheTime = now;
    }

    // Network
    final netDev = File('/proc/net/dev').readAsStringSync();
    int totalRecv = 0, totalSent = 0;
    for (final line in netDev.split('\n').skip(2)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 10) continue;
      final iface = parts[0].replaceAll(':', '');
      if (iface == 'lo') continue;
      totalRecv += int.tryParse(parts[1]) ?? 0;
      totalSent += int.tryParse(parts[9]) ?? 0;
    }

    _lastNetRecv = totalRecv - _prevNetRecv;
    _lastNetSent = totalSent - _prevNetSent;
    if (_prevNetRecv == 0) {
      _lastNetRecv = 0;
      _lastNetSent = 0;
    }
    _prevNetRecv = totalRecv;
    _prevNetSent = totalSent;

    // Disk I/O from /proc/diskstats
    final diskStats = File('/proc/diskstats').readAsStringSync();
    int totalReadSectors = 0, totalWriteSectors = 0;
    for (final line in diskStats.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 14) continue;
      final devName = parts[2];
      // Only count whole-disk devices, not partitions
      if (devName.startsWith('loop') || devName.startsWith('dm-')) continue;
      // Skip partitions (e.g. nvme0n1p1, sda1)
      if (RegExp(r'p?\d+$').hasMatch(devName) &&
          !RegExp(r'^(nvme\d+n\d+|sd[a-z]|vd[a-z])$').hasMatch(devName)) continue;
      totalReadSectors += int.tryParse(parts[5]) ?? 0;  // sectors read
      totalWriteSectors += int.tryParse(parts[9]) ?? 0; // sectors written
    }
    // Sector size is 512 bytes
    final diskReadBytes = totalReadSectors * 512;
    final diskWriteBytes = totalWriteSectors * 512;
    int diskReadPerSec = diskReadBytes - _prevDiskReadSectors * 512;
    int diskWritePerSec = diskWriteBytes - _prevDiskWriteSectors * 512;
    if (_prevDiskReadSectors == 0) {
      diskReadPerSec = 0;
      diskWritePerSec = 0;
    }
    _prevDiskReadSectors = totalReadSectors;
    _prevDiskWriteSectors = totalWriteSectors;

    // Uptime & load
    final uptimeStr = File('/proc/uptime').readAsStringSync();
    final uptime = double.parse(uptimeStr.split(' ').first).toInt();
    final loadStr = File('/proc/loadavg').readAsStringSync();
    final loadParts = loadStr.split(' ');

    return SystemStats(
      cpuPercent: cpuPercent.clamp(0, 100),
      perCpuPercent: perCpuPercent.map((p) => p.clamp(0.0, 100.0)).toList(),
      memoryTotal: memTotal,
      memoryUsed: memUsed,
      memoryAvailable: memAvailable,
      swapTotal: swapTotal,
      swapUsed: swapTotal - swapFree,
      disks: _cachedDisks!,
      diskIo: DiskIoInfo(readBytesPerSec: diskReadPerSec, writeBytesPerSec: diskWritePerSec),
      network: NetworkInfo(bytesRecv: _lastNetRecv, bytesSent: _lastNetSent),
      uptime: uptime,
      loadAvg1: double.tryParse(loadParts[0]) ?? 0,
      loadAvg5: double.tryParse(loadParts[1]) ?? 0,
      loadAvg15: double.tryParse(loadParts[2]) ?? 0,
    );
  }

  Map<String, DiskInfo> _readDisksSync() {
    final result =
        Process.runSync('df', ['-B1', '--output=source,target,size,used,avail']);
    final disks = <String, DiskInfo>{};
    for (final line in (result.stdout as String).split('\n').skip(1)) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 5) continue;
      if (!parts[0].startsWith('/dev/')) continue;
      if (parts[1].startsWith('/snap') || parts[1].startsWith('/boot')) {
        continue;
      }
      disks[parts[1]] = DiskInfo(
        device: parts[0],
        mountPoint: parts[1],
        total: int.tryParse(parts[2]) ?? 0,
        used: int.tryParse(parts[3]) ?? 0,
        free: int.tryParse(parts[4]) ?? 0,
      );
    }
    return disks;
  }

  Future<bool> killProcess(int pid, {bool force = false}) async {
    try {
      final signal = force ? 'SIGKILL' : 'SIGTERM';
      final result = await Process.run('kill', ['-s', signal, '$pid']);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
