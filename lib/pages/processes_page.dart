import 'package:flutter/material.dart';
import '../models/process_info.dart';
import '../services/system_service.dart';
import '../theme.dart';
import '../widgets/usage_bar.dart';

class ProcessesPage extends StatefulWidget {
  final List<ProcessInfo> processes;
  final SystemService systemService;

  const ProcessesPage({
    super.key,
    required this.processes,
    required this.systemService,
  });

  @override
  State<ProcessesPage> createState() => ProcessesPageState();
}

class ProcessesPageState extends State<ProcessesPage> {
  ProcColumn _sortColumn = ProcColumn.memory;
  bool _sortAscending = false;
  String _filter = '';
  int? _selectedPid;
  final _searchController = TextEditingController();
  final _searchFocus = FocusNode();

  bool get isSearchFocused => _searchFocus.hasFocus;
  void focusSearch() => _searchFocus.requestFocus();
  void clearSearch() {
    _searchController.clear();
    setState(() => _filter = '');
  }

  // Visible columns (name is always visible)
  List<ProcColumn> _visibleColumns = [
    ProcColumn.name,
    ProcColumn.pid,
    ProcColumn.status,
    ProcColumn.cpu,
    ProcColumn.memory,
  ];

  // Section collapsed state
  final Map<ProcessCategory, bool> _sectionCollapsed = {
    ProcessCategory.app: false,
    ProcessCategory.background: false,
    ProcessCategory.system: true,
  };

  // Expanded groups (by leader PID)
  final Set<int> _expandedGroups = {};

  /// Build process groups from flat list
  List<ProcessGroup> _buildGroups(List<ProcessInfo> procs) {
    final byPid = <int, ProcessInfo>{};
    for (final p in procs) {
      byPid[p.pid] = p;
    }

    final windowPids = <int>{};
    for (final p in procs) {
      if (p.windowTitle != null) windowPids.add(p.pid);
    }

    final childToLeader = <int, int>{};
    for (final p in procs) {
      if (windowPids.contains(p.pid)) continue;
      int? current = p.ppid;
      for (int i = 0; i < 20 && current != null && current > 1; i++) {
        if (windowPids.contains(current)) {
          final leader = byPid[current];
          if (leader != null && leader.name == p.name) {
            childToLeader[p.pid] = current;
          }
          break;
        }
        current = byPid[current]?.ppid;
      }
    }

    final groupChildren = <int, List<ProcessInfo>>{};
    final ungrouped = <ProcessInfo>[];

    for (final p in procs) {
      final leader = childToLeader[p.pid];
      if (leader != null) {
        groupChildren.putIfAbsent(leader, () => []).add(p);
      } else {
        ungrouped.add(p);
      }
    }

    return ungrouped
        .map((p) => ProcessGroup(
              leader: p,
              children: groupChildren[p.pid] ?? [],
            ))
        .toList();
  }

  List<ProcessGroup> _filterGroups(List<ProcessGroup> groups) {
    if (_filter.isEmpty) return groups;
    final f = _filter.toLowerCase();
    return groups.where((g) {
      return g.displayName.toLowerCase().contains(f) ||
          g.leader.name.toLowerCase().contains(f) ||
          g.leader.command.toLowerCase().contains(f) ||
          g.leader.pid.toString().contains(f) ||
          g.leader.portsFormatted.contains(f) ||
          g.children.any((c) =>
              c.name.toLowerCase().contains(f) ||
              c.pid.toString().contains(f));
    }).toList();
  }

  List<ProcessGroup> _sortGroups(List<ProcessGroup> groups) {
    final sorted = List<ProcessGroup>.from(groups);
    sorted.sort((a, b) {
      int cmp;
      switch (_sortColumn) {
        case ProcColumn.name:
          cmp = a.displayName
              .toLowerCase()
              .compareTo(b.displayName.toLowerCase());
        case ProcColumn.pid:
          cmp = a.leader.pid.compareTo(b.leader.pid);
        case ProcColumn.status:
          cmp = a.leader.status.compareTo(b.leader.status);
        case ProcColumn.cpu:
          cmp = a.totalCpu.compareTo(b.totalCpu);
        case ProcColumn.memory:
          cmp = a.totalMemory.compareTo(b.totalMemory);
        case ProcColumn.user:
          cmp = a.leader.user.compareTo(b.leader.user);
        case ProcColumn.ports:
          cmp = a.leader.portsFormatted.compareTo(b.leader.portsFormatted);
        case ProcColumn.command:
          cmp = a.leader.command.compareTo(b.leader.command);
        case ProcColumn.exePath:
          cmp = a.leader.exePath.compareTo(b.leader.exePath);
        case ProcColumn.ppid:
          cmp = a.leader.ppid.compareTo(b.leader.ppid);
      }
      return _sortAscending ? cmp : -cmp;
    });
    return sorted;
  }

