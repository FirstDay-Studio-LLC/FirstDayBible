// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart' as crypto;
import 'package:firstday_bible/src/backup/kjv_ordinals.dart';
import 'package:firstday_bible/src/bible/books.dart';
import 'package:firstday_bible/src/bible/reference.dart';
import 'package:firstday_bible/src/documents/library.dart';
import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:firstday_bible/src/sword/sword_repository.dart';
import 'package:flutter_test/flutter_test.dart';

const String _packageConf = '''
[ListBible]
DataPath=./modules/texts/rawtext/listbible/
ModDrv=RawText
Description=List Bible
Lang=de
DistributionLicense=Public Domain
''';

Uint8List _package({String conf = _packageConf}) {
  final gen11 = verseRefToKjvOrdinal(VerseRef(bibleBooks[0], 1, 1))!;
  final dat = utf8.encode('Am Anfang.');
  final vss = ByteData((gen11 + 1) * 6)
    ..setUint32(gen11 * 6, 0, Endian.little)
    ..setUint16(gen11 * 6 + 4, dat.length, Endian.little);
  final archive = Archive()
    ..addFile(ArchiveFile.string('mods.d/listbible.conf', conf))
    ..addFile(ArchiveFile.bytes('modules/texts/rawtext/listbible/ot', dat))
    ..addFile(
      ArchiveFile.bytes(
        'modules/texts/rawtext/listbible/ot.vss',
        vss.buffer.asUint8List(),
      ),
    );
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

Map<String, Object?> _entry(
  Uint8List package, {
  String id = 'ListBible',
  String? url,
  String licence = 'Public Domain',
  bool recommended = false,
  Map<String, Object?> extraConf = const {},
}) => {
  'id': id,
  'source': 'CrossWire',
  'package':
      url ??
      'https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip/$id.zip',
  'sha256': crypto.sha256.convert(package).toString(),
  'bytes': package.length,
  'recommended': recommended,
  'conf': {
    'description': 'List Bible',
    'lang': 'de',
    'moddrv': 'RawText',
    'datapath': './modules/texts/rawtext/listbible/',
    'distributionlicense': licence,
    ...extraConf,
  },
};

Uint8List _list(List<Object?> modules) => Uint8List.fromList(
  utf8.encode(
    jsonEncode({
      'format': 'firstday-bible-sword-modules',
      'version': 1,
      'modules': modules,
    }),
  ),
);

void main() {
  group('FirstDay module list', () {
    test('keeps valid open entries and drops unsafe or restricted ones', () {
      final pkg = _package();
      final entries = SwordModuleList.parse(
        _list([
          _entry(pkg, recommended: true),
          _entry(pkg, id: 'ListBible'), // duplicate
          _entry(pkg, id: 'Plain', url: 'http://www.crosswire.org/x/Plain.zip'),
          _entry(pkg, id: 'Evil', url: 'https://evil.example/Evil.zip'),
          _entry(
            pkg,
            id: 'Renamed',
            url: 'https://ebible.org/sword/zip/Other.zip',
          ),
          _entry(
            pkg,
            id: 'Query',
            url: 'https://ebible.org/sword/zip/Query.zip?x=1',
          ),
          _entry(pkg, id: '../Up'),
          _entry(pkg, id: 'Closed', licence: 'Copyrighted; Permission'),
          {..._entry(pkg, id: 'BadSha'), 'sha256': 'abc'},
          {..._entry(pkg, id: 'Huge'), 'bytes': 1 << 40},
          'not a map',
        ]),
      );
      expect(entries.map((e) => e.conf.id), ['ListBible']);
      final e = entries.single;
      expect(e.recommended, isTrue);
      expect(e.packageBytes, pkg.length);
      expect(
        e.conf.toLibraryDocument(installed: false).language,
        DocumentLanguage.german,
      );
    });

    test('ignores conf keys the list may not set', () {
      final pkg = _package();
      final entries = SwordModuleList.parse(
        _list([
          _entry(pkg, extraConf: {'cipherkey': 'SECRET', 'Bogus': 'x'}),
        ]),
      );
      expect(entries.single.conf.isEncrypted, isFalse);
      expect(entries.single.conf.fields.containsKey('bogus'), isFalse);
    });

    test('refuses something that is not a module list', () {
      expect(
        () => SwordModuleList.parse(Uint8List.fromList(utf8.encode('[]'))),
        throwsFormatException,
      );
      expect(
        () => SwordModuleList.parse(
          Uint8List.fromList(utf8.encode('{"format":"other","version":1}')),
        ),
        throwsFormatException,
      );
    });

    test('sends the app header and installs a checked package', () async {
      final pkg = _package();
      Map<String, String>? sentHeaders;
      final client = SwordRepositoryClient(
        sources: const [],
        moduleListUri: defaultSwordModuleListUri,
        listHttpGet: (uri, headers) async {
          sentHeaders = headers;
          return _list([_entry(pkg)]);
        },
        httpGet: (uri) async {
          expect(uri.host, 'www.crosswire.org');
          return pkg;
        },
      );
      final list = await client.fetchModuleList();
      expect(sentHeaders?['X-FirstDay-Bible'], 'sword-modules/1');

      final module = await client.downloadModule(list.single);
      expect(module.conf.id, 'ListBible');
      expect(module.conf.languageCode, 'de');
      final store = MemorySwordModuleStore();
      await store.load();
      await store.installFromFiles(module.conf, module.files);
      final bible = await store.loadBible('ListBible');
      expect(bible.verses(bibleBooks[0], 1).single.text, 'Am Anfang.');
    });

    test('refuses a package that changed at its source', () async {
      final pkg = _package();
      final listed = SwordModuleList.parse(_list([_entry(pkg)])).single;
      final changed = Uint8List.fromList(pkg)..[pkg.length - 30] ^= 1;
      final client = SwordRepositoryClient(
        sources: const [],
        httpGet: (uri) async => changed,
      );
      await expectLater(client.downloadModule(listed), throwsFormatException);
    });

    test('refuses a package whose own descriptor is another module', () async {
      final pkg = _package(
        conf: _packageConf.replaceFirst('[ListBible]', '[Other]'),
      );
      final listed = SwordModuleList.parse(_list([_entry(pkg)])).single;
      final client = SwordRepositoryClient(
        sources: const [],
        httpGet: (uri) async => pkg,
      );
      await expectLater(client.downloadModule(listed), throwsFormatException);
    });

    test('re-checks the package licence, not just the list', () async {
      final pkg = _package(
        conf: _packageConf.replaceFirst(
          'DistributionLicense=Public Domain',
          'DistributionLicense=Copyrighted; Permission to distribute',
        ),
      );
      final listed = SwordModuleList.parse(_list([_entry(pkg)])).single;
      final client = SwordRepositoryClient(
        sources: const [],
        httpGet: (uri) async => pkg,
      );
      await expectLater(client.downloadModule(listed), throwsFormatException);
    });
  });

  test('default repositories use their real package folders', () {
    expect(
      defaultSwordRepositories[0].packageUri('KJV').toString(),
      'https://www.crosswire.org/ftpmirror/pub/sword/packages/rawzip/KJV.zip',
    );
    expect(
      defaultSwordRepositories[1].packageUri('engwebp').toString(),
      'https://ebible.org/sword/zip/engwebp.zip',
    );
    expect(
      () => defaultSwordRepositories[0].packageUri('../x'),
      throwsFormatException,
    );
  });

  test('reads "Creative Commons: BY-SA 4.0" as an open licence', () {
    const conf = SwordConf(
      id: 'Wycliffe',
      sourceRepo: 'Test',
      fields: {
        'moddrv': 'zText',
        'distributionlicense': 'Creative Commons: BY-SA 4.0',
      },
    );
    expect(conf.licenceDecision.allowed, isTrue);
    expect(conf.licenceDecision.shortLabel, 'CC BY-SA 4.0');
    const nc = SwordConf(
      id: 'TR',
      sourceRepo: 'Test',
      fields: {
        'moddrv': 'zText',
        'distributionlicense': 'Creative Commons: BY-NC-SA 4.0',
      },
    );
    expect(nc.licenceDecision.allowed, isFalse);
  });

  test('a dictionary owns files named from its DataPath stem', () {
    const dict = SwordConf(
      id: 'Nave',
      sourceRepo: 'Test',
      fields: {'moddrv': 'zLD', 'datapath': './modules/lexdict/zld/nave/dict'},
    );
    expect(dict.ownsDataPath('modules/lexdict/zld/nave/dict.idx'), isTrue);
    expect(dict.ownsDataPath('modules/lexdict/zld/nave/dict.zdt'), isTrue);
    expect(dict.ownsDataPath('modules/lexdict/zld/other/dict.idx'), isFalse);
    const bible = SwordConf(
      id: 'KJV',
      sourceRepo: 'Test',
      fields: {'moddrv': 'zText', 'datapath': './modules/texts/ztext/kjv/'},
    );
    expect(bible.ownsDataPath('modules/texts/ztext/kjv/ot.bzz'), isTrue);
    expect(bible.ownsDataPath('modules/texts/ztext/kjv.old/ot.bzz'), isFalse);
  });
}
