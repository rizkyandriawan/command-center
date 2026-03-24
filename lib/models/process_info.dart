enum ProcessCategory { app, background, system }

/// Available columns for the process table
enum ProcColumn {
  name('Name', 4),
  pid('PID', 1),
  status('Status', 1),
  cpu('CPU', 2),
  memory('Memory', 2),
  user('User', 2),
  ports('Ports', 2),
  command('Command', 3),
  exePath('Exe Path', 3),
  ppid('PPID', 1);

  final String label;
  final int flex;
  const ProcColumn(this.label, this.flex);
}

class ProcessInfo {
  final int pid;
  final int ppid;
  final String name;
  final String user;
  final double cpuPercent;
  final int memoryBytes;
  final String status;
  final String command;
  final String? windowTitle;
  final ProcessCategory category;
  final List<int> ports;
  final String exePath;

  ProcessInfo({
    required this.pid,
    required this.ppid,
    required this.name,
    required this.user,
    required this.cpuPercent,
    required this.memoryBytes,
    required this.status,
    required this.command,
    this.windowTitle,
    required this.category,
    this.ports = const [],
    this.exePath = '',
  });

  String get portsFormatted => ports.isEmpty ? '' : ports.join(', ');

  String get memoryFormatted {
    if (memoryBytes < 1024) return '$memoryBytes B';
    if (memoryBytes < 1024 * 1024) return '${(memoryBytes / 1024).toStringAsFixed(1)} KB';
    if (memoryBytes < 1024 * 1024 * 1024) {
      return '${(memoryBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(memoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }
}

/// A group of related processes (e.g. Chrome main + renderers)
class ProcessGroup {
  final ProcessInfo leader;
  final List<ProcessInfo> children;

  ProcessGroup({required this.leader, required this.children});

  /// Display name: window title for apps, process name otherwise
  String get displayName => leader.windowTitle ?? leader.name;

  /// Total CPU across all processes in group
  double get totalCpu =>
      leader.cpuPercent +
      children.fold(0.0, (sum, p) => sum + p.cpuPercent);

  /// Total memory across all processes in group
  int get totalMemory =>
      leader.memoryBytes +
      children.fold(0, (sum, p) => sum + p.memoryBytes);

  String get totalMemoryFormatted {
    final bytes = totalMemory;
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  int get processCount => 1 + children.length;

  ProcessCategory get category => leader.category;
}

class SystemStats {
  final double cpuPercent;
  final List<double> perCpuPercent;
  final int memoryTotal;
  final int memoryUsed;
  final int memoryAvailable;
  final int swapTotal;
  final int swapUsed;
  final Map<String, DiskInfo> disks;
  final DiskIoInfo diskIo;
  final NetworkInfo network;
  final int uptime;
  final double loadAvg1;
  final double loadAvg5;
  final double loadAvg15;

  SystemStats({
    required this.cpuPercent,
    required this.perCpuPercent,
    required this.memoryTotal,
    required this.memoryUsed,
    required this.memoryAvailable,
    required this.swapTotal,
    required this.swapUsed,
    required this.disks,
    required this.diskIo,
    required this.network,
    required this.uptime,
    required this.loadAvg1,
    required this.loadAvg5,
    required this.loadAvg15,
  });

  double get memoryPercent =>
      memoryTotal > 0 ? (memoryUsed / memoryTotal) * 100 : 0;

  double get swapPercent =>
      swapTotal > 0 ? (swapUsed / swapTotal) * 100 : 0;

  String get uptimeFormatted {
    final hours = uptime ~/ 3600;
    final minutes = (uptime % 3600) ~/ 60;
    final seconds = uptime % 60;
    if (hours > 24) {
      final days = hours ~/ 24;
      final remainHours = hours % 24;
      return '${days}d ${remainHours}h ${minutes}m';
    }
    return '${hours}h ${minutes}m ${seconds}s';
  }
}

class DiskInfo {
  final String device;
  final String mountPoint;
  final int total;
  final int used;
  final int free;

  DiskInfo({
    required this.device,
    required this.mountPoint,
    required this.total,
    required this.used,
    required this.free,
  });

  double get percent => total > 0 ? (used / total) * 100 : 0;
}

class DiskIoInfo {
  final int readBytesPerSec;
  final int writeBytesPerSec;

  DiskIoInfo({required this.readBytesPerSec, required this.writeBytesPerSec});
}

class NetworkInfo {
  final int bytesRecv;
  final int bytesSent;

  NetworkInfo({required this.bytesRecv, required this.bytesSent});
}
