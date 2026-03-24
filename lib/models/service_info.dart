enum ServiceScope { system, user }

class ServiceInfo {
  final String name;
  final String description;
  final String loadState;   // loaded, not-found, masked
  final String activeState; // active, inactive, failed, activating, deactivating
  final String subState;    // running, exited, dead, failed, waiting
  final int mainPid;
  final int memoryBytes;
  final String activeTimestamp;
  final ServiceScope scope;

  ServiceInfo({
    required this.name,
    required this.description,
    required this.loadState,
    required this.activeState,
    required this.subState,
    required this.mainPid,
    required this.memoryBytes,
    required this.activeTimestamp,
    required this.scope,
  });

  bool get isRunning => activeState == 'active';
  bool get isFailed => activeState == 'failed';
  bool get isLoaded => loadState == 'loaded';

  String get statusLabel {
    if (isFailed) return 'Failed';
    if (activeState == 'activating') return 'Starting...';
    if (activeState == 'deactivating') return 'Stopping...';
    if (isRunning) {
      return subState == 'running' ? 'Running' : 'Active ($subState)';
    }
    return 'Stopped';
  }

  String get memoryFormatted {
    if (memoryBytes <= 0) return '-';
    if (memoryBytes < 1024) return '$memoryBytes B';
    if (memoryBytes < 1024 * 1024) return '${(memoryBytes / 1024).toStringAsFixed(1)} KB';
    if (memoryBytes < 1024 * 1024 * 1024) {
      return '${(memoryBytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(memoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GB';
  }

  /// Short name without .service suffix
  String get shortName => name.replaceAll('.service', '');
}