  void _sort(ProcColumn col) {
    setState(() {
      if (_sortColumn == col) {
        _sortAscending = !_sortAscending;
      } else {
        _sortColumn = col;
        _sortAscending = false;
      }
    });
  }

  void _showColumnPicker(BuildContext context, Offset position) {
    final allColumns = ProcColumn.values;
    showMenu<ProcColumn>(
      context: context,
      position: RelativeRect.fromLTRB(
          position.dx, position.dy, position.dx + 1, position.dy + 1),
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: AppTheme.border),
      ),
      items: allColumns.map((col) {
        final isVisible = _visibleColumns.contains(col);
        final isName = col == ProcColumn.name; // always shown
        return PopupMenuItem<ProcColumn>(
          enabled: !isName,
          height: 32,
          value: col,
          child: Row(
            children: [
              SizedBox(
                width: 20,
                child: isVisible
                    ? Icon(Icons.check,
                        size: 14,
                        color: isName
                            ? AppTheme.textSecondary
                            : AppTheme.accent)
                    : null,
              ),
              const SizedBox(width: 8),
              Text(
                col.label,
                style: TextStyle(
                  fontSize: 12,
                  color: isName ? AppTheme.textSecondary : AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    ).then((selected) {
      if (selected == null || selected == ProcColumn.name) return;
      setState(() {
        if (_visibleColumns.contains(selected)) {
          _visibleColumns.remove(selected);
        } else {
          // Insert after name, maintaining enum order
          final idx = ProcColumn.values.indexOf(selected);
          int insertAt = 1;
          for (int i = 1; i < _visibleColumns.length; i++) {
            if (ProcColumn.values.indexOf(_visibleColumns[i]) < idx) {
              insertAt = i + 1;
            }
          }
          _visibleColumns.insert(insertAt, selected);
        }
      });
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allGroups = _buildGroups(widget.processes);
    final filtered = _filterGroups(allGroups);

    final apps = _sortGroups(
        filtered.where((g) => g.category == ProcessCategory.app).toList());
    final bg = _sortGroups(filtered
        .where((g) => g.category == ProcessCategory.background)
        .toList());
    final sys = _sortGroups(
        filtered.where((g) => g.category == ProcessCategory.system).toList());

    final totalCount = filtered.fold(0, (sum, g) => sum + g.processCount);

    return Column(
      children: [
        // Search & actions bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              SizedBox(
                width: 260,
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
              const Spacer(),
              Text('$totalCount processes',
                  style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(width: 12),
              _buildActionButton(
                'End task',
                Icons.close,
                _selectedPid != null ? () => _endTask(false) : null,
              ),
              const SizedBox(width: 8),
              _buildActionButton(
                'Kill',
                Icons.dangerous_outlined,
                _selectedPid != null ? () => _endTask(true) : null,
                color: AppTheme.danger,
              ),
            ],
          ),
        ),

        // Table header — right-click for column picker
        GestureDetector(
          onSecondaryTapDown: (details) =>
              _showColumnPicker(context, details.globalPosition),
          child: Container(
            color: AppTheme.surface,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: _visibleColumns
                  .map((col) => _header(col))
                  .toList(),
            ),
          ),
        ),
        const Divider(height: 1, color: AppTheme.border),

        // Grouped list
        Expanded(
          child: ListView(
            children: [
              if (apps.isNotEmpty)
                _buildSection('Apps', ProcessCategory.app, apps),
              if (bg.isNotEmpty)
                _buildSection(
                    'Background processes', ProcessCategory.background, bg),
              if (sys.isNotEmpty)
                _buildSection(
                    'System processes', ProcessCategory.system, sys),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSection(
      String title, ProcessCategory cat, List<ProcessGroup> groups) {
    final collapsed = _sectionCollapsed[cat] ?? false;
    final procCount = groups.fold(0, (sum, g) => sum + g.processCount);
    final totalCpu = groups.fold(0.0, (sum, g) => sum + g.totalCpu);
    final totalMem = groups.fold(0, (sum, g) => sum + g.totalMemory);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: () => setState(() => _sectionCollapsed[cat] = !collapsed),
          child: Container(
            color: AppTheme.background,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: [
                Icon(
                  collapsed ? Icons.chevron_right : Icons.expand_more,
                  size: 18,
                  color: AppTheme.textSecondary,
                ),
                const SizedBox(width: 4),
                Text(
                  '$title ($procCount)',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const Spacer(),
                if (totalCpu > 0.1)
                  Text(
                    '${totalCpu.toStringAsFixed(1)}% CPU',
                    style: const TextStyle(
                        fontSize: 11, color: AppTheme.textSecondary),
                  ),
                const SizedBox(width: 16),
                Text(
                  formatBytes(totalMem),
                  style: const TextStyle(
                      fontSize: 11, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppTheme.border),
        if (!collapsed)
          ...groups
              .asMap()
              .entries
              .expand((e) => _groupRows(e.value, e.key)),
      ],
    );
  }

  List<Widget> _groupRows(ProcessGroup group, int index) {
    final hasChildren = group.children.isNotEmpty;
    final expanded = _expandedGroups.contains(group.leader.pid);
    final widgets = <Widget>[
      _groupLeaderRow(group, index, hasChildren, expanded),
    ];
    if (hasChildren && expanded) {
      for (int i = 0; i < group.children.length; i++) {
        widgets.add(_childRow(group.children[i], i));
      }
    }
    return widgets;
  }

  Widget _cellForColumn(ProcColumn col, ProcessInfo p,
      {ProcessGroup? group, bool isChild = false}) {
    final fontSize = isChild ? 11.5 : 12.5;
    final color = AppTheme.textSecondary;

    switch (col) {
      case ProcColumn.name:
        // Handled separately in leader/child row
        return const SizedBox.shrink();
      case ProcColumn.pid:
        return Text('${p.pid}', style: TextStyle(fontSize: fontSize, color: color));
      case ProcColumn.status:
        return Text(p.status,
            style: TextStyle(
                fontSize: fontSize,
                color: p.status == 'Running' ? AppTheme.success : color));
      case ProcColumn.cpu:
        final cpuVal = group?.totalCpu ?? p.cpuPercent;
        return Row(
          children: [
            SizedBox(
              width: 45,
              child: Text(
                cpuVal < 0.1 ? '0%' : '${cpuVal.toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: fontSize,
                  color: cpuVal > 50
                      ? AppTheme.danger
                      : cpuVal > 20
                          ? AppTheme.warning
                          : color,
                ),
              ),
            ),
            Expanded(
              child: UsageBar(
                percent: cpuVal,
                color: cpuVal > 50
                    ? AppTheme.danger
                    : cpuVal > 20
                        ? AppTheme.warning
                        : AppTheme.accent,
                height: isChild ? 2 : 3,
              ),
            ),
          ],
        );
      case ProcColumn.memory:
        final memStr =
            group != null ? group.totalMemoryFormatted : p.memoryFormatted;
        return Text(memStr, style: TextStyle(fontSize: fontSize, color: color));
      case ProcColumn.user:
        return Text(p.user,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: fontSize, color: color));
      case ProcColumn.ports:
        return Text(p.portsFormatted,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
                fontSize: fontSize,
                color: p.ports.isNotEmpty ? AppTheme.accent : color));
      case ProcColumn.command:
        return Tooltip(
          message: p.command,
          waitDuration: const Duration(milliseconds: 400),
          textStyle: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(p.command,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, color: color)),
        );
      case ProcColumn.exePath:
        return Tooltip(
          message: p.exePath.isNotEmpty ? p.exePath : '(unavailable)',
          waitDuration: const Duration(milliseconds: 400),
          textStyle: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            border: Border.all(color: AppTheme.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
              p.exePath.isNotEmpty ? p.exePath : '',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: fontSize, color: color)),
        );
      case ProcColumn.ppid:
        return Text('${p.ppid}',
            style: TextStyle(fontSize: fontSize, color: color));
    }
  }

  Widget _groupLeaderRow(
      ProcessGroup group, int index, bool hasChildren, bool expanded) {
    final p = group.leader;
    final selected = p.pid == _selectedPid;
    final displayName = group.displayName;

    return GestureDetector(
      onTap: () => setState(() => _selectedPid = selected ? null : p.pid),
      child: Container(
        height: 30,
        color: selected
            ? AppTheme.accentDim.withOpacity(0.3)
            : index.isEven
                ? Colors.transparent
                : AppTheme.surface.withOpacity(0.15),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: _visibleColumns.map((col) {
            if (col == ProcColumn.name) {
              return Expanded(
                flex: col.flex,
                child: Row(
                  children: [
                    if (hasChildren)
                      GestureDetector(
                        onTap: () {
                          setState(() {
                            if (expanded) {
                              _expandedGroups.remove(p.pid);
                            } else {
                              _expandedGroups.add(p.pid);
                            }
                          });
                        },
                        child: Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: Icon(
                            expanded
                                ? Icons.expand_more
                                : Icons.chevron_right,
                            size: 16,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      )
                    else
                      const SizedBox(width: 18),
                    if (p.category == ProcessCategory.app)
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.web_asset,
                            size: 14, color: AppTheme.accent),
                      ),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              displayName,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.category == ProcessCategory.app
                                    ? AppTheme.textPrimary
                                    : AppTheme.textSecondary,
                              ),
                            ),
                          ),
                          if (hasChildren)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 5, vertical: 1),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceLight,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  '${group.processCount}',
                                  style: const TextStyle(
                                      fontSize: 10,
                                      color: AppTheme.textSecondary),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }
            return Expanded(
              flex: col.flex,
              child: _cellForColumn(col, p, group: group),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _childRow(ProcessInfo p, int index) {
    final selected = p.pid == _selectedPid;

    return GestureDetector(
      onTap: () => setState(() => _selectedPid = selected ? null : p.pid),
      child: Container(
        height: 28,
        color: selected
            ? AppTheme.accentDim.withOpacity(0.3)
            : AppTheme.surface.withOpacity(0.15),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: _visibleColumns.map((col) {
            if (col == ProcColumn.name) {
              return Expanded(
                flex: col.flex,
                child: Row(
                  children: [
                    const SizedBox(width: 40),
                    Expanded(
                      child: Text(
                        p.name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            return Expanded(
              flex: col.flex,
              child: _cellForColumn(col, p, isChild: true),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _header(ProcColumn col) {
    final active = _sortColumn == col;
    return Expanded(
      flex: col.flex,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _sort(col),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              Text(
                col.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? AppTheme.accent : AppTheme.textSecondary,
                ),
              ),
              if (active)
                Icon(
                  _sortAscending
                      ? Icons.arrow_upward
                      : Icons.arrow_downward,
                  size: 14,
                  color: AppTheme.accent,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildActionButton(
      String label, IconData icon, VoidCallback? onPressed,
      {Color color = AppTheme.textPrimary}) {
    return SizedBox(
      height: 30,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        icon: Icon(icon,
            size: 14,
            color: onPressed != null ? color : AppTheme.textSecondary),
        label: Text(label,
            style: TextStyle(
                fontSize: 12,
                color: onPressed != null ? color : AppTheme.textSecondary)),
        style: OutlinedButton.styleFrom(
          side: BorderSide(
              color: onPressed != null
                  ? AppTheme.border
                  : AppTheme.border.withOpacity(0.3)),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
    );
  }

  Future<void> _endTask(bool force) async {
    if (_selectedPid == null) return;
    final ok =
        await widget.systemService.killProcess(_selectedPid!, force: force);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ok
            ? 'Process $_selectedPid terminated'
            : 'Failed to terminate process $_selectedPid'),
        backgroundColor: ok ? AppTheme.success : AppTheme.danger,
        duration: const Duration(seconds: 2),
      ));
      setState(() => _selectedPid = null);
    }
  }
}
