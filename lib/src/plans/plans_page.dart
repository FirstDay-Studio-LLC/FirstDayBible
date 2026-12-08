// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import 'bundled_plans.dart';
import 'reading_plan.dart';

/// Loads the reading plans shown in the app.
typedef PlanLoader = Future<List<ReadingPlan>> Function();

/// Lists the reading plans. Tapping one shows its days.
class PlansPage extends StatefulWidget {
  const PlansPage({super.key, required this.onOpen, this.loader});

  /// Opens a passage in the reader.
  final void Function(Passage passage) onOpen;

  /// Defaults to [loadBundledPlans].
  final PlanLoader? loader;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  late final Future<List<ReadingPlan>> _plans =
      (widget.loader ?? loadBundledPlans)();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reading plans')),
      body: FutureBuilder<List<ReadingPlan>>(
        future: _plans,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Text('The reading plans could not be loaded.'),
            );
          }
          final plans = snapshot.data;
          if (plans == null) {
            return const Center(child: CircularProgressIndicator());
          }
          return ListView(
            children: [
              for (final plan in plans)
                ListTile(
                  key: ValueKey('plan-${plan.id}'),
                  leading: const Icon(Icons.event_note_outlined),
                  title: Text(plan.name),
                  subtitle: Text(
                    '${plan.length} days · ${plan.description}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          PlanPreviewPage(plan: plan, onOpen: widget.onOpen),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// Shows every day of a plan. Tapping a day lists its passages, and tapping
/// a passage opens it in the reader.
class PlanPreviewPage extends StatelessWidget {
  const PlanPreviewPage({super.key, required this.plan, required this.onOpen});

  final ReadingPlan plan;
  final void Function(Passage passage) onOpen;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(plan.name)),
      body: ListView.builder(
        itemCount: plan.length + 1,
        itemBuilder: (context, index) {
          if (index == 0) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                '${plan.description}\n\n${plan.length} days, '
                '${plan.chapterCount} chapters.',
              ),
            );
          }
          final day = plan.days[index - 1];
          return ExpansionTile(
            key: ValueKey('day-$index'),
            title: Text('Day $index'),
            subtitle: Text(describeReadings(day)),
            children: [
              for (final passage in day)
                ListTile(
                  dense: true,
                  title: Text(passage.label),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    onOpen(passage);
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  },
                ),
            ],
          );
        },
      ),
    );
  }
}
