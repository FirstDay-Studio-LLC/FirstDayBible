// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bundled_bibles.dart';
import 'package:firstday_bible/src/documents/copyrights_page.dart';
import 'package:firstday_bible/src/documents/download_documents_page.dart';
import 'package:firstday_bible/src/documents/library.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../app_test.dart' show testApp;

void main() {
  test('every bundled Bible has a copyright entry', () {
    final ids = bundledDocuments.map((d) => d.id).toSet();
    expect(ids, hasLength(bundledDocuments.length));
    for (final bible in BundledBible.values) {
      expect(ids, contains(bible.abbreviation));
    }
    for (final d in bundledDocuments) {
      expect(d.copyright, isNotEmpty, reason: d.id);
      expect(d.licence, isNotEmpty, reason: d.id);
    }
  });

  testWidgets('the copyrights page lists documents and shows a notice', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: CopyrightsPage()));
    expect(find.text('KJV - King James Version'), findsOneWidget);
    await tester.tap(find.text('KJV - King James Version'));
    await tester.pumpAndSettle();
    expect(find.textContaining('public domain in the United'), findsOneWidget);
  });

  testWidgets('download documents filters by language, type and search', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: DownloadDocumentsPage()));
    final english = bundledDocuments
        .where((d) => d.language == DocumentLanguage.english)
        .length;
    expect(find.text('$english documents'), findsOneWidget);
    // Recommended documents come first.
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('document-KJV'))).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('document-ASV'))).dy,
      ),
    );

    await tester.ensureVisible(find.byKey(const ValueKey('type-dictionary')));
    await tester.tap(find.byKey(const ValueKey('type-dictionary')));
    await tester.pumpAndSettle();
    expect(find.text('6 documents'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('documents-search-button')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('documents-search')),
      'easton',
    );
    await tester.pumpAndSettle();
    expect(find.text('1 document'), findsOneWidget);
    expect(find.byKey(const ValueKey('document-easton')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('documents-search-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('language-filter')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Greek'));
    await tester.pumpAndSettle();
    expect(find.text('No documents match.'), findsOneWidget);
  });

  testWidgets('the side menu opens these pages', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    for (final (key, title) in [
      ('menu-downloads', 'Manage Modules'),
      ('menu-copyrights', 'Copyrights'),
      ('menu-privacy', 'Privacy'),
    ]) {
      await tester.tap(find.byKey(const ValueKey('menu-button')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(AppBar, title), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });
}
