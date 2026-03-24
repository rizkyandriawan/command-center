import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models/process_info.dart';
import 'services/system_service.dart';
import 'pages/processes_page.dart';
import 'pages/performance_page.dart';
import 'pages/services_page.dart';
import 'theme.dart';

void main() {
  runApp(const TaskManagerApp());
}

class TaskManagerApp extends StatelessWidget {
  const TaskManagerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Task Manager',
      theme: AppTheme.darkTheme,
      debugShowCheckedModeBanner: false,
      home: const TaskManagerHome(),
    );
  }
}

class TaskManagerHome extends StatefulWidget {
  const TaskManagerHome({super.key});

  @override
  State<TaskManagerHome> createState() => _TaskManagerHomeState();
}

class _TaskManagerHomeState extends State<TaskManagerHome> {
  final _systemService = SystemService();
  int _currentTab = 0;
  Timer? _timer;
  bool _refreshingProcesses = false;

  List<ProcessInfo> _processes = [];
  SystemStats? _stats;

  // History buffers (60 data points = 60 seconds)
  static const _historySize = 60;
  final List<double> _cpuHistory = List.generate(_historySize, (_) => 0.0);
  final List<double> _memHistory = List.generate(_historySize, (_) => 0.0);
  final List<double> _netRecvHistory = List.generate(_historySize, (_) => 0.0);
  final List<double> _netSentHistory = List.generate(_historySize, (_) => 0.0);
  final List<double> _diskReadHistory = List.generate(_historySize, (_) => 0.0);
  final List<double> _diskWriteHistory = List.generate(_historySize, (_) => 0.0);

  // Global keys to access child page search
  final _processesKey = GlobalKey<ProcessesPageState>();
  final _servicesKey = GlobalKey<ServicesPageState>();
  final _mainFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _mainFocus.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final stats = _systemService.getSystemStatsSync();

      _cpuHistory.removeAt(0);
      _cpuHistory.add(stats.cpuPercent);
      _memHistory.removeAt(0);
      _memHistory.add(stats.memoryPercent);
      _netRecvHistory.removeAt(0);
      _netRecvHistory.add(stats.network.bytesRecv.toDouble());
      _netSentHistory.removeAt(0);
      _netSentHistory.add(stats.network.bytesSent.toDouble());
      _diskReadHistory.removeAt(0);
      _diskReadHistory.add(stats.diskIo.readBytesPerSec.toDouble());
      _diskWriteHistory.removeAt(0);
      _diskWriteHistory.add(stats.diskIo.writeBytesPerSec.toDouble());

      if (!mounted) return;
      setState(() => _stats = stats);

      if (_currentTab == 0 && !_refreshingProcesses) {
        _refreshingProcesses = true;
        final processes = await _systemService.getProcesses();
        if (mounted) {
          setState(() => _processes = processes);
        }
        _refreshingProcesses = false;
      }
    } catch (e) {
      debugPrint('Refresh error: $e');
      _refreshingProcesses = false;
    }
  }

  void _onKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;

    // Get the active page's search state
    final bool isSearchFocused;
    if (_currentTab == 0) {
      isSearchFocused = _processesKey.currentState?.isSearchFocused ?? false;
    } else if (_currentTab == 2) {
      isSearchFocused = _servicesKey.currentState?.isSearchFocused ?? false;
    } else {
      return; // Performance tab has no search
    }

    // If search is already focused, let it handle events
    if (isSearchFocused) return;

    // Escape clears search
    if (event.logicalKey == LogicalKeyboardKey.escape) {
      if (_currentTab == 0) {
        _processesKey.currentState?.clearSearch();
      } else if (_currentTab == 2) {
        _servicesKey.currentState?.clearSearch();
      }
      return;
    }

    // Printable character → focus the active tab's search field
    final char = event.character;
    if (char != null &&
        char.isNotEmpty &&
        !event.logicalKey.keyLabel.startsWith('Arrow')) {
      if (_currentTab == 0) {
        _processesKey.currentState?.focusSearch();
      } else if (_currentTab == 2) {
        _servicesKey.currentState?.focusSearch();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardListener(
      focusNode: _mainFocus,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: Scaffold(
        body: Column(
          children: [
            // Title bar
            Container(
              color: AppTheme.surface,
              child: Row(
                children: [
                  const SizedBox(width: 16),
                  const Icon(Icons.monitor_heart_outlined,
                      size: 18, color: AppTheme.accent),
                  const SizedBox(width: 8),
                  const Text('Task Manager',
                      style: TextStyle(
                          fontSize: 13, fontWeight: FontWeight.w500)),
                  const SizedBox(width: 24),
                  _tab('Processes', 0),
                  _tab('Performance', 1),
                  _tab('Services', 2),
                  const Spacer(),
                  if (_stats != null) ...[
                    _miniStat('CPU',
                        '${_stats!.cpuPercent.toStringAsFixed(0)}%',
                        AppTheme.chartBlue),
                    const SizedBox(width: 16),
                    _miniStat('MEM',
                        '${_stats!.memoryPercent.toStringAsFixed(0)}%',
                        AppTheme.chartPurple),
                    const SizedBox(width: 16),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: AppTheme.border),

            // Content
            Expanded(
              child: _stats == null
                  ? const Center(
                      child:
                          CircularProgressIndicator(color: AppTheme.accent))
                  : IndexedStack(
                      index: _currentTab,
                      children: [
                        ProcessesPage(
                          key: _processesKey,
                          processes: _processes,
                          systemService: _systemService,
                        ),
                        PerformancePage(
                          stats: _stats!,
                          cpuHistory: _cpuHistory,
                          memHistory: _memHistory,
                          netRecvHistory: _netRecvHistory,
                          netSentHistory: _netSentHistory,
                          diskReadHistory: _diskReadHistory,
                          diskWriteHistory: _diskWriteHistory,
                        ),
                        ServicesPage(key: _servicesKey),
                      ],
                    ),
            ),

            // Status bar
            Container(
              color: AppTheme.surface,
              padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Row(
                children: [
                  Text('${_processes.length} processes',
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.textSecondary)),
                  const Spacer(),
                  if (_stats != null)
                    Text(
                      'Uptime: ${_stats!.uptimeFormatted}  •  Load: ${_stats!.loadAvg1.toStringAsFixed(2)} / ${_stats!.loadAvg5.toStringAsFixed(2)} / ${_stats!.loadAvg15.toStringAsFixed(2)}',
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.textSecondary),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(String label, int index) {
    final active = _currentTab == index;
    return GestureDetector(
      onTap: () {
        setState(() => _currentTab = index);
        // Return focus to main so keyboard listener works
        _mainFocus.requestFocus();
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: active ? AppTheme.accent : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: active ? AppTheme.accent : AppTheme.textSecondary,
            fontWeight: active ? FontWeight.w600 : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Row(
      children: [
        Text(label,
            style:
                const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
        const SizedBox(width: 4),
        Text(value,
            style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600, color: color)),
      ],
    );
  }
}
