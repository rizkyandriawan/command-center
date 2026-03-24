import 'package:flutter/material.dart';
import '../models/process_info.dart';
import '../theme.dart';
import '../widgets/mini_chart.dart';
import '../widgets/usage_bar.dart';

class PerformancePage extends StatelessWidget {
  final SystemStats stats;
  final List<double> cpuHistory;
  final List<double> memHistory;
  final List<double> netRecvHistory;
  final List<double> netSentHistory;
  final List<double> diskReadHistory;
  final List<double> diskWriteHistory;

  const PerformancePage({
    super.key,
    required this.stats,
    required this.cpuHistory,
    required this.memHistory,
    required this.netRecvHistory,
    required this.netSentHistory,
    required this.diskReadHistory,
    required this.diskWriteHistory,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top summary cards
          Row(
            children: [
              _summaryCard(
                'CPU',
                '${stats.cpuPercent.toStringAsFixed(1)}%',
                stats.cpuPercent,
                AppTheme.chartBlue,
                '${stats.perCpuPercent.length} cores',
              ),
              const SizedBox(width: 12),
              _summaryCard(
                'Memory',
                '${stats.memoryPercent.toStringAsFixed(1)}%',
                stats.memoryPercent,
                AppTheme.chartPurple,
                '${formatBytes(stats.memoryUsed)} / ${formatBytes(stats.memoryTotal)}',
              ),
              const SizedBox(width: 12),
              _summaryCard(
                'Swap',
                '${stats.swapPercent.toStringAsFixed(1)}%',
                stats.swapPercent,
                AppTheme.chartOrange,
                '${formatBytes(stats.swapUsed)} / ${formatBytes(stats.swapTotal)}',
              ),
              const SizedBox(width: 12),
              _summaryCard(
                'Uptime',
                stats.uptimeFormatted,
                0,
                AppTheme.chartGreen,
                'Load: ${stats.loadAvg1.toStringAsFixed(2)}',
                showRing: false,
              ),
            ],
          ),

          const SizedBox(height: 20),

          // CPU Chart
          _sectionTitle('CPU Usage'),
          const SizedBox(height: 8),
          MiniChart(
            data: cpuHistory,
            color: AppTheme.chartBlue,
            height: 150,
          ),
          const SizedBox(height: 4),
          // Per-core bars
          if (stats.perCpuPercent.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: List.generate(stats.perCpuPercent.length, (i) {
                return SizedBox(
                  width: 150,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 55,
                        child: Text('Core $i',
                            style: const TextStyle(
                                fontSize: 11, color: AppTheme.textSecondary)),
                      ),
                      Expanded(
                        child: UsageBar(
                          percent: stats.perCpuPercent[i],
                          color: AppTheme.chartBlue,
                          height: 6,
                        ),
                      ),
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${stats.perCpuPercent[i].toStringAsFixed(0)}%',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                              fontSize: 11, color: AppTheme.textSecondary),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ),
          ],

          const SizedBox(height: 24),

          // Memory Chart
          _sectionTitle('Memory Usage'),
          const SizedBox(height: 8),
          MiniChart(
            data: memHistory,
            color: AppTheme.chartPurple,
            height: 150,
          ),
          const SizedBox(height: 8),
          _memoryDetails(),

          const SizedBox(height: 24),

          // Disk
          _sectionTitle('Disk'),
          const SizedBox(height: 8),
          // Disk I/O charts
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.arrow_downward,
                            size: 14, color: AppTheme.chartGreen),
                        const SizedBox(width: 4),
                        Text(
                          'Read: ${formatBytesPerSec(stats.diskIo.readBytesPerSec)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    MiniChart(
                      data: diskReadHistory,
                      color: AppTheme.chartGreen,
                      maxY: _autoMax(diskReadHistory),
                      height: 100,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.arrow_upward,
                            size: 14, color: AppTheme.chartOrange),
                        const SizedBox(width: 4),
                        Text(
                          'Write: ${formatBytesPerSec(stats.diskIo.writeBytesPerSec)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    MiniChart(
                      data: diskWriteHistory,
                      color: AppTheme.chartOrange,
                      maxY: _autoMax(diskWriteHistory),
                      height: 100,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Disk space cards
          ...stats.disks.entries.map((e) => _diskCard(e.value)),

          const SizedBox(height: 24),

          // Network
          _sectionTitle('Network'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.arrow_downward,
                            size: 14, color: AppTheme.chartBlue),
                        const SizedBox(width: 4),
                        Text(
                          'Receive: ${formatBytesPerSec(stats.network.bytesRecv)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    MiniChart(
                      data: netRecvHistory,
                      color: AppTheme.chartBlue,
                      maxY: _autoMax(netRecvHistory),
                      height: 100,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.arrow_upward,
                            size: 14, color: AppTheme.chartOrange),
                        const SizedBox(width: 4),
                        Text(
                          'Send: ${formatBytesPerSec(stats.network.bytesSent)}',
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    MiniChart(
                      data: netSentHistory,
                      color: AppTheme.chartOrange,
                      maxY: _autoMax(netSentHistory),
                      height: 100,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  double _autoMax(List<double> data) {
    if (data.isEmpty) return 1024;
    final m = data.reduce((a, b) => a > b ? a : b);
    return m < 1024 ? 1024 : m * 1.2;
  }

  Widget _sectionTitle(String title) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
    );
  }

  Widget _summaryCard(
    String label,
    String value,
    double percent,
    Color color,
    String subtitle, {
    bool showRing = true,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    fontSize: 12, color: AppTheme.textSecondary)),
            const SizedBox(height: 8),
            if (showRing)
              Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: CircularProgressIndicator(
                      value: (percent / 100).clamp(0.0, 1.0),
                      strokeWidth: 4,
                      backgroundColor: AppTheme.surfaceLight,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(value,
                            style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w600,
                                color: color)),
                        Text(subtitle,
                            style: const TextStyle(
                                fontSize: 11,
                                color: AppTheme.textSecondary)),
                      ],
                    ),
                  ),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: color)),
                  Text(subtitle,
                      style: const TextStyle(
                          fontSize: 11, color: AppTheme.textSecondary)),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _memoryDetails() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          _memItem('Total', formatBytes(stats.memoryTotal)),
          _memItem('Used', formatBytes(stats.memoryUsed)),
          _memItem('Available', formatBytes(stats.memoryAvailable)),
          _memItem('Swap Used', formatBytes(stats.swapUsed)),
        ],
      ),
    );
  }

  Widget _memItem(String label, String value) {
    return Expanded(
      child: Column(
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 11, color: AppTheme.textSecondary)),
          const SizedBox(height: 2),
          Text(value,
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textPrimary)),
        ],
      ),
    );
  }

  Widget _diskCard(DiskInfo disk) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.storage,
                  size: 16, color: AppTheme.textSecondary),
              const SizedBox(width: 8),
              Expanded(
                child: Text('${disk.device}  →  ${disk.mountPoint}',
                    style: const TextStyle(fontSize: 12),
                    overflow: TextOverflow.ellipsis),
              ),
              Text(
                '${formatBytes(disk.used)} / ${formatBytes(disk.total)}',
                style: const TextStyle(
                    fontSize: 12, color: AppTheme.textSecondary),
              ),
            ],
          ),
          const SizedBox(height: 8),
          UsageBar(
            percent: disk.percent,
            color: disk.percent > 90
                ? AppTheme.danger
                : disk.percent > 70
                    ? AppTheme.warning
                    : AppTheme.chartGreen,
            height: 6,
          ),
        ],
      ),
    );
  }
}
