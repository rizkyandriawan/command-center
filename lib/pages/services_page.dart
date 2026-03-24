import 'dart:async';
import 'package:flutter/material.dart';
import '../models/service_info.dart';
import '../services/service_manager.dart';
import '../theme.dart';

class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key});

  @override
  State<ServicesPage> createState() => ServicesPageState();
}

class ServicesPageState extends State<ServicesPage> {
  final _manager = ServiceManager();
  List<ServiceInfo> _services = [];
  bool _loading = true;
  String _filter = '';
  String? _selectedService;
  Timer? _timer;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  bool get isSearchFocused => _searchFocus.hasFocus;
  void focusSearch() => _searchFocus.requestFocus();
  void clearSearch() {
    _searchController.clear();
    setState(() => _filter = '');
  }

  // Filters
  bool _showSystem = true;
  bool _showUser = true;
  bool _showRunning = true;
  bool _showStopped = true;
  bool _showFailed = true;

  // Sort
  _SortCol _sortCol = _SortCol.name;
  bool _sortAsc = true;

  @override
  void initState() {
    super.initState();
    _refresh();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    try {
      final services = await _manager.listServices();
      if (mounted) setState(() { _services = services; _loading = false; });
    } catch (e) {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<ServiceInfo> get _filtered {
    var list = _services.where((s) {
      if (!_showSystem && s.scope == ServiceScope.system) return false;
      if (!_showUser && s.scope == ServiceScope.user) return false;
      if (!_showRunning && s.isRunning) return false;
      if (!_showStopped && !s.isRunning && !s.isFailed) return false;
      if (!_showFailed && s.isFailed) return false;
      if (_filter.isNotEmpty) {
        final f = _filter.toLowerCase();
        return s.name.toLowerCase().contains(f) ||
            s.description.toLowerCase().contains(f);
      }
      return true;
    }).toList();

    list.sort((a, b) {
      int cmp;
      switch (_sortCol) {
        case _SortCol.name:
          cmp = a.shortName.toLowerCase().compareTo(b.shortName.toLowerCase());
        case _SortCol.status:
          cmp = a.statusLabel.compareTo(b.statusLabel);
        case _SortCol.scope:
          cmp = a.scope.index.compareTo(b.scope.index);
        case _SortCol.pid:
          cmp = a.mainPid.compareTo(b.mainPid);
        case _SortCol.memory:
          cmp = a.memoryBytes.compareTo(b.memoryBytes);
        case _SortCol.description:
          cmp = a.description.toLowerCase().compareTo(b.description.toLowerCase());
      }
      return _sortAsc ? cmp : -cmp;
    });

    return list;
  }

  void _sort(_SortCol col) {
    setState(() {
      if (_sortCol == col) {
        _sortAsc = !_sortAsc;
      } else {
        _sortCol = col;
        _sortAsc = true;
      }
    });
  }

  Future<void> _controlService(String action) async {
    if (_selectedService == null) return;
    final svc = _services.firstWhere((s) => s.name == _selectedService);
    final err = await _manager.controlService(svc.name, action, svc.scope);
    if (mounted) {
      if (err != null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(err, maxLines: 2, overflow: TextOverflow.ellipsis),
          backgroundColor: AppTheme.danger,
          duration: const Duration(seconds: 3),
        ));
      } else {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('${svc.shortName}: $action OK'),
          backgroundColor: AppTheme.success,
          duration: const Duration(seconds: 2),
        ));
        // Refresh after action
        await Future.delayed(const Duration(milliseconds: 500));
        _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _services.isEmpty) {
      return const Center(
          child: CircularProgressIndicator(color: AppTheme.accent));
    }

