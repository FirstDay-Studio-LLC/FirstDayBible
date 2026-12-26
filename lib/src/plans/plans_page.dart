// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../bible/reference.dart';
import '../guides/bundled_guides.dart';
import '../guides/chapter_guide.dart';
import '../guides/guide_page.dart';
import '../share/share_content.dart';
import '../share/share_page.dart';
import 'bundled_plans.dart';
import 'plan_progress.dart';
import 'reading_plan.dart';

/// Loads the reading plans shown in the app.
typedef PlanLoader = Future<List<ReadingPlan>> Function();

const List<String> _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];
const List<String> _weekdays = [
  'Mon',
  'Tue',
  'Wed',
  'Thu',
  'Fri',
  'Sat',
  'Sun',
];

/// A short date such as `Tue, Dec 8, 2026`.
String formatDate(DateTime d) =>
    '${_weekdays[d.weekday - 1]}, ${_months[d.month - 1]} ${d.day}, ${d.year}';

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

/// The Today tab: today's reading in each plan being followed, the streak,
/// and the plans that can be started.
class TodayPage extends StatefulWidget {
  const TodayPage({
    super.key,
    required this.progress,
    required this.onOpen,
    this.loader,
    this.guideLoader,
    this.showGuides = guidesEnabled,
  });

  /// The plans being followed and how far the reader has got.
  final PlanProgressStore progress;

  /// Opens a passage in the reader.
  final void Function(Passage passage) onOpen;

  /// Defaults to [loadBundledPlans].
  final PlanLoader? loader;

  /// Summaries and quizzes for the readings. Defaults to
  /// [loadBundledGuides].
  final GuideLoader? guideLoader;

  /// Whether to load guides and show the guide button. Defaults to
  /// [guidesEnabled], which is off in 1.0 builds.
  final bool showGuides;

  @override
  State<TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<TodayPage> {
  late final Future<List<ReadingPlan>> _plans =
      (widget.loader ?? loadBundledPlans)();
  GuideLibrary _guides = GuideLibrary.empty();

  @override
  void initState() {
    super.initState();
    unawaited(_loadGuides());
  }

  Future<void> _loadGuides() async {
    if (!widget.showGuides) return;
    try {
      final guides = await (widget.guideLoader ?? loadBundledGuides)();
      if (mounted && !guides.isEmpty) setState(() => _guides = guides);
    } on Object {
      // Guides are extra; the Today tab works without them.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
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
          return ListenableBuilder(
            listenable: widget.progress,
            builder: (context, _) => _buildToday(context, plans),
          );
        },
      ),
    );
  }

  Widget _buildToday(BuildContext context, List<ReadingPlan> plans) {
    final progress = widget.progress;
    final byId = {for (final p in plans) p.id: p};
    final following = [
      for (final p in progress.active)
        if (byId[p.planId] case final plan?) (plan, p),
    ];
    final others = [
      for (final plan in plans)
        if (!progress.isFollowing(plan.id)) plan,
    ];
    final textTheme = Theme.of(context).textTheme;
    final streak = progress.streak;
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (following.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Choose a reading plan to start. You can follow the calendar '
              'or pick up where you left off, and change it later.',
            ),
          )
        else ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              streak == 0
                  ? 'Read today to start a streak.'
                  : 'Streak: ${_plural(streak, 'day')} in a row',
              key: const ValueKey('streak'),
              style: textTheme.titleSmall,
            ),
          ),
          for (final (plan, p) in following)
            _TodayCard(
              plan: plan,
              progress: p,
              store: progress,
              onOpen: widget.onOpen,
              guides: _guides,
            ),
        ],
        if (others.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              following.isEmpty ? 'Reading plans' : 'More reading plans',
              style: textTheme.titleMedium,
            ),
          ),
          for (final plan in others)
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
                  builder: (_) => PlanPreviewPage(
                    plan: plan,
                    onOpen: widget.onOpen,
                    onStart: () => progress.start(plan),
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }
}

