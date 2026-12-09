// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:material_ui/material_ui.dart';

/// Screen width at which the side menu stays open beside the reader
/// (Material's "expanded" width: tablets in landscape, large tablets in
/// portrait).
const double menuPanelWidth = 840;

/// Screen width at which verse study tools open beside the text instead
/// of over it (tablets in landscape).
const double studyPaneMinWidth = 1100;

/// Width of the study pane beside the text.
const double studyPaneWidth = 400;

/// Widest a column of Bible text gets, so lines stay easy to read on a
/// tablet.
const double readingWidth = 720;

/// Widest the split view gets.
const double compareWidth = 1100;

/// Whether the screen is wide enough to keep the side menu open.
bool showsMenuPanel(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= menuPanelWidth;

/// Whether the screen is wide enough to show study tools beside the text.
bool showsStudyPane(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= studyPaneMinWidth;

/// Keeps [child] no wider than [maxWidth], centred at the top.
class MaxWidth extends StatelessWidget {
  const MaxWidth({super.key, required this.maxWidth, required this.child});

  final double maxWidth;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// The page shown in the study pane beside the reader on tablets, if any.
class StudyPane extends ChangeNotifier {
  Widget? _page;
  int _opened = 0;

  /// The page being shown, or null when the pane is closed.
  Widget? get page => _page;

  /// Changes each time a page is opened, so the pane starts fresh.
  int get opened => _opened;

  bool get isOpen => _page != null;

  void open(Widget page) {
    _page = page;
    _opened++;
    notifyListeners();
  }

  void close() {
    if (_page == null) return;
    _page = null;
    notifyListeners();
  }
}

/// Shows [pane]'s page in its own navigator, so pages it opens stay in the
/// pane. The page gets a close button; closing it closes the pane.
class StudyPaneView extends StatelessWidget {
  const StudyPaneView({super.key, required this.pane});

  final StudyPane pane;

  @override
  Widget build(BuildContext context) {
    final page = pane.page;
    if (page == null) return const SizedBox.shrink();
    return Navigator(
      key: ValueKey('study-pane-${pane.opened}'),
      observers: [_CloseWhenEmpty(pane)],
      onGenerateInitialRoutes: (_, _) => [
        // An empty first route, so the page itself shows a close button.
        PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
        MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => page),
      ],
    );
  }
}

/// Closes the pane once only the empty first route is left.
class _CloseWhenEmpty extends NavigatorObserver {
  _CloseWhenEmpty(this.pane);

  final StudyPane pane;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null && previousRoute.isFirst) {
      WidgetsBinding.instance.addPostFrameCallback((_) => pane.close());
    }
  }
}
