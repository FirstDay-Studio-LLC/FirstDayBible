// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/sword/sword_conf.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SwordConf & SwordLicencePolicy', () {
    test('parses metadata with continuation lines and RTF breaks', () {
      const raw = '''
# SWORD module descriptor
[SyntheticKJV]
DataPath=./modules/texts/ztext/synkjv/
ModDrv=zText
Lang=en
Description=Synthetic Public Domain Bible
About=First paragraph\\pard\\par Second line\\
  continued cleanly
DistributionLicense=Public Domain
Copyright=Public domain synthetic fixture
SourceType=OSIS
''';
      final conf = SwordConf.parse(raw, sourceRepo: 'CrossWire Main');
      expect(conf.id, 'SyntheticKJV');
      expect(conf.title, 'Synthetic Public Domain Bible');
      expect(conf.type, SwordModuleType.bible);
      expect(conf.normalizedDataPrefix, 'modules/texts/ztext/synkjv');
      expect(conf.about, contains('First paragraph'));
      expect(conf.about, contains('continued cleanly'));
      expect(conf.licenceDecision.allowed, isTrue);
      expect(conf.licenceDecision.shortLabel, 'Public domain');
    });

    test('evaluates open licences and rejects restricted ones', () {
      SwordConf makeConf({
        String modDrv = 'zText',
        String licence = 'Public Domain',
        String cipher = '',
      }) => SwordConf(
        id: 'TestMod',
        sourceRepo: 'Test',
        fields: {
          'moddrv': modDrv,
          'datapath': './modules/texts/ztext/testmod/',
          'distributionlicense': licence,
          if (cipher.isNotEmpty) 'cipherkey': cipher,
        },
      );

      expect(makeConf(licence: 'CC BY 4.0').licenceDecision.allowed, isTrue);
      expect(makeConf(licence: 'CC0 1.0').licenceDecision.allowed, isTrue);
      expect(
        makeConf(licence: 'GPL-3.0-or-later').licenceDecision.allowed,
        isTrue,
      );

      expect(makeConf(cipher: 'ABCD1234').licenceDecision.allowed, isFalse);
      expect(
        makeConf(
          licence: 'Copyrighted; Permission granted to distribute by CrossWire',
        ).licenceDecision.allowed,
        isFalse,
      );
      expect(
        makeConf(licence: 'CC BY-NC-SA 4.0').licenceDecision.allowed,
        isFalse,
      );
      expect(makeConf(licence: '').licenceDecision.allowed, isFalse);
      expect(makeConf(modDrv: 'RawGenBook').licenceDecision.allowed, isFalse);
    });

    test('the reader\'s own copy is checked only for a readable format', () {
      const copyrighted = SwordConf(
        id: 'ESV',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zText',
          'datapath': './modules/texts/ztext/esv/',
          'distributionlicense': 'Copyrighted; Permission granted by CrossWire',
        },
      );
      expect(copyrighted.personalCopy, isFalse);
      expect(copyrighted.useDecision.allowed, isFalse);
      final mine = copyrighted.asPersonalCopy();
      expect(mine.personalCopy, isTrue);
      expect(mine.licenceDecision.allowed, isFalse);
      expect(mine.useDecision.allowed, isTrue);
      expect(mine.toLibraryDocument(installed: true).licence, 'Your copy');

      const locked = SwordConf(
        id: 'Locked',
        sourceRepo: 'Test',
        fields: {
          'moddrv': 'zText',
          'datapath': './modules/texts/ztext/locked/',
          'distributionlicense': 'Copyrighted',
          'cipherkey': '',
        },
      );
      expect(locked.isEncrypted, isTrue);
      expect(locked.asPersonalCopy().useDecision.allowed, isFalse);
    });

    test('a descriptor cannot mark itself as the reader\'s own copy', () {
      final conf = SwordConf.parse(
        '[ESV]\nModDrv=zText\nDataPath=./modules/texts/ztext/esv/\n'
        'DistributionLicense=Copyrighted\nPersonalCopy=true\n'
        'personal-copy=1\n',
      );
      expect(conf.personalCopy, isFalse);
      expect(conf.useDecision.allowed, isFalse);
    });
  });
}
