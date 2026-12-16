// Tests for the edits of a content control: its title, tag and lock, and the
// blocks of a block control (plan D7, Task 2.1). They build documents in
// memory, so they run on the web as well.
import 'package:jet_office/jet_office.dart';
import 'package:jet_office/src/docx/docx_document.dart' show changeLogOf;
import 'package:jet_office/src/docx/model/blocks.dart' show copyBlocks;
import 'package:test/test.dart';

import '../support/content_control_documents.dart';

const String _para = '<w:p><w:r><w:t>a</w:t></w:r></w:p>';

DocxBlockContentControl _block(DocxDocument doc, [int index = 0]) =>
    doc.body.blocks[index] as DocxBlockContentControl;

/// A document whose first block is a control of [content].
DocxDocument _open(String content, [String pr = '']) =>
    DocxDocument.open(controlDocx(sdt(pr, content)));

void main() {
  for (final bool inline in <bool>[true, false]) {
    group(inline ? 'an inline control' : 'a block control', () {
      DocxDocument open(String pr) => DocxDocument.open(
        controlDocx(
          inline ? '<w:p>${sdt(pr, run('a'))}</w:p>' : sdt(pr, _para),
        ),
      );
      DocxContentControl only(DocxDocument doc) =>
          doc.body.contentControls.single;

      test('takes a title and a tag, in Word\'s order', () {
        final DocxDocument doc = open(
          '<w:id w:val="5"/><w15:color w:val="FF0000"/><w:text/>',
        );
        edited(doc, () {
          only(doc)
            ..tag = 'ad'
            ..title = 'Müşteri adı';
        });
        expect(only(doc).title, 'Müşteri adı');
        expect(only(doc).tag, 'ad');
        expect(
          savedBody(doc),
          contains(
            '<w:sdtPr><w:alias w:val="Müşteri adı"/><w:tag w:val="ad"/>'
            '<w:id w:val="5"/><w15:color w:val="FF0000"/><w:text/></w:sdtPr>',
          ),
        );
      });

      test('loses them when they are set to null, unreadable ones too', () {
        for (final String pr in <String>[
          '<w:alias w:val="A"/><w:tag w:val="B"/>',
          '<w:alias/><w:tag/>',
          '<w:alias w:val="A"/><w:alias w:val="C"/><w:tag w:val="B"/>'
              '<w:tag w:val="D"/>',
        ]) {
          final DocxDocument doc = open(pr);
          edited(doc, () {
            only(doc)
              ..title = null
              ..tag = null;
          });
          expect(only(doc).title, isNull);
          expect(savedBody(doc), isNot(contains('w:alias')), reason: pr);
          expect(savedBody(doc), isNot(contains('w:tag')), reason: pr);
        }
      });

      test('takes a title or a tag of 64 characters and no more', () {
        final DocxDocument doc = open('');
        final DocxContentControl c = only(doc);
        c
          ..title = 'a' * 64
          ..tag = 'b' * 64;
        final String before = savedBody(doc);
        for (final String bad in <String>['a' * 65, 'a\u0001b', '\uD800']) {
          expect(() => c.title = bad, throwsArgumentError);
          expect(() => c.tag = bad, throwsArgumentError);
        }
        expect(savedBody(doc), before);
      });

      test('takes every lock, and unlocked writes none', () {
        for (final (DocxContentControlLock lock, String xml)
            in <(DocxContentControlLock, String)>[
              (DocxContentControlLock.control, 'sdtLocked'),
              (DocxContentControlLock.content, 'contentLocked'),
              (DocxContentControlLock.controlAndContent, 'sdtContentLocked'),
            ]) {
          final DocxDocument doc = open('<w:text/>');
          edited(doc, () => only(doc).lock = lock);
          expect(only(doc).lock, lock);
          expect(savedBody(doc), contains('<w:lock w:val="$xml"/><w:text/>'));
          edited(doc, () => only(doc).lock = DocxContentControlLock.unlocked);
          expect(only(doc).lock, DocxContentControlLock.unlocked);
          expect(savedBody(doc), isNot(contains('w:lock')));
        }
        final DocxDocument unreadable = open('<w:lock w:val="other"/>');
        edited(
          unreadable,
          () => only(unreadable).lock = DocxContentControlLock.unlocked,
        );
        expect(savedBody(unreadable), isNot(contains('w:lock')));
      });

      test('set to what it is records nothing', () {
        final DocxDocument doc = open(
          '<w:alias w:val="A"/><w:tag w:val="B"/><w:lock w:val="unlocked"/>',
        );
        final DocxContentControl c = only(doc);
        c
          ..title = 'A'
          ..tag = 'B'
          ..lock = DocxContentControlLock.unlocked;
        final DocxContentControl bare = only(open(''));
        bare
          ..title = null
          ..tag = null
          ..lock = DocxContentControlLock.unlocked;
        expect(changeLogOf(doc).hasChanges, isFalse);
      });

      test('keeps its prompt and its binding when they are set', () {
        final DocxDocument doc = open(
          '<w:showingPlcHdr/>'
          '<w:dataBinding w:xpath="/a" w:storeItemID="{0}"/>',
        );
        only(doc)
          ..title = 'A'
          ..tag = 'B'
          ..lock = DocxContentControlLock.control;
        expect(only(doc).isShowingPlaceholder, isTrue);
        expect(only(doc).isBound, isTrue);
      });

      test('without a w:sdtPr gets one', () {
        const String bare = '<w:sdt><w:sdtContent>';
        const String end = '</w:sdtContent></w:sdt>';
        final DocxDocument doc = DocxDocument.open(
          controlDocx(
            inline ? '<w:p>$bare${run('a')}$end</w:p>' : '$bare$_para$end',
          ),
        );
        edited(doc, () => only(doc).title = 'A');
        expect(
          savedBody(doc),
          contains(
            '<w:sdt><w:sdtPr><w:alias w:val="A"/></w:sdtPr><w:sdtContent>',
          ),
        );
      });
    });
  }

  group('the blocks of a control', () {
    test('are added, put in, replaced and removed', () {
      final DocxDocument doc = _open(_para);
      final DocxBlockContentControl c = _block(doc);
      edited(doc, () {
        c
          ..addParagraph('b')
          ..insertBlock(0, DocxParagraph.text('first'))
          ..replaceBlockAt(1, DocxParagraph.text('second'));
      });
      expect(c.text, 'first\nsecond\nb');
      expect(() => c.blocks.add(DocxParagraph()), throwsUnsupportedError);
      edited(doc, () => c.removeBlockAt(0));
      expect(c.text, 'second\nb');
      expect(DocxDocument.open(doc.save().bytes).body.blocks, hasLength(2));
      expect(() => c.removeBlockAt(2), throwsRangeError);
      expect(() => c.insertBlock(4, DocxParagraph()), throwsRangeError);
      expect(() => c.replaceBlockAt(2, DocxParagraph()), throwsRangeError);
    });

    test('report their own edits to the document', () {
      final DocxDocument doc = _open(_para);
      late DocxParagraph added;
      edited(doc, () => added = _block(doc).addParagraph('b'));
      edited(doc, () => added.addRun('c'));
      expect(_block(doc).text, 'a\nbc');
    });

    test('a table has the document\'s grid style and is written last', () {
      final DocxDocument doc = _open(_para);
      late DocxTable table;
      edited(doc, () {
        table = _block(doc).addTable(columns: 2)..addRow(<String>['x', 'y']);
      });
      expect(table.properties.style, isNotNull);
      expect(_block(doc).text, 'a\nx\ny');
      expect(savedBody(doc), contains('</w:tbl></w:sdtContent>'));
      expect(() => _block(doc).addTable(columns: 0), throwsRangeError);
    });

    test('a table in a control in a cell shares the cell\'s width', () {
      final DocxDocument doc = DocxDocument.open(
        controlDocx(
          '<w:tbl><w:tblPr/><w:tblGrid><w:gridCol w:w="4000"/></w:tblGrid>'
          '<w:tr><w:tc><w:tcPr><w:tcW w:w="4000" w:type="dxa"/></w:tcPr>'
          '${sdt('', _para)}<w:p/></w:tc></w:tr></w:tbl>',
        ),
      );
      final DocxBlockContentControl c =
          doc.body.contentControls.single as DocxBlockContentControl;
      c.addTable(columns: 2).addRow(<String>['x', 'y']);
      expect(
        savedBody(doc),
        contains('<w:gridCol w:w="2000"/><w:gridCol w:w="2000"/>'),
      );
    });

    test('a block in a container, or the control itself, is refused', () {
      final DocxDocument doc = _open(_para);
      final DocxBlockContentControl c = _block(doc);
      expect(() => c.insertBlock(0, c.blocks.first), throwsStateError);
      expect(() => c.insertBlock(0, doc.body.blocks.last), throwsStateError);
      doc.body.removeBlockAt(0);
      expect(() => c.insertBlock(0, c), throwsArgumentError);
      expect(() => c.replaceBlockAt(0, c), throwsArgumentError);
      final DocxTable table = c.addTable(columns: 1)..addRow(<String>['x']);
      c.removeBlockAt(1);
      table.rows.single.cells.single.insertBlock(0, c);
      expect(() => c.insertBlock(0, table), throwsArgumentError);
      expect(c.text, 'a');
    });

    test('controls nest 80 deep and no more', () {
      DocxBlockContentControl detached() {
        final DocxDocument doc = _open(_para);
        final DocxBlockContentControl c = _block(doc);
        doc.body.removeBlockAt(0);
        return c;
      }

      final DocxDocument doc = _open(_para);
      DocxBlockContentControl at = _block(doc);
      for (int i = 1; i < 80; i++) {
        final DocxBlockContentControl next = detached();
        at.insertBlock(0, next);
        at = next;
      }
      final DocxBlockContentControl tooDeep = detached();
      expect(() => at.insertBlock(0, tooDeep), throwsArgumentError);
      expect(() => at.replaceBlockAt(0, tooDeep), throwsArgumentError);
      expect(
        DocxDocument.open(doc.save().bytes).body.contentControls,
        hasLength(80),
      );
    });

    test('a paragraph with a section break is refused', () {
      final DocxDocument doc = DocxDocument.open(
        controlDocx('${sdt('', _para)}<w:p><w:pPr><w:sectPr/></w:pPr></w:p>'),
      );
      final DocxBlock ending = doc.body.blocks[1];
      doc.body.removeBlockAt(1);
      final String before = savedBody(doc);
      final DocxBlockContentControl c = _block(doc);
      expect(() => c.insertBlock(0, ending), throwsArgumentError);
      expect(() => c.replaceBlockAt(0, ending), throwsArgumentError);
      expect(savedBody(doc), before);
      doc.body.insertBlock(1, ending);
      expect(doc.sections, hasLength(2));
    });

    test('left without any are written as one empty paragraph', () {
      final DocxDocument doc = _open(_para);
      edited(doc, () => _block(doc).removeBlockAt(0));
      expect(_block(doc).blocks, isEmpty);
      expect(savedBody(doc), contains('<w:sdtContent><w:p/></w:sdtContent>'));
      expect(_block(DocxDocument.open(doc.save().bytes)).blocks, hasLength(1));
      // A copy of it is written the same way.
      doc.body.insertBlock(
        1,
        copyBlocks(doc.body.blocks.sublist(0, 1), maxDepth: 256).items.single,
      );
      expect(
        '<w:sdtContent><w:p/></w:sdtContent>'.allMatches(savedBody(doc)),
        hasLength(2),
      );
    });

    test('left with bookmark marks alone get a paragraph after them', () {
      const String mark = '<w:bookmarkEnd w:id="1"/>';
      final DocxDocument doc = _open('$_para$mark');
      _block(doc).removeBlockAt(0);
      expect(savedBody(doc), contains('$mark<w:p/></w:sdtContent>'));
    });

    test('read without any are written as read', () {
      final DocxDocument doc = _open('');
      doc.body.addParagraph('b');
      expect(savedBody(doc), contains('<w:sdtContent/>'));
      _block(doc).title = 'A';
      expect(savedBody(doc), contains('<w:sdtContent/>'));
    });
  });
}
