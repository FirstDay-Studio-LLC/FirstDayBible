// Copyright (C) 2026 FirstDay Studio LLC. Licensed under GPL-3.0-or-later.

import 'package:firstday_bible/src/bible/bible_text.dart';
import 'package:firstday_bible/src/sword/sword_markup.dart';
import 'package:flutter_test/flutter_test.dart';

/// Made-up verses in the markup SWORD modules use.
void main() {
  ({String text, SwordVerse verse}) read(String raw) {
    final text = SwordMarkup.extractVerse(raw).text;
    return (text: text, verse: SwordVerse('1', text, raw));
  }

  test('reads OSIS words, notes and cross references in place', () {
    final (:text, :verse) = read(
      '<w lemma="strong:H07225 strong:H0853">At the <note type="crossReference" '
      'n="a" osisID="x"><reference osisRef="Bible:John.1.1">Jn 1:1</reference>; '
      '<reference osisRef="Ps.33.6-Ps.33.7">Ps 33:6-7</reference></note>start'
      '</w>, <w savlm="strong:H0430" morph="x">Alpha</w> spoke '
      '<note n="1">Or <hi>said</hi></note> twice.',
    );
    expect(text, 'At the start, Alpha spoke twice.');
    expect(
      [for (final w in verse.words) '${w.text}=${w.strongs.join('+')}'],
      ['At the start=H7225+H0853', 'Alpha=H0430'],
    );
    final [cross, foot] = verse.notes;
    expect(text.substring(0, cross.offset), 'At the ');
    expect(cross.label, 'a');
    expect(cross.isCrossReference, isTrue);
    expect(
      [for (final p in cross.passages) p.label],
      ['John 1:1', 'Psalms 33:6-7'],
    );
    expect(text.substring(0, foot.offset), 'At the start, Alpha spoke ');
    expect(foot.text, 'Or said');
    expect(foot.isCrossReference, isFalse);
  });

  test('reads ThML and GBF numbers after the word', () {
    expect(
      read(
        'The light<sync type="Strongs" value="G5457"/> shone'
        '<sync type="Strongs" value="G5316"/><sync type="Strongs" value="G9"/>.',
      ).verse.words.map((w) => '$w'),
      ['TaggedWord(light, [G5457])', 'TaggedWord(shone, [G5316, G0009])'],
    );
    final gbf = read('Alpha<WH1> beta<RF>A note<Rf> gamma<WG25><CM>');
    expect(gbf.text, 'Alpha beta gamma$paragraphBreak');
    expect(gbf.verse.words.map((w) => w.text), ['Alpha', 'gamma']);
    expect(gbf.verse.notes.single.label, '1');
    expect(gbf.text.substring(0, gbf.verse.notes.single.offset), 'Alpha beta');
  });

  test('keeps paragraphs and lines of poetry', () {
    expect(
      SwordMarkup.extractVerse(
        '<div sID="p1" type="x-p"/>One\ntwo. <lg sID="g"/>'
        '<l level="1" sID="l1"/>Three<l eID="l1"/> '
        '<l level="2" sID="l2"/>four.<l eID="l2"/><lg eID="g"/>',
      ).text,
      '${paragraphBreak}One two.${paragraphBreak}Three$lineBreak\u2003four.'
      '$paragraphBreak',
    );
    expect(
      SwordMarkup.extractVerse(
        '<milestone type="x-p" marker="¶"/>One<br/>two &lt;three&gt;',
      ).text,
      '${paragraphBreak}One${lineBreak}two <three>',
    );
  });

  test('damaged markup gives no words or notes', () {
    final v = read('<w lemma="strong:H1">Open and <note>never closed');
    expect(v.text, 'Open and never closed');
    expect(v.verse.words, isEmpty);
    expect(v.verse.notes, isEmpty);
  });
}
