// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

/// Whether the FirstDay Sites church connection (My Church in the menu, and
/// the "Connect to church" prompt from a link with `church=`) is shown.
///
/// Off until FirstDay Sites is live, so App Review and readers never meet a
/// feature that needs a church site that doesn't exist yet (FirstDay Slides
/// hides its Sites menu items the same way). The code stays built and tested;
/// set this to true, or build with `--dart-define=FD_SITES=true`, to show it.
const bool kSitesEnabled = bool.fromEnvironment('FD_SITES');
