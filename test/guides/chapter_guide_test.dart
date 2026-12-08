// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';

import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/guides/bundled_guides.dart';
import 'package:firstday_bible/src/guides/chapter_guide.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_guides.dart';

Map<String, Object?> _pack() =>
    jsonDecode(fakeGuidePackJson()) as Map<String, Object?>;

Matcher get _bad => throwsA(isA<GuidePackFormatException>());

class _Bundle extends CachingAssetBundle {
  _Bundle(this.files);

  final Map<String, String> files;

  @override
  Future<ByteData> load(String key) async {
    final text = files[key];
    if (text == null) {
      throw FlutterError('Unable to load asset: $key');
    }
    return ByteData.sublistView(utf8.encode(text));
  }
}

void main() {
  test('parses a pack', () {
    final pack = GuidePack.parse(fakeGuidePackJson());
    expect(pack.id, 'test-guides');
    expect(pack.reviewed, isTrue);
    expect(pack.chapters.keys, ['GEN.1', 'GEN.2', 'JHN.3']);
    final gen1 = pack.chapters['GEN.1']!;
    expect(gen1.label, 'Genesis 1');
    expect(gen1.summary, 'Test summary one.');
    expect(gen1.quiz, hasLength(2));
    expect(gen1.quiz[0].choices, ['Alpha', 'Beta', 'Gamma']);
    expect(gen1.quiz[0].answer, 1);
    expect(gen1.quiz[0].explanation, 'Test explanation one.');
    expect(gen1.quiz[1].explanation, isNull);
    expect(pack.chapters['GEN.2']!.quiz, isEmpty);
    expect(pack.chapters['JHN.3']!.summary, isNull);
  });

  test('refuses bad packs', () {
    String edit(void Function(Map<String, Object?> p) change) {
      final p = _pack();
      change(p);
      return jsonEncode(p);
    }

    Map<String, Object?> chapters(Map<String, Object?> p) =>
        p['chapters']! as Map<String, Object?>;
    Map<String, Object?> gen1(Map<String, Object?> p) =>
        chapters(p)['GEN.1']! as Map<String, Object?>;
    Map<String, Object?> q0(Map<String, Object?> p) =>
        (gen1(p)['quiz']! as List<Object?>)[0]! as Map<String, Object?>;

    expect(() => GuidePack.parse('not json'), _bad);
    expect(() => GuidePack.parse('[]'), _bad);
    expect(() => GuidePack.parse(edit((p) => p['format'] = 'x')), _bad);
    expect(() => GuidePack.parse(edit((p) => p['id'] = '../x')), _bad);
    expect(() => GuidePack.parse(edit((p) => p.remove('reviewed'))), _bad);
    expect(() => GuidePack.parse(edit((p) => p['title'] = '  ')), _bad);
    expect(
      () =>
          GuidePack.parse(edit((p) => chapters(p)['XYZ.1'] = {'summary': 'a'})),
      _bad,
    );
    expect(
      () => GuidePack.parse(
        edit((p) => chapters(p)['GEN.51'] = {'summary': 'a'}),
      ),
      _bad,
    );
    expect(
      () => GuidePack.parse(
        edit((p) => chapters(p)['GEN.3'] = <String, Object?>{}),
      ),
      _bad,
    );
    expect(() => GuidePack.parse(edit((p) => q0(p)['answer'] = 3)), _bad);
    expect(() => GuidePack.parse(edit((p) => q0(p)['answer'] = '1')), _bad);
    expect(() => GuidePack.parse(edit((p) => q0(p)['choices'] = ['a'])), _bad);
    expect(
      () => GuidePack.parse(
        edit((p) => gen1(p)['summary'] = 'x' * (maxGuideTextLength + 1)),
      ),
      _bad,
    );
    expect(() => GuidePack.parse(' ' * (maxGuidePackLength + 1)), _bad);
  });

  test('finds guides for the chapters a passage covers', () {
    final library = GuideLibrary([GuidePack.parse(fakeGuidePackJson())]);
    List<String> keys(String code) => [
      for (final g in library.forPassage(Passage.tryParse(code)!)) g.key,
    ];
    expect(keys('GEN.1'), ['GEN.1']);
    expect(keys('GEN.1.5-2.3'), ['GEN.1', 'GEN.2']);
    expect(keys('GEN.3'), isEmpty);
    expect(keys('JHN.3.16'), ['JHN.3']);
    expect(chapterKeys(Passage.tryParse('MAL.4.1-MAT.1.3')!), [
      'MAL.4',
      'MAT.1',
    ]);
  });

  test('leaves out unreviewed packs unless drafts are allowed', () {
    final draft = GuidePack.parse(fakeGuidePackJson(reviewed: false));
    expect(GuideLibrary([draft], includeDrafts: false).isEmpty, isTrue);
    expect(GuideLibrary([draft], includeDrafts: true).isEmpty, isFalse);
    // Released builds never allow drafts.
    expect(showDraftGuides, isFalse);
  });

  test('loads bundled packs and skips broken ones', () async {
    expect(bundledGuidePacks, isEmpty);
    expect((await loadBundledGuides()).isEmpty, isTrue);
    final bundle = _Bundle({
      'a.json': fakeGuidePackJson(),
      'b.json': '{"format": "nope"}',
      'c.json': fakeGuidePackJson(reviewed: false, id: 'draft'),
    });
    final library = await loadBundledGuides(
      bundle: bundle,
      paths: ['a.json', 'b.json', 'c.json', 'missing.json'],
      includeDrafts: false,
    );
    expect([for (final p in library.packs) p.id], ['test-guides']);
  });
}
