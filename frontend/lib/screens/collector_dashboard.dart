import 'package:flutter/material.dart';

import '../widgets/theme_toggle_button.dart';
import 'login_screen.dart';

// ---------------------------------------------------------------------------
// MODELS (mock)
// Replace these with your real models and API calls:
//   GET   /api/collector/reports            -> reports assigned to this collector
//   PATCH /api/reports/:id/status           -> { status, remarks }
//   GET   /api/collector/schedule/today     -> today's collection stops
// The server must check that a collector can only update reports assigned
// to them.
// ---------------------------------------------------------------------------
enum ReportStatus { assigned, inProgress, resolved }

extension ReportStatusX on ReportStatus {
  String get label => switch (this) {
        ReportStatus.assigned => 'Assigned',
        ReportStatus.inProgress => 'In Progress',
        ReportStatus.resolved => 'Resolved',
      };

  Color get color => switch (this) {
        ReportStatus.assigned => const Color(0xFFFFA726),
        ReportStatus.inProgress => const Color(0xFF29B6F6),
        ReportStatus.resolved => const Color(0xFF00C853),
      };

  IconData get icon => switch (this) {
        ReportStatus.assigned => Icons.assignment_outlined,
        ReportStatus.inProgress => Icons.local_shipping_outlined,
        ReportStatus.resolved => Icons.check_circle_outline,
      };
}

class AssignedReport {
  final String reference;
  final String category;
  final String description;
  final String location;
  final DateTime reportedAt;
  final int photos;
  ReportStatus status;
  String remarks;

  AssignedReport({
    required this.reference,
    required this.category,
    required this.description,
    required this.location,
    required this.reportedAt,
    this.photos = 0,
    this.status = ReportStatus.assigned,
    this.remarks = '',
  });
}

class ScheduleStop {
  final String time;
  final String zone;
  final String wasteType;
  const ScheduleStop(this.time, this.zone, this.wasteType);
}

// ---------------------------------------------------------------------------
// COLLECTOR DASHBOARD
// ---------------------------------------------------------------------------
class CollectorDashboard extends StatefulWidget {
  const CollectorDashboard({super.key});

  @override
  State<CollectorDashboard> createState() => _CollectorDashboardState();
}

class _CollectorDashboardState extends State<CollectorDashboard> {
  // TEMPORARY mock data - remove once the backend is connected.
  final List<AssignedReport> _reports = [
    AssignedReport(
      reference: 'WR-2026-0041',
      category: 'Missed pickup',
      description: 'Garbage was not collected on Monday along Rizal Street.',
      location: 'Purok 3, Rizal St.',
      reportedAt: DateTime(2026, 12, 10, 8, 15),
      photos: 2,
    ),
    AssignedReport(
      reference: 'WR-2026-0043',
      category: 'Overflowing bin',
      description: 'Communal bin beside the chapel is overflowing.',
      location: 'Purok 1, near the chapel',
      reportedAt: DateTime(2026, 12, 10, 14, 40),
      photos: 1,
      status: ReportStatus.inProgress,
    ),
    AssignedReport(
      reference: 'WR-2026-0047',
      category: 'Illegal dumping',
      description: 'Construction waste dumped beside the creek.',
      location: 'Purok 5, creek road',
      reportedAt: DateTime(2026, 12, 11, 9, 5),
      photos: 3,
    ),
    AssignedReport(
      reference: 'WR-2026-0038',
      category: 'Missed pickup',
      description: 'Recyclables were skipped on the last collection day.',
      location: 'Purok 2, Mabini St.',
      reportedAt: DateTime(2026, 12, 8, 7, 30),
      status: ReportStatus.resolved,
      remarks: 'Collected the same afternoon.',
    ),
  ];

  final List<ScheduleStop> _today = const [
    ScheduleStop('06:00', 'Purok 1', 'General waste'),
    ScheduleStop('08:30', 'Purok 2', 'Recyclables'),
    ScheduleStop('10:30', 'Purok 3', 'General waste'),
    ScheduleStop('13:30', 'Purok 5', 'Biodegradable'),
  ];

  ReportStatus? _filter; // null = all
  bool _refreshing = false;

  List<AssignedReport> get _visible => _filter == null
      ? _reports
      : _reports.where((r) => r.status == _filter).toList();

