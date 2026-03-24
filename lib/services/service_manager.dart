import 'dart:io';
import '../models/service_info.dart';

class ServiceManager {
  Future<List<ServiceInfo>> listServices() async {
    final results = await Future.wait([
      _listScope(ServiceScope.system),
      _listScope(ServiceScope.user),
    ]);
    return [...results[0], ...results[1]];
  }

  Future<List<ServiceInfo>> _listScope(ServiceScope scope) async {
    final isUser = scope == ServiceScope.user;

    // Step 1: Get loaded/active units from list-units
    final unitsResult = await Process.run('systemctl', [
      if (isUser) '--user',
      'list-units',
      '--type=service',
      '--all',
      '--no-pager',
      '--plain',
      '--no-legend',
    ]);

    final knownUnits = <String, _RawUnit>{};
    if (unitsResult.exitCode == 0) {
      for (final line in (unitsResult.stdout as String)
          .split('\n')
          .where((l) => l.trim().isNotEmpty)) {
        final parts = line.trim().split(RegExp(r'\s+'));
        if (parts.length < 4) continue;
        final name = parts[0];
        knownUnits[name] = _RawUnit(
          name: name,
          load: parts[1],
          active: parts[2],
          sub: parts[3],
          desc: parts.length > 4 ? parts.sublist(4).join(' ') : name,
        );
      }
    }

    // Step 2: Get ALL installed unit files (catches disabled/dead services)
    final filesResult = await Process.run('systemctl', [
      if (isUser) '--user',
      'list-unit-files',
      '--type=service',
      '--no-pager',
      '--plain',
      '--no-legend',
    ]);

    if (filesResult.exitCode == 0) {
      for (final line in (filesResult.stdout as String)
          .split('\n')
          .where((l) => l.trim().isNotEmpty)) {
        final parts = line.trim().split(RegExp(r'\s+'));
        if (parts.isEmpty) continue;
        final name = parts[0];
        // Skip template units (contain @)
        if (name.contains('@') && !name.contains('@.')) continue;
        if (knownUnits.containsKey(name)) continue;
        // This is a unit file not in list-units — disabled/dead
        knownUnits[name] = _RawUnit(
          name: name,
          load: 'loaded',
          active: 'inactive',
          sub: 'dead',
          desc: name.replaceAll('.service', ''),
        );
      }
    }

    // Step 3: Batch fetch properties for all units to get descriptions & runtime info
    final allNames = knownUnits.keys.toList();
    final propMap = <String, _UnitProps>{};

    // Process in batches of 50 to avoid arg limits
    for (int i = 0; i < allNames.length; i += 50) {
      final batch = allNames.sublist(
          i, i + 50 > allNames.length ? allNames.length : i + 50);
      final showResult = await Process.run('systemctl', [
        if (isUser) '--user',
        'show',
        ...batch,
        '--property=Id,MainPID,MemoryCurrent,ActiveEnterTimestamp,Description,ActiveState,SubState,LoadState',
        '--no-pager',
      ]);
      if (showResult.exitCode == 0) {
        for (final block in (showResult.stdout as String).split('\n\n')) {
          String? id;
          int pid = 0;
          int mem = 0;
          String timestamp = '';
          String desc = '';
          String activeState = '';
          String subState = '';
          String loadState = '';
          for (final line in block.split('\n')) {
            if (line.startsWith('Id=')) id = line.substring(3);
            if (line.startsWith('MainPID=')) {
              pid = int.tryParse(line.substring(8)) ?? 0;
            }
            if (line.startsWith('MemoryCurrent=')) {
              final val = line.substring(14);
              if (val != '[not set]') mem = int.tryParse(val) ?? 0;
            }
            if (line.startsWith('ActiveEnterTimestamp=')) {
              timestamp = line.substring(20).trim();
            }
            if (line.startsWith('Description=')) {
              desc = line.substring(12);
            }
            if (line.startsWith('ActiveState=')) {
              activeState = line.substring(12);
            }
            if (line.startsWith('SubState=')) {
              subState = line.substring(9);
            }
            if (line.startsWith('LoadState=')) {
              loadState = line.substring(10);
            }
          }
          if (id != null) {
            propMap[id] = _UnitProps(
              pid: pid,
              mem: mem,
              timestamp: timestamp,
              desc: desc,
              activeState: activeState,
              subState: subState,
              loadState: loadState,
            );
          }
        }
      }
    }

    // Step 4: Build final list
    final services = <ServiceInfo>[];
    for (final u in knownUnits.values) {
      final props = propMap[u.name];
      // Use props for accurate state, fall back to list-units data
      services.add(ServiceInfo(
        name: u.name,
        description: props?.desc ?? u.desc,
        loadState: props?.loadState ?? u.load,
        activeState: props?.activeState ?? u.active,
        subState: props?.subState ?? u.sub,
        mainPid: props?.pid ?? 0,
        memoryBytes: props?.mem ?? 0,
        activeTimestamp: props?.timestamp ?? '',
        scope: scope,
      ));
    }

    // Filter out not-found units
    services.removeWhere((s) => s.loadState == 'not-found');

    return services;
  }

  /// Start/stop/restart a service. Returns error message or null on success.
  Future<String?> controlService(
      String name, String action, ServiceScope scope) async {
    final isUser = scope == ServiceScope.user;

    ProcessResult result;
    if (isUser) {
      result = await Process.run('systemctl', ['--user', action, name]);
    } else {
      // Use pkexec for graphical sudo prompt
      result =
          await Process.run('pkexec', ['systemctl', action, name]);
    }

    if (result.exitCode != 0) {
      final err = (result.stderr as String).trim();
      return err.isNotEmpty
          ? err
          : 'Failed with exit code ${result.exitCode}';
    }
    return null;
  }
}

class _RawUnit {
  final String name, load, active, sub, desc;
  _RawUnit({
    required this.name,
    required this.load,
    required this.active,
    required this.sub,
    required this.desc,
  });
}

class _UnitProps {
  final int pid, mem;
  final String timestamp, desc, activeState, subState, loadState;
  _UnitProps({
    required this.pid,
    required this.mem,
    required this.timestamp,
    required this.desc,
    required this.activeState,
    required this.subState,
    required this.loadState,
  });
}
