import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/user_note.dart';

void main() {
  test('NoteChecklistItem JSON encode/decode round-trips cleanly', () {
    const items = [
      NoteChecklistItem(id: '1', text: 'Send invoice', isChecked: true),
      NoteChecklistItem(id: '2', text: 'Buy SSL cert', isChecked: false),
    ];

    final encoded = UserNote.encodeChecklist(items);
    final decoded = UserNote.decodeChecklist(encoded);

    expect(decoded.length, 2);
    expect(decoded[0].id, '1');
    expect(decoded[0].text, 'Send invoice');
    expect(decoded[0].isChecked, isTrue);
    expect(decoded[1].id, '2');
    expect(decoded[1].text, 'Buy SSL cert');
    expect(decoded[1].isChecked, isFalse);
  });

  test('UserNote.parseTags strips #, trims, normalizes spaces and deduplicates', () {
    final parsed = UserNote.parseTags('#Client, reminder, #CLIENT, server info, , #tax');
    expect(parsed, ['Client', 'reminder', 'server_info', 'tax']);
  });

  test('UserNote.displayTitle falls back cleanly from title -> body -> checklist -> Untitled', () {
    final now = DateTime(2026, 12, 23);
    expect(
      UserNote(
        id: '1',
        title: 'Main Title',
        content: 'Body line',
        createdAt: now,
        updatedAt: now,
      ).displayTitle,
      'Main Title',
    );
    expect(
      UserNote(
        id: '2',
        content: '\nFirst body line\nSecond line',
        createdAt: now,
        updatedAt: now,
      ).displayTitle,
      'First body line',
    );
    expect(
      UserNote(
        id: '3',
        checklist: const [NoteChecklistItem(id: 'c1', text: 'Buy domain')],
        createdAt: now,
        updatedAt: now,
      ).displayTitle,
      'Buy domain',
    );
    expect(
      UserNote(id: '4', createdAt: now, updatedAt: now).displayTitle,
      'Untitled Note',
    );
  });

  test('UserNote.toShareText formats title, body, checklist, reminder, and tags cleanly', () {
    final note = UserNote(
      id: 'n1',
      title: 'Client Launch Plan',
      content: 'Confirm DNS propagation before handoff.',
      checklist: const [
        NoteChecklistItem(id: '1', text: 'Backup DB', isChecked: true),
        NoteChecklistItem(id: '2', text: 'Go live', isChecked: false),
      ],
      tags: const ['launch', 'client'],
      reminderAt: DateTime(2026, 12, 25, 10, 30),
      createdAt: DateTime(2026, 12, 23),
      updatedAt: DateTime(2026, 12, 23),
    );

    final text = note.toShareText();
    expect(text, contains('Client Launch Plan'));
    expect(text, contains('Confirm DNS propagation before handoff.'));
    expect(text, contains('[x] Backup DB'));
    expect(text, contains('[ ] Go live'));
    expect(text, contains('Reminder:'));
    expect(text, contains('#launch #client'));
  });
}