/// Today's reading in one plan: its passages with a tick box each.
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.plan,
    required this.progress,
    required this.store,
    required this.onOpen,
    required this.guides,
  });

  final ReadingPlan plan;
  final PlanProgress progress;
  final PlanProgressStore store;
  final void Function(Passage passage) onOpen;
  final GuideLibrary guides;

  @override
  Widget build(BuildContext context) {
    final now = store.today;
    final day = progress.todayIndex(plan, now);
    final finished = progress.isFinished(plan);
    final behind = progress.behindDays(plan, now).length;
    final String status;
    if (finished) {
      status = 'Finished. Well done!';
    } else if (day < 0) {
      status = 'Starts ${formatDate(progress.startDate)}';
    } else if (behind > 0) {
      status =
          'Day ${day + 1} of ${plan.length} · '
          '${_plural(behind, 'day')} behind';
    } else {
      status = 'Day ${day + 1} of ${plan.length}';
    }
    final textTheme = Theme.of(context).textTheme;
    final shownDay = day < 0 ? 0 : day;
    final dayDone = progress.isDayDone(plan, shownDay);
    return Card(
      key: ValueKey('today-${plan.id}'),
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(plan.name, style: textTheme.titleMedium),
            subtitle: Text(status),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) =>
                    PlanProgressPage(plan: plan, store: store, onOpen: onOpen),
              ),
            ),
          ),
          if (day >= 0 && !finished) ...[
            for (var i = 0; i < plan.days[shownDay].length; i++)
              _PassageRow(
                plan: plan,
                day: shownDay,
                index: i,
                done: progress.isPassageDone(shownDay, i),
                store: store,
                onOpen: onOpen,
                guides: guides.forPassage(plan.days[shownDay][i]),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Row(
                children: [
                  IconButton(
                    key: ValueKey('share-day-${plan.id}'),
                    tooltip: "Share today's reading",
                    icon: const Icon(Icons.share_outlined),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => SharePreviewPage(
                          content: DayShare(
                            planName: plan.name,
                            day: shownDay + 1,
                            days: plan.length,
                            passages: [
                              for (final p in plan.days[shownDay]) p.label,
                            ],
                            date: progress.mode == PlanMode.calendar
                                ? formatDate(progress.dateOfDay(shownDay))
                                : null,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        key: ValueKey('day-done-${plan.id}'),
                        icon: Icon(dayDone ? Icons.undo : Icons.done_all),
                        label: Text(
                          dayDone ? 'Mark day unread' : 'Mark day read',
                        ),
                        onPressed: () =>
                            store.setDayDone(plan, shownDay, !dayDone),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// One passage with a tick box. Opening it in the reader marks it read.
class _PassageRow extends StatelessWidget {
  const _PassageRow({
    required this.plan,
    required this.day,
    required this.index,
    required this.done,
    required this.store,
    required this.onOpen,
    this.guides = const [],
  });

  final ReadingPlan plan;
  final int day;
  final int index;
  final bool done;
  final PlanProgressStore store;
  final void Function(Passage passage) onOpen;

  /// Study guides (summary, quiz, map, timeline) for this passage; none
  /// hides the guide button.
  final List<ChapterGuide> guides;

  @override
  Widget build(BuildContext context) {
    final passage = plan.days[day][index];
    return ListTile(
      key: ValueKey('passage-${plan.id}-$day-$index'),
      dense: true,
      leading: Checkbox(
        value: done,
        semanticLabel: done
            ? '${passage.label} read'
            : 'Mark ${passage.label} read',
        onChanged: (value) =>
            store.setPassageDone(plan, day, index, value ?? false),
      ),
      title: Text(
        passage.label,
        style: done
            ? const TextStyle(decoration: TextDecoration.lineThrough)
            : null,
      ),
      trailing: guides.isEmpty
          ? const Icon(Icons.menu_book_outlined)
          : Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: ValueKey('guide-${plan.id}-$day-$index'),
                  tooltip: 'Study guide',
                  icon: const Icon(Icons.quiz_outlined),
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => ChapterGuidePage(
                        title: passage.label,
                        guides: guides,
                      ),
                    ),
                  ),
                ),
                const Icon(Icons.menu_book_outlined),
              ],
            ),
      onTap: () {
        final messenger = ScaffoldMessenger.of(context);
        onOpen(passage);
        Navigator.of(context).popUntil((r) => r.isFirst);
        messenger.hideCurrentSnackBar();
        if (done) return;
        // Opening isn't reading: the mark waits here until it's tapped.
        messenger.showSnackBar(
          SnackBar(
            key: const ValueKey('mark-read-bar'),
            content: Text('Daily Reading: ${passage.label}'),
            duration: const Duration(days: 1),
            persist: true,
            showCloseIcon: true,
            action: SnackBarAction(
              label: 'Mark as read',
              onPressed: () => store.setPassageDone(plan, day, index, true),
            ),
          ),
        );
      },
    );
  }
}

/// A plan being followed: totals, settings, and every day with tick boxes.
class PlanProgressPage extends StatelessWidget {
  const PlanProgressPage({
    super.key,
    required this.plan,
    required this.store,
    required this.onOpen,
  });

  final ReadingPlan plan;
  final PlanProgressStore store;
  final void Function(Passage passage) onOpen;

  Future<void> _pickStartDate(BuildContext context, PlanProgress p) async {
    final now = store.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: p.startDate,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1, 12, 31),
      helpText: 'Day 1 of the plan',
    );
    if (picked != null) store.setStartDate(plan.id, picked);
  }

  Future<void> _jump(BuildContext context) async {
    final day = await showDialog<int>(
      context: context,
      builder: (_) => _JumpDialog(length: plan.length),
    );
    if (day != null) store.jumpTo(plan, day - 1);
  }

  Future<void> _reset(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Start again?'),
        content: Text(
          'This clears your progress in ${plan.name} and starts it '
          'again today.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: const ValueKey('confirm-reset'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Start again'),
          ),
        ],
      ),
    );
    if (ok ?? false) store.reset(plan.id);
  }

  void _stop(BuildContext context, PlanProgress p) {
    final messenger = ScaffoldMessenger.of(context);
    store.stop(plan.id);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text('Stopped ${plan.name}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => store.restore(p),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(plan.name)),
      body: ListenableBuilder(
        listenable: store,
        builder: (context, _) {
          final p = store[plan.id];
          if (p == null) {
            return const Center(child: Text('This plan is not followed.'));
          }
          final now = store.today;
          final today = p.todayIndex(plan, now);
          final behind = p.behindDays(plan, now).toSet();
          final days = p.daysDone(plan);
          final percent = (days * 100 / plan.length).floor();
          return ListView.builder(
            itemCount: plan.length + 1,
            itemBuilder: (context, index) {
              if (index == 0) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        '${_plural(days, 'day')} of ${plan.length} read '
                        '($percent%). ${p.passagesDone(plan)} passages read. '
                        '${behind.isEmpty ? '' : '${_plural(behind.length, 'day')} behind.'}',
                        key: const ValueKey('plan-totals'),
                      ),
                    ),
                    SwitchListTile(
                      key: const ValueKey('mode-switch'),
                      title: Text(PlanMode.calendar.label),
                      subtitle: Text(
                        p.mode == PlanMode.calendar
                            ? 'Each day has a date. Missed days show as behind.'
                            : 'Today is the first day you have not read.',
                      ),
                      value: p.mode == PlanMode.calendar,
                      onChanged: (on) => store.setMode(
                        plan.id,
                        on ? PlanMode.calendar : PlanMode.catchUp,
                      ),
                    ),
                    if (p.mode == PlanMode.calendar)
                      ListTile(
                        key: const ValueKey('start-date'),
                        leading: const Icon(Icons.event_outlined),
                        title: const Text('Start date'),
                        subtitle: Text(formatDate(p.startDate)),
                        onTap: () => _pickStartDate(context, p),
                      ),
                    ListTile(
                      key: const ValueKey('jump'),
                      leading: const Icon(Icons.redo),
                      title: const Text('Jump to a day'),
                      subtitle: Text(
                        today < 0
                            ? 'Not started yet'
                            : 'Today is day ${today + 1}',
                      ),
                      onTap: () => _jump(context),
                    ),
                    ListTile(
                      key: const ValueKey('reset'),
                      leading: const Icon(Icons.restart_alt),
                      title: const Text('Start again'),
                      onTap: () => _reset(context),
                    ),
                    ListTile(
                      key: const ValueKey('stop'),
                      leading: const Icon(Icons.close),
                      title: const Text('Stop following this plan'),
                      onTap: () => _stop(context, p),
                    ),
                    const Divider(),
                  ],
                );
              }
              final day = index - 1;
              final done = p.isDayDone(plan, day);
              final dateText = p.mode == PlanMode.calendar
                  ? ' · ${formatDate(p.dateOfDay(day))}'
                  : '';
              return ExpansionTile(
                key: ValueKey('progress-day-${day + 1}'),
                leading: Checkbox(
                  key: ValueKey('day-check-${day + 1}'),
                  value: done,
                  semanticLabel: 'Day ${day + 1} read',
                  onChanged: (v) => store.setDayDone(plan, day, v ?? false),
                ),
                title: Text(
                  'Day ${day + 1}${day == today ? ' (today)' : ''}'
                  '${behind.contains(day) ? ' (behind)' : ''}',
                ),
                subtitle: Text('${describeReadings(plan.days[day])}$dateText'),
                children: [
                  for (var i = 0; i < plan.days[day].length; i++)
                    _PassageRow(
                      plan: plan,
                      day: day,
                      index: i,
                      done: p.isPassageDone(day, i),
                      store: store,
                      onOpen: onOpen,
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _JumpDialog extends StatefulWidget {
  const _JumpDialog({required this.length});

  final int length;

  @override
  State<_JumpDialog> createState() => _JumpDialogState();
}

class _JumpDialogState extends State<_JumpDialog> {
  final TextEditingController _text = TextEditingController();
  int? _day;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Jump to a day'),
      content: TextField(
        key: const ValueKey('jump-day'),
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        maxLength: 4,
        decoration: InputDecoration(labelText: 'Day (1 to ${widget.length})'),
        onChanged: (text) {
          final n = int.tryParse(text.trim());
          setState(
            () => _day = n != null && n >= 1 && n <= widget.length ? n : null,
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('jump-go'),
          onPressed: _day == null ? null : () => Navigator.pop(context, _day),
          child: const Text('Jump'),
        ),
      ],
    );
  }
}

/// Shows every day of a plan. Tapping a day lists its passages, and tapping
/// a passage opens it in the reader. With [onStart], the plan can be
/// started from here.
class PlanPreviewPage extends StatelessWidget {
  const PlanPreviewPage({
    super.key,
    required this.plan,
    required this.onOpen,
    this.onStart,
  });

  final ReadingPlan plan;
  final void Function(Passage passage) onOpen;

  /// Starts following the plan. Returns false if it could not be started.
  final bool Function()? onStart;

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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${plan.description}\n\n${plan.length} days, '
                    '${plan.chapterCount} chapters.',
                  ),
                  if (onStart case final start?) ...[
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      key: const ValueKey('start-plan'),
                      icon: const Icon(Icons.play_arrow),
                      label: const Text('Start today'),
                      onPressed: () {
                        final messenger = ScaffoldMessenger.of(context);
                        if (start()) {
                          Navigator.of(context).pop();
                        } else {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'You can follow up to $maxActivePlans plans '
                                'at once. Stop one first.',
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  ],
                ],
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
