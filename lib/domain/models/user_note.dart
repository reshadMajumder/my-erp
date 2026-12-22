import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

enum NoteColorKey {
  defaultColor('default', 'Default'),
  cream('cream', 'Warm Cream'),
  mint('mint', 'Soft Mint'),
  sky('sky', 'Sky Blue'),
  lavender('lavender', 'Lavender'),
  rose('rose', 'Soft Rose');

  const NoteColorKey(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static NoteColorKey fromDb(String? value) {
    return NoteColorKey.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => NoteColorKey.defaultColor,
    );
  }

  Color? cardTint(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (this) {
      NoteColorKey.defaultColor => null,
      NoteColorKey.cream =>
        isDark ? const Color(0xFF332D1F) : const Color(0xFFFFF8E1),
      NoteColorKey.mint =>
        isDark ? const Color(0xFF1E332B) : const Color(0xFFE8F5E9),
      NoteColorKey.sky =>
        isDark ? const Color(0xFF1C2D3D) : const Color(0xFFE3F2FD),
      NoteColorKey.lavender =>
        isDark ? const Color(0xFF2B243B) : const Color(0xFFF3E5F5),
      NoteColorKey.rose =>
        isDark ? const Color(0xFF382228) : const Color(0xFFFCE4EC),
    };
  }

  Color swatchColor() => switch (this) {
        NoteColorKey.defaultColor => const Color(0xFFE2E8F0),
        NoteColorKey.cream => const Color(0xFFFDE68A),
        NoteColorKey.mint => const Color(0xFFA7F3D0),
        NoteColorKey.sky => const Color(0xFFBAE6FD),
        NoteColorKey.lavender => const Color(0xFFDDD6FE),
        NoteColorKey.rose => const Color(0xFFFBCFE8),
      };
}

class NoteChecklistItem {
  const NoteChecklistItem({
    required this.id,
    required this.text,
    this.isChecked = false,
  });

  final String id;
  final String text;
  final bool isChecked;

  NoteChecklistItem copyWith({
    String? id,
    String? text,
    bool? isChecked,
  }) {
    return NoteChecklistItem(
      id: id ?? this.id,
      text: text ?? this.text,
      isChecked: isChecked ?? this.isChecked,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'is_checked': isChecked,
      };

  factory NoteChecklistItem.fromJson(Map<String, dynamic> json) {
    return NoteChecklistItem(
      id: json['id']?.toString() ?? '',
      text: json['text']?.toString() ?? '',
      isChecked: json['is_checked'] == true,
    );
  }
}

class NoteFolder {
  const NoteFolder({
    required this.id,
    required this.name,
    this.colorHex = '#6366F1',
    this.sortOrder = 0,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String colorHex;
  final int sortOrder;
  final DateTime createdAt;

  Color get color {
    final cleaned = colorHex.replaceAll('#', '').trim();
    if (cleaned.length == 6) {
      final parsed = int.tryParse('FF$cleaned', radix: 16);
      if (parsed != null) return Color(parsed);
    }
    return const Color(0xFF6366F1);
  }
}

class UserNote {
  const UserNote({
    required this.id,
    this.folderId,
    this.folderName,
    this.title = '',
    this.content = '',
    this.checklist = const [],
    this.tags = const [],
    this.colorKey = NoteColorKey.defaultColor,
    this.isPinned = false,
    this.isFavorite = false,
    this.reminderAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String? folderId;
  final String? folderName;
  final String title;
  final String content;
  final List<NoteChecklistItem> checklist;
  final List<String> tags;
  final NoteColorKey colorKey;
  final bool isPinned;
  final bool isFavorite;
  final DateTime? reminderAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayTitle {
    final t = title.trim();
    if (t.isNotEmpty) return t;
    final firstLine = content
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .firstOrNull;
    if (firstLine != null) return firstLine;
    final firstCheck = checklist
        .map((c) => c.text.trim())
        .where((c) => c.isNotEmpty)
        .firstOrNull;
    if (firstCheck != null) return firstCheck;
    return 'Untitled Note';
  }

  String get tagsRaw => tags.join(', ');

  int get checklistDoneCount => checklist.where((c) => c.isChecked).length;

  static List<String> parseTags(String raw) {
    final seen = <String>{};
    final out = <String>[];
    for (final part in raw.split(RegExp(r'[,\n]'))) {
      var tag = part.trim();
      if (tag.isEmpty) continue;
      if (tag.startsWith('#')) tag = tag.substring(1).trim();
      tag = tag.replaceAll(RegExp(r'\s+'), '_');
      if (tag.isEmpty) continue;
      final key = tag.toLowerCase();
      if (seen.add(key)) {
        out.add(tag);
      }
    }
    return out;
  }

  static String encodeChecklist(List<NoteChecklistItem> items) {
    return jsonEncode(items.map((e) => e.toJson()).toList());
  }

  static List<NoteChecklistItem> decodeChecklist(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((m) => NoteChecklistItem.fromJson(Map<String, dynamic>.from(m)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  String toShareText() {
    final b = StringBuffer();
    b.writeln(displayTitle);
    if (content.trim().isNotEmpty) {
      b.writeln();
      b.writeln(content.trim());
    }
    if (checklist.isNotEmpty) {
      b.writeln();
      for (final item in checklist) {
        b.writeln('${item.isChecked ? '[x]' : '[ ]'} ${item.text}');
      }
    }
    if (reminderAt != null) {
      b.writeln();
      b.writeln(
        'Reminder: ${DateFormat('MMM d, y · h:mm a').format(reminderAt!.toLocal())}',
      );
    }
    if (tags.isNotEmpty) {
      b.writeln();
      b.writeln(tags.map((t) => '#$t').join(' '));
    }
    return b.toString().trim();
  }
}
