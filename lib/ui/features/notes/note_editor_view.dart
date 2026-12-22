import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';

import '../../../data/services/share_service.dart';
import '../../../domain/models/user_note.dart';
import '../../core/erp_store.dart';

class NoteEditorView extends StatefulWidget {
  const NoteEditorView({
    super.key,
    required this.store,
    this.existing,
    this.initialFolderId,
  });

  final ErpStore store;
  final UserNote? existing;
  final String? initialFolderId;

  @override
  State<NoteEditorView> createState() => _NoteEditorViewState();
}

enum _EditorMenuAction { folder, color, askAi, delete }

class _NoteEditorViewState extends State<NoteEditorView> {
  static const _uuid = Uuid();

  late final TextEditingController _titleCtrl =
      TextEditingController(text: widget.existing?.title ?? '');
  late final TextEditingController _bodyCtrl =
      TextEditingController(text: widget.existing?.content ?? '');
  late final TextEditingController _tagsCtrl =
      TextEditingController(text: widget.existing?.tagsRaw ?? '');
  final TextEditingController _checkItemCtrl = TextEditingController();

  late String? _folderId = widget.existing?.folderId ?? widget.initialFolderId;
  late NoteColorKey _colorKey =
      widget.existing?.colorKey ?? NoteColorKey.defaultColor;
  late bool _isPinned = widget.existing?.isPinned ?? false;
  late bool _isFavorite = widget.existing?.isFavorite ?? false;
  late DateTime? _reminderAt = widget.existing?.reminderAt;
  late final List<NoteChecklistItem> _checklist = widget.existing == null
      ? []
      : List<NoteChecklistItem>.from(widget.existing!.checklist);

  bool _showChecklistSection = false;
  bool _saving = false;
  bool _savedOnce = false;
  bool _deleted = false;
  String? _persistedId;

  @override
  void initState() {
    super.initState();
    _persistedId = widget.existing?.id;
    _showChecklistSection = _checklist.isNotEmpty;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _bodyCtrl.dispose();
    _tagsCtrl.dispose();
    _checkItemCtrl.dispose();
    super.dispose();
  }

  bool get _hasAnyContent =>
      _titleCtrl.text.trim().isNotEmpty ||
      _bodyCtrl.text.trim().isNotEmpty ||
      _checklist.isNotEmpty;

  UserNote _buildPreviewNote() {
    final now = DateTime.now();
    final folder = widget.store.noteFolders
        .where((f) => f.id == _folderId)
        .firstOrNull;
    return UserNote(
      id: _persistedId ?? '',
      folderId: _folderId,
      folderName: folder?.name,
      title: _titleCtrl.text.trim(),
      content: _bodyCtrl.text,
      checklist: _checklist,
      tags: UserNote.parseTags(_tagsCtrl.text),
      colorKey: _colorKey,
      isPinned: _isPinned,
      isFavorite: _isFavorite,
      reminderAt: _reminderAt,
      createdAt: widget.existing?.createdAt ?? now,
      updatedAt: now,
    );
  }

  Future<bool> _persistNote({bool showFeedback = false}) async {
    if (_deleted || _saving) return false;
    if (!_hasAnyContent) return false;
    // Commit any text still typed inside the quick checklist input.
    final pendingCheck = _checkItemCtrl.text.trim();
    if (pendingCheck.isNotEmpty) {
      _checklist.add(NoteChecklistItem(id: _uuid.v4(), text: pendingCheck));
      _checkItemCtrl.clear();
    }

    setState(() => _saving = true);
    try {
      final tags = UserNote.parseTags(_tagsCtrl.text);
      if (_persistedId == null) {
        final created = await widget.store.noteRepo.createNote(
          folderId: _folderId,
          title: _titleCtrl.text,
          content: _bodyCtrl.text,
          checklist: _checklist,
          tags: tags,
          colorKey: _colorKey,
          isPinned: _isPinned,
          isFavorite: _isFavorite,
          reminderAt: _reminderAt,
        );
        _persistedId = created.id;
      } else {
        await widget.store.noteRepo.updateNote(
          id: _persistedId!,
          folderId: _folderId,
          title: _titleCtrl.text,
          content: _bodyCtrl.text,
          checklist: _checklist,
          tags: tags,
          colorKey: _colorKey,
          isPinned: _isPinned,
          isFavorite: _isFavorite,
          reminderAt: _reminderAt,
        );
      }
      _savedOnce = true;
      await widget.store.refreshAll(silent: true);
      if (showFeedback && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Note saved.')),
        );
      }
      return true;
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save note: $e')),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAndClose() async {
    if (_hasAnyContent) {
      await _persistNote();
    }
    if (mounted) Navigator.pop(context, _savedOnce);
  }