  int _count(ReportStatus s) => _reports.where((r) => r.status == s).length;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      // TODO: reload assigned reports from the API here.
      await Future.delayed(const Duration(milliseconds: 600));
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _openReport(AssignedReport report) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReportSheet(report: report),
    );
    if (saved == true && mounted) {
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${report.reference} updated.')),
      );
    }
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You will need to sign in again.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (_) => false,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('COLLECTOR DASHBOARD'),
          actions: [
            const ThemeToggleButton(),
            IconButton(
              tooltip: 'Log out',
              icon: const Icon(Icons.logout),
              onPressed: _logout,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.assignment_outlined), text: 'My Reports'),
              Tab(icon: Icon(Icons.calendar_today_outlined), text: "Today's Route"),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _buildReportsTab(context),
            _buildScheduleTab(context),
          ],
        ),
      ),
    );
  }

  // ----- Reports tab -----
  Widget _buildReportsTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _visible;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              for (final s in ReportStatus.values) ...[
                Expanded(child: _summaryCard(s)),
                if (s != ReportStatus.values.last) const SizedBox(width: 10),
              ],
            ],
          ),
          const SizedBox(height: 16),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All'),
                  selected: _filter == null,
                  onSelected: (_) => setState(() => _filter = null),
                ),
                for (final s in ReportStatus.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(s.label),
                    selected: _filter == s,
                    onSelected: (_) => setState(() => _filter = s),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_refreshing) const LinearProgressIndicator(),
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.inbox_outlined,
                      size: 56, color: scheme.onSurface.withValues(alpha: 0.4)),
                  const SizedBox(height: 12),
                  Text(
                    'No reports here.',
                    style: TextStyle(
                        color: scheme.onSurface.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            )
          else
            for (final r in items) ...[
              _reportCard(r),
              const SizedBox(height: 12),
            ],
        ],
      ),
    );
  }

  Widget _summaryCard(ReportStatus s) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        child: Column(
          children: [
            Icon(s.icon, color: s.color),
            const SizedBox(height: 6),
            Text(
              '${_count(s)}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            Text(s.label,
                style: const TextStyle(fontSize: 11.5),
                textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }

  Widget _reportCard(AssignedReport r) {
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openReport(r),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      r.reference,
                      style: const TextStyle(
                          fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                  ),
                  _StatusChip(r.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(r.category,
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(r.description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: muted)),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.place_outlined, size: 16, color: muted),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(r.location,
                        style: TextStyle(fontSize: 12.5, color: muted)),
                  ),
                  if (r.photos > 0) ...[
                    Icon(Icons.photo_outlined, size: 16, color: muted),
                    const SizedBox(width: 4),
                    Text('${r.photos}',
                        style: TextStyle(fontSize: 12.5, color: muted)),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ----- Schedule tab -----
  Widget _buildScheduleTab(BuildContext context) {
    final muted =
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.65);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('${_today.length} stops today',
            style: TextStyle(color: muted)),
        const SizedBox(height: 12),
        for (final stop in _today) ...[
          Card(
            child: ListTile(
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              leading: CircleAvatar(
                backgroundColor:
                    Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                child: Icon(Icons.local_shipping_outlined,
                    color: Theme.of(context).colorScheme.primary),
              ),
              title: Text('${stop.time}  ·  ${stop.zone}',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(stop.wasteType),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// STATUS CHIP
// ---------------------------------------------------------------------------
class _StatusChip extends StatelessWidget {
  final ReportStatus status;
  const _StatusChip(this.status);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: status.color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: status.color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: status.color),
          const SizedBox(width: 4),
          Text(status.label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: status.color)),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// REPORT DETAIL / UPDATE SHEET
// ---------------------------------------------------------------------------
class _ReportSheet extends StatefulWidget {
  final AssignedReport report;
  const _ReportSheet({required this.report});

  @override
  State<_ReportSheet> createState() => _ReportSheetState();
}

class _ReportSheetState extends State<_ReportSheet> {
  late ReportStatus _status = widget.report.status;
  late final TextEditingController _remarks =
      TextEditingController(text: widget.report.remarks);

  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _remarks.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final remarks = _remarks.text.trim();

    if (_status == ReportStatus.resolved && remarks.isEmpty) {
      setState(() => _error = 'Add a remark describing what was done.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      // TODO: PATCH /api/reports/:id/status with { status, remarks }.
      await Future.delayed(const Duration(milliseconds: 800))
          .timeout(const Duration(seconds: 10));

      widget.report.status = _status;
      widget.report.remarks = remarks;
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Could not save the update. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final scheme = Theme.of(context).colorScheme;
    final muted = scheme.onSurface.withValues(alpha: 0.65);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(r.reference,
                      style: const TextStyle(
                          fontSize: 18, fontWeight: FontWeight.bold)),
                ),
                _StatusChip(r.status),
              ],
            ),
            const SizedBox(height: 12),
            Text(r.category,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            Text(r.description, style: TextStyle(color: muted)),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(Icons.place_outlined, size: 18, color: muted),
                const SizedBox(width: 6),
                Expanded(child: Text(r.location)),
              ],
            ),
            if (r.photos > 0) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.photo_outlined, size: 18, color: muted),
                  const SizedBox(width: 6),
                  Text('${r.photos} photo${r.photos == 1 ? '' : 's'} attached'),
                ],
              ),
            ],
            const SizedBox(height: 20),
            const Text('Update status',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ReportStatus>(
                showSelectedIcon: false,
                segments: [
                  for (final s in ReportStatus.values)
                    ButtonSegment(
                      value: s,
                      label: Text(s.label, style: const TextStyle(fontSize: 12)),
                    ),
                ],
                selected: {_status},
                onSelectionChanged: _saving
                    ? null
                    : (v) => setState(() {
                          _status = v.first;
                          _error = null;
                        }),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _remarks,
              enabled: !_saving,
              maxLines: 3,
              maxLength: 300,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: const InputDecoration(
                labelText: 'Remarks',
                hintText: 'What was done, or why it is delayed',
                alignLabelWithHint: true,
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.error_outline, size: 18, color: scheme.error),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(_error!,
                        style: TextStyle(color: scheme.error, fontSize: 13)),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : const Text('Save update'),
            ),
          ],
        ),
      ),
    );
  }
}