    return _buildContent();
  }

  Widget _buildContent() {
    final filtered = _filtered;
    final runningCount = _services.where((s) => s.isRunning).length;
    final failedCount = _services.where((s) => s.isFailed).length;

    return Column(
      children: [
        // Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              // Search
              SizedBox(
                width: 240,
                height: 32,
                child: TextField(
                  controller: _searchController,
                  focusNode: _searchFocus,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Type to search...',
                    hintStyle: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 13),
                    prefixIcon: const Icon(Icons.search,
                        size: 18, color: AppTheme.textSecondary),
                    suffixIcon: _filter.isNotEmpty
                        ? GestureDetector(
                            onTap: () {
                              _searchController.clear();
                              setState(() => _filter = '');
                              _searchFocus.unfocus();
                            },
                            child: const Icon(Icons.close,
                                size: 16, color: AppTheme.textSecondary),
                          )
                        : null,
                    filled: true,
                    fillColor: AppTheme.surface,
                    contentPadding: const EdgeInsets.symmetric(vertical: 0),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4),
                      borderSide:
                          const BorderSide(color: AppTheme.border, width: 1),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4),
                      borderSide:
                          const BorderSide(color: AppTheme.border, width: 1),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(4),
                      borderSide:
                          const BorderSide(color: AppTheme.accent, width: 1),
                    ),
                  ),
                  onChanged: (v) => setState(() => _filter = v),
                ),
              ),
              const SizedBox(width: 12),
              // Filter chips
              _filterChip('System', _showSystem,
                  (v) => setState(() => _showSystem = v)),
              const SizedBox(width: 4),
              _filterChip(
                  'User', _showUser, (v) => setState(() => _showUser = v)),
              const SizedBox(width: 8),
              Container(width: 1, height: 20, color: AppTheme.border),
              const SizedBox(width: 8),
              _filterChip('Running', _showRunning,
                  (v) => setState(() => _showRunning = v),
                  color: AppTheme.success),
              const SizedBox(width: 4),
              _filterChip('Stopped', _showStopped,
                  (v) => setState(() => _showStopped = v)),
              const SizedBox(width: 4),
              _filterChip('Failed', _showFailed,
                  (v) => setState(() => _showFailed = v),
                  color: AppTheme.danger),
              const Spacer(),
              // Actions
              _actionButton('Start', Icons.play_arrow, AppTheme.success,
                  _selectedService != null ? () => _controlService('start') : null),
              const SizedBox(width: 4),
              _actionButton('Stop', Icons.stop, AppTheme.danger,
                  _selectedService != null ? () => _controlService('stop') : null),
              const SizedBox(width: 4),
              _actionButton('Restart', Icons.refresh, AppTheme.accent,
                  _selectedService != null ? () => _controlService('restart') : null),
            ],
          ),
        ),

        // Stats bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          color: AppTheme.surface,
          child: Row(
            children: [
              Text('${filtered.length} services',
                  style: const TextStyle(
                      fontSize: 11, color: AppTheme.textSecondary)),
              const SizedBox(width: 16),
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                    color: AppTheme.success, shape: BoxShape.circle),
              ),
              const SizedBox(width: 4),
              Text('$runningCount running',
                  style: const TextStyle(
                      fontSize: 11, color: AppTheme.textSecondary)),
              if (failedCount > 0) ...[
                const SizedBox(width: 12),
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                      color: AppTheme.danger, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text('$failedCount failed',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.danger)),
              ],
            ],
          ),
        ),
        const Divider(height: 1, color: AppTheme.border),

        // Table header
        Container(
          color: AppTheme.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Row(
            children: [
              _header('Service', _SortCol.name, flex: 3),
              _header('Status', _SortCol.status, flex: 2),
              _header('Scope', _SortCol.scope, flex: 1),
              _header('PID', _SortCol.pid, flex: 1),
              _header('Memory', _SortCol.memory, flex: 1),
              _header('Description', _SortCol.description, flex: 4),
            ],
          ),
        ),
        const Divider(height: 1, color: AppTheme.border),

        // Service list
        Expanded(
          child: ListView.builder(
            itemCount: filtered.length,
            itemExtent: 32,
            itemBuilder: (context, index) {
              final s = filtered[index];
              final selected = s.name == _selectedService;
              return GestureDetector(
                onTap: () => setState(
                    () => _selectedService = selected ? null : s.name),
                child: Container(
                  color: selected
                      ? AppTheme.accentDim.withOpacity(0.3)
                      : index.isEven
                          ? Colors.transparent
                          : AppTheme.surface.withOpacity(0.15),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      // Name
                      Expanded(
                        flex: 3,
                        child: Text(
                          s.shortName,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: s.isFailed
                                ? AppTheme.danger
                                : s.isRunning
                                    ? AppTheme.textPrimary
                                    : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                      // Status
                      Expanded(
                        flex: 2,
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: s.isFailed
                                    ? AppTheme.danger
                                    : s.isRunning
                                        ? AppTheme.success
                                        : AppTheme.textSecondary
                                            .withOpacity(0.3),
                                shape: BoxShape.circle,
                              ),
                            ),
                            Text(
                              s.statusLabel,
                              style: TextStyle(
                                fontSize: 12,
                                color: s.isFailed
                                    ? AppTheme.danger
                                    : s.isRunning
                                        ? AppTheme.success
                                        : AppTheme.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Scope
                      Expanded(
                        flex: 1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: s.scope == ServiceScope.user
                                ? AppTheme.accent.withOpacity(0.15)
                                : AppTheme.surfaceLight,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            s.scope == ServiceScope.user ? 'user' : 'system',
                            style: TextStyle(
                              fontSize: 10,
                              color: s.scope == ServiceScope.user
                                  ? AppTheme.accent
                                  : AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ),
                      // PID
                      Expanded(
                        flex: 1,
                        child: Text(
                          s.mainPid > 0 ? '${s.mainPid}' : '-',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ),
                      // Memory
                      Expanded(
                        flex: 1,
                        child: Text(
                          s.memoryFormatted,
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ),
                      // Description
                      Expanded(
                        flex: 4,
                        child: Text(
                          s.description,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _header(String label, _SortCol col, {int flex = 1}) {
    final active = _sortCol == col;
    return Expanded(
      flex: flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _sort(col),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? AppTheme.accent : AppTheme.textSecondary,
                ),
              ),
              if (active)
                Icon(
                  _sortAsc ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 14,
                  color: AppTheme.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String label, bool active, ValueChanged<bool> onChanged,
      {Color? color}) {
    return GestureDetector(
      onTap: () => onChanged(!active),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? (color ?? AppTheme.accent).withOpacity(0.15)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: active
                ? (color ?? AppTheme.accent).withOpacity(0.4)
                : AppTheme.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            color: active ? (color ?? AppTheme.accent) : AppTheme.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _actionButton(
      String label, IconData icon, Color color, VoidCallback? onPressed) {
    return SizedBox(
      height: 28,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon,
            size: 14,
            color: onPressed != null ? color : AppTheme.textSecondary),
        label: Text(label,
            style: TextStyle(
                fontSize: 11,
                color:
                    onPressed != null ? color : AppTheme.textSecondary)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
              color: onPressed != null
                  ? AppTheme.border
                  : AppTheme.border.withOpacity(0.3)),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    );
  }
}

enum _SortCol { name, status, scope, pid, memory, description }