  void _addChecklistItem() {
    final text = _checkItemCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _checklist.add(NoteChecklistItem(id: _uuid.v4(), text: text));
      _checkItemCtrl.clear();
    });
  }

  Future<void> _pickReminder() async {
    final now = DateTime.now();
    final initialDate = _reminderAt ?? now.add(const Duration(hours: 2));
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (pickedDate == null || !mounted) return;
    final pickedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initialDate),
    );
    if (pickedTime == null || !mounted) return;
    setState(() {
      _reminderAt = DateTime(
        pickedDate.year,
        pickedDate.month,
        pickedDate.day,
        pickedTime.hour,
        pickedTime.minute,
      );
    });
  }

  Future<void> _pickFolder() async {
    final folders = widget.store.noteFolders;
    final picked = await showModalBottomSheet<String?>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Move to Folder',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('No Folder'),
              selected: _folderId == null,
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final f in folders)
              ListTile(
                leading: Icon(Icons.folder_rounded, color: f.color),
                title: Text(f.name),
                selected: _folderId == f.id,
                onTap: () => Navigator.pop(ctx, f.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _folderId = picked.isEmpty ? null : picked);
    }
  }

  Future<void> _shareNote() async {
    final note = _buildPreviewNote();
    final outcome = await ShareService.shareText(
      note.toShareText(),
      subject: note.displayTitle,
    );
    if (outcome == ShareOutcome.copiedFallback && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Note copied — ready to paste in WhatsApp or Messenger!'),
        ),
      );
    }
  }

  Future<void> _askAiAboutNote() async {
    if (_hasAnyContent) {
      await _persistNote();
    }
    if (!mounted) return;
    final noteTitle = _buildPreviewNote().displayTitle;
    Navigator.pop(context, _savedOnce);
    widget.store.aiManager.restoreBubbleAndOpenChat();
    widget.store.aiManager.sendUserMessage(
      'Check my note titled "$noteTitle" and give me a quick summary and any key action items.',
    );
  }

  Future<void> _deleteNote() async {
    if (_persistedId == null) {
      Navigator.pop(context, false);
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Note?'),
        content: const Text('This note will be permanently removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      _deleted = true;
      await widget.store.noteRepo.deleteNote(_persistedId!);
      await widget.store.refreshAll(silent: true);
      if (mounted) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bgTint = _colorKey.cardTint(theme.brightness);
    final bgColor = bgTint ?? theme.scaffoldBackgroundColor;
    final selectedFolder = widget.store.noteFolders
        .where((f) => f.id == _folderId)
        .firstOrNull;
    final editedAt = widget.existing?.updatedAt ?? DateTime.now();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _saveAndClose();
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: bgColor,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Save & Back',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: _saveAndClose,
          ),
          actions: [
            IconButton(
              tooltip: _isPinned ? 'Unpin' : 'Pin to top',
              icon: Icon(
                _isPinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                color: _isPinned ? theme.colorScheme.primary : null,
              ),
              onPressed: () => setState(() => _isPinned = !_isPinned),
            ),
            IconButton(
              tooltip: _isFavorite ? 'Remove Favorite' : 'Favorite',
              icon: Icon(
                _isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                color: _isFavorite ? Colors.amber.shade700 : null,
              ),
              onPressed: () => setState(() => _isFavorite = !_isFavorite),
            ),
            IconButton(
              tooltip: 'Set Reminder',
              icon: Icon(
                _reminderAt != null
                    ? Icons.notifications_active_rounded
                    : Icons.notifications_none_rounded,
                color: _reminderAt != null ? theme.colorScheme.primary : null,
              ),
              onPressed: _pickReminder,
            ),
            IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.share_rounded),
              onPressed: _shareNote,
            ),
            IconButton(
              tooltip: 'Save',
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check_rounded),
              onPressed: _saving ? null : () => _persistNote(showFeedback: true),
            ),
            PopupMenuButton<_EditorMenuAction>(
              onSelected: (action) {
                switch (action) {
                  case _EditorMenuAction.folder:
                    _pickFolder();
                    break;
                  case _EditorMenuAction.color:
                    setState(() {
                      final values = NoteColorKey.values;
                      final next = (values.indexOf(_colorKey) + 1) % values.length;
                      _colorKey = values[next];
                    });
                    break;
                  case _EditorMenuAction.askAi:
                    _askAiAboutNote();
                    break;
                  case _EditorMenuAction.delete:
                    _deleteNote();
                    break;
                }
              },
              itemBuilder: (ctx) => const [
                PopupMenuItem(
                  value: _EditorMenuAction.folder,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.folder_outlined, size: 20),
                    title: Text('Move to Folder'),
                  ),
                ),
                PopupMenuItem(
                  value: _EditorMenuAction.color,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.palette_outlined, size: 20),
                    title: Text('Cycle Note Color'),
                  ),
                ),
                PopupMenuItem(
                  value: _EditorMenuAction.askAi,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.auto_awesome_rounded, size: 20),
                    title: Text('Ask AI About This Note'),
                  ),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: _EditorMenuAction.delete,
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline_rounded, size: 20),
                    title: Text('Delete Note'),
                  ),
                ),
              ],
            ),
          ],
        ),
        body: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: [
                      // Metadata chips (Folder, Reminder, Last Edited)
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ActionChip(
                            avatar: Icon(
                              selectedFolder != null
                                  ? Icons.folder_rounded
                                  : Icons.folder_outlined,
                              size: 16,
                              color: selectedFolder?.color ??
                                  theme.colorScheme.onSurfaceVariant,
                            ),
                            label: Text(
                              selectedFolder?.name ?? 'No folder',
                              style: const TextStyle(fontSize: 12),
                            ),
                            visualDensity: VisualDensity.compact,
                            onPressed: _pickFolder,
                          ),
                          if (_reminderAt != null)
                            InputChip(
                              avatar: Icon(
                                Icons.alarm_rounded,
                                size: 15,
                                color: theme.colorScheme.primary,
                              ),
                              label: Text(
                                DateFormat('MMM d · h:mm a')
                                    .format(_reminderAt!.toLocal()),
                                style: const TextStyle(fontSize: 12),
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: _pickReminder,
                              onDeleted: () =>
                                  setState(() => _reminderAt = null),
                            ),
                          Text(
                            DateFormat('MMM d, y · h:mm a')
                                .format(editedAt.toLocal()),
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Borderless Title
                      TextField(
                        controller: _titleCtrl,
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Title',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                      const SizedBox(height: 6),

                      // Borderless Multiline Body
                      TextField(
                        controller: _bodyCtrl,
                        minLines: 6,
                        maxLines: null,
                        keyboardType: TextInputType.multiline,
                        style: const TextStyle(
                          fontSize: 15.5,
                          height: 1.5,
                        ),
                        decoration: const InputDecoration(
                          hintText: 'Start writing your note...',
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),

                      // Samsung Notes Checklist section
                      if (_showChecklistSection || _checklist.isNotEmpty) ...[
                        const Divider(height: 24),
                        Row(
                          children: [
                            Icon(
                              Icons.checklist_rounded,
                              size: 18,
                              color: theme.colorScheme.primary,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Checklist (${_checklist.where((c) => c.isChecked).length}/${_checklist.length})',
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        for (var i = 0; i < _checklist.length; i++)
                          Row(
                            children: [
                              Checkbox(
                                visualDensity: VisualDensity.compact,
                                value: _checklist[i].isChecked,
                                onChanged: (val) {
                                  setState(() {
                                    _checklist[i] = _checklist[i].copyWith(
                                      isChecked: val ?? false,
                                    );
                                  });
                                },
                              ),
                              Expanded(
                                child: Text(
                                  _checklist[i].text,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    decoration: _checklist[i].isChecked
                                        ? TextDecoration.lineThrough
                                        : null,
                                    color: _checklist[i].isChecked
                                        ? theme.colorScheme.onSurfaceVariant
                                        : null,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove item',
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  setState(() => _checklist.removeAt(i));
                                },
                              ),
                            ],
                          ),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _checkItemCtrl,
                                textInputAction: TextInputAction.done,
                                onSubmitted: (_) => _addChecklistItem(),
                                decoration: const InputDecoration(
                                  hintText: 'Add checklist item...',
                                  isDense: true,
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: 'Add item',
                              onPressed: _addChecklistItem,
                              icon: const Icon(Icons.add, size: 18),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),

            // Bottom organization toolbar (Tags, Color Swatches, Checklist Toggle)
            Container(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.92),
                border: Border(
                  top: BorderSide(
                    color: theme.dividerColor.withValues(alpha: 0.5),
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.tag_rounded,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: TextField(
                            controller: _tagsCtrl,
                            decoration: const InputDecoration(
                              hintText: 'Tags: client, reminder, server',
                              isDense: true,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              filled: false,
                              contentPadding: EdgeInsets.symmetric(vertical: 6),
                            ),
                            style: const TextStyle(fontSize: 13),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Toggle checklist',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(
                            () => _showChecklistSection = !_showChecklistSection,
                          ),
                          icon: Icon(
                            Icons.checklist_rounded,
                            size: 20,
                            color: _showChecklistSection
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        for (final key in NoteColorKey.values)
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(20),
                              onTap: () => setState(() => _colorKey = key),
                              child: Container(
                                width: 24,
                                height: 24,
                                decoration: BoxDecoration(
                                  color: key.swatchColor(),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _colorKey == key
                                        ? theme.colorScheme.primary
                                        : Colors.black26,
                                    width: _colorKey == key ? 2.4 : 1,
                                  ),
                                ),
                                child: _colorKey == key
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 14,
                                        color: theme.colorScheme.primary,
                                      )
                                    : null,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
