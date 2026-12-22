import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../data/services/share_service.dart';
import '../../../domain/models/user_note.dart';
import '../../core/erp_store.dart';
import '../../core/widgets/empty_state_view.dart';
import 'note_editor_view.dart';

enum _NoteSort { modified, created, title }

enum _NoteCardAction { pin, favorite, move, share, askAi, delete }

class NotesView extends StatefulWidget {
  const NotesView({super.key, required this.store});

  final ErpStore store;

  @override
  State<NotesView> createState() => _NotesViewState();
}

class _NotesViewState extends State<NotesView> {
  String _viewKey = 'all'; // 'all', 'favorites', 'reminders', or folder UUID
  String? _selectedTag;
  String _search = '';
  bool _isGrid = true;
  _NoteSort _sort = _NoteSort.modified;

  Future<void> _openEditor([UserNote? note]) async {
    final initialFolderId =
        (_viewKey != 'all' && _viewKey != 'favorites' && _viewKey != 'reminders')
            ? _viewKey
            : null;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => NoteEditorView(
          store: widget.store,
          existing: note,
          initialFolderId: initialFolderId,
        ),
      ),
    );
  }

  Future<void> _createFolder() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Folder'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Folder Name',
            hintText: 'e.g. Clients, Personal, Servers',
          ),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await widget.store.noteRepo.createFolder(name: name);
      await widget.store.refreshAll();
    }
  }

  Future<void> _renameFolder(NoteFolder folder) async {
    final ctrl = TextEditingController(text: folder.name);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Rename Folder'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Folder Name'),
          onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('Rename'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      await widget.store.noteRepo.renameFolder(folder.id, name);
      await widget.store.refreshAll();
    }
  }

  Future<void> _deleteFolder(NoteFolder folder) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Folder?'),
        content: Text(
          'Delete "${folder.name}"? Notes inside will stay safe in All notes.',
        ),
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
      await widget.store.noteRepo.deleteFolder(folder.id);
      if (_viewKey == folder.id) setState(() => _viewKey = 'all');
      await widget.store.refreshAll();
    }
  }

  Future<void> _openFoldersSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) {
        return ListenableBuilder(
          listenable: widget.store,
          builder: (ctx, _) {
            final allNotes = widget.store.notes;
            final folders = widget.store.noteFolders;
            final tags = _collectTags(allNotes);

            return SafeArea(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.72,
                ),
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      child: Row(
                        children: [
                          Text(
                            'Folders',
                            style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: _createFolder,
                            icon: const Icon(Icons.create_new_folder_outlined,
                                size: 18),
                            label: const Text('New'),
                          ),
                        ],
                      ),
                    ),
                    _folderNavTile(
                      label: 'All notes',
                      icon: Icons.sticky_note_2_outlined,
                      count: allNotes.length,
                      selected: _viewKey == 'all' && _selectedTag == null,
                      onTap: () {
                        setState(() {
                          _viewKey = 'all';
                          _selectedTag = null;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                    _folderNavTile(
                      label: 'Favorites',
                      icon: Icons.star_border_rounded,
                      count: allNotes.where((n) => n.isFavorite).length,
                      selected: _viewKey == 'favorites',
                      onTap: () {
                        setState(() {
                          _viewKey = 'favorites';
                          _selectedTag = null;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                    _folderNavTile(
                      label: 'Reminders',
                      icon: Icons.alarm_rounded,
                      count: allNotes.where((n) => n.reminderAt != null).length,
                      selected: _viewKey == 'reminders',
                      onTap: () {
                        setState(() {
                          _viewKey = 'reminders';
                          _selectedTag = null;
                        });
                        Navigator.pop(ctx);
                      },
                    ),
                    if (folders.isNotEmpty) const Divider(),
                    for (final f in folders)
                      _folderNavTile(
                        label: f.name,
                        icon: Icons.folder_rounded,
                        iconColor: f.color,
                        count: allNotes.where((n) => n.folderId == f.id).length,
                        selected: _viewKey == f.id,
                        onTap: () {
                          setState(() {
                            _viewKey = f.id;
                            _selectedTag = null;
                          });
                          Navigator.pop(ctx);
                        },
                        onRename: () => _renameFolder(f),
                        onDelete: () => _deleteFolder(f),
                      ),
                    if (tags.isNotEmpty) ...[
                      const Divider(),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                        child: Text(
                          'Tags',
                          style: Theme.of(ctx).textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final t in tags)
                              ChoiceChip(
                                label: Text('#$t'),
                                visualDensity: VisualDensity.compact,
                                selected: _selectedTag == t,
                                onSelected: (_) {
                                  setState(() {
                                    _selectedTag = _selectedTag == t ? null : t;
                                  });
                                  Navigator.pop(ctx);
                                },
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _moveNote(UserNote note) async {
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
              'Move "${note.displayTitle}"',
              style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.folder_off_outlined),
              title: const Text('No Folder'),
              onTap: () => Navigator.pop(ctx, ''),
            ),
            for (final f in folders)
              ListTile(
                leading: Icon(Icons.folder_rounded, color: f.color),
                title: Text(f.name),
                onTap: () => Navigator.pop(ctx, f.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null) {
      await widget.store.noteRepo.moveToFolder(
        note.id,
        picked.isEmpty ? null : picked,
      );
      await widget.store.refreshAll();
    }
  }

  Future<void> _handleNoteAction(UserNote note, _NoteCardAction action) async {
    switch (action) {
      case _NoteCardAction.pin:
        await widget.store.noteRepo.togglePin(note.id, !note.isPinned);
        await widget.store.refreshAll();
        break;
      case _NoteCardAction.favorite:
        await widget.store.noteRepo.toggleFavorite(note.id, !note.isFavorite);
        await widget.store.refreshAll();
        break;
      case _NoteCardAction.move:
        await _moveNote(note);
        break;
      case _NoteCardAction.share:
        final outcome = await ShareService.shareText(
          note.toShareText(),
          subject: note.displayTitle,
        );
        if (outcome == ShareOutcome.copiedFallback && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Note copied — ready to paste in WhatsApp or Messenger!',
              ),
            ),
          );
        }
        break;
      case _NoteCardAction.askAi:
        widget.store.aiManager.restoreBubbleAndOpenChat();
        widget.store.aiManager.sendUserMessage(
          'Analyze my note titled "${note.displayTitle}" and tell me the key points or anything I should do next.',
        );
        break;
      case _NoteCardAction.delete:
        final ok = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Delete Note?'),
            content: Text('Delete "${note.displayTitle}" permanently?'),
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
          await widget.store.noteRepo.deleteNote(note.id);
          await widget.store.refreshAll();
        }
        break;
    }
  }

  List<String> _collectTags(List<UserNote> notes) {
    final seen = <String>{};
    final out = <String>[];
    for (final n in notes) {
      for (final t in n.tags) {
        if (seen.add(t.toLowerCase())) out.add(t);
      }
    }
    out.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return out;
  }

  String _currentHeading(List<NoteFolder> folders) {
    if (_selectedTag != null) return '#$_selectedTag';
    if (_viewKey == 'all') return 'All notes';
    if (_viewKey == 'favorites') return 'Favorites';
    if (_viewKey == 'reminders') return 'Reminders';
    final match = folders.where((f) => f.id == _viewKey).firstOrNull;
    return match?.name ?? 'All notes';
  }

  List<UserNote> _filteredNotes(List<UserNote> allNotes) {
    final q = _search.trim().toLowerCase();
    final list = allNotes.where((n) {
      if (_viewKey == 'favorites' && !n.isFavorite) return false;
      if (_viewKey == 'reminders' && n.reminderAt == null) return false;
      if (_viewKey != 'all' &&
          _viewKey != 'favorites' &&
          _viewKey != 'reminders' &&
          n.folderId != _viewKey) {
        return false;
      }
      if (_selectedTag != null &&
          !n.tags.any((t) => t.toLowerCase() == _selectedTag!.toLowerCase())) {
        return false;
      }
      if (q.isEmpty) return true;
      final inTitle = n.title.toLowerCase().contains(q);
      final inBody = n.content.toLowerCase().contains(q);
      final inTags = n.tags.any((t) => t.toLowerCase().contains(q));
      final inCheck = n.checklist.any((c) => c.text.toLowerCase().contains(q));
      return inTitle || inBody || inTags || inCheck;
    }).toList();

    list.sort((a, b) {
      if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
      return switch (_sort) {
        _NoteSort.modified => b.updatedAt.compareTo(a.updatedAt),
        _NoteSort.created => b.createdAt.compareTo(a.createdAt),
        _NoteSort.title =>
          a.displayTitle.toLowerCase().compareTo(b.displayTitle.toLowerCase()),
      };
    });
    return list;
  }

  Widget _folderNavTile({
    required String label,
    required IconData icon,
    Color? iconColor,
    required int count,
    required bool selected,
    required VoidCallback onTap,
    VoidCallback? onRename,
    VoidCallback? onDelete,
  }) {
    final theme = Theme.of(context);
    return ListTile(
      dense: true,
      selected: selected,
      selectedTileColor:
          theme.colorScheme.primaryContainer.withValues(alpha: 0.55),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      leading: Icon(
        icon,
        size: 19,
        color: iconColor ?? (selected ? theme.colorScheme.primary : null),
      ),
      title: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (onRename != null || onDelete != null)
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              iconSize: 16,
              onSelected: (v) {
                if (v == 'rename') onRename?.call();
                if (v == 'delete') onDelete?.call();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'rename', child: Text('Rename')),
                PopupMenuItem(value: 'delete', child: Text('Delete')),
              ],
            ),
        ],
      ),
      onTap: onTap,
    );
  }

  Widget _buildNotesLayout({
    required List<UserNote> notes,
    required double maxWidth,
  }) {
    final pinned = notes.where((n) => n.isPinned).toList();
    final others = notes.where((n) => !n.isPinned).toList();

    Widget renderGroup(List<UserNote> group) {
      if (!_isGrid) {
        return Column(
          children: [
            for (var i = 0; i < group.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _NoteCard(
                key: ValueKey(group[i].id),
                note: group[i],
                compact: false,
                onTap: () => _openEditor(group[i]),
                onAction: (a) => _handleNoteAction(group[i], a),
              ),
            ],
          ],
        );
      }

      final cols = maxWidth >= 720 ? 3 : 2;
      final rowCount = (group.length / cols).ceil();
      return Column(
        children: [
          for (var r = 0; r < rowCount; r++) ...[
            if (r > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var c = 0; c < cols; c++) ...[
                  if (c > 0) const SizedBox(width: 10),
                  Expanded(
                    child: r * cols + c < group.length
                        ? _NoteCard(
                            key: ValueKey(group[r * cols + c].id),
                            note: group[r * cols + c],
                            compact: true,
                            onTap: () => _openEditor(group[r * cols + c]),
                            onAction: (a) =>
                                _handleNoteAction(group[r * cols + c], a),
                          )
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
        ],
      );
    }

    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (pinned.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, left: 2),
            child: Row(
              children: [
                Icon(
                  Icons.push_pin_rounded,
                  size: 14,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 4),
                Text(
                  'Pinned',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          renderGroup(pinned),
          if (others.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.only(bottom: 8, left: 2),
              child: Text(
                'Others',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ],
        if (others.isNotEmpty) renderGroup(others),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final theme = Theme.of(context);
        final screenW = MediaQuery.sizeOf(context).width;
        final isDesktopSidebar = screenW >= 900;
        final isWideBar = screenW >= 760;
        final pad = screenW < 600 ? 14.0 : 20.0;

        final allNotes = widget.store.notes;
        final folders = widget.store.noteFolders;
        final tags = _collectTags(allNotes);
        final filtered = _filteredNotes(allNotes);
        final heading = _currentHeading(folders);

        final mainArea = Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: isWideBar
              ? null
              : FloatingActionButton(
                  tooltip: 'New Note',
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18),
                  ),
                  onPressed: () => _openEditor(),
                  child: const Icon(Icons.edit_outlined),
                ),
          body: ListView(
            padding: EdgeInsets.fromLTRB(pad, pad, pad, isWideBar ? 32 : 96),
            children: [
              // Samsung Notes header
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          heading,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${filtered.length} ${filtered.length == 1 ? 'note' : 'notes'} · AI can read & analyze',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!isDesktopSidebar)
                    IconButton(
                      tooltip: 'Folders & Tags',
                      onPressed: _openFoldersSheet,
                      icon: const Icon(Icons.folder_outlined),
                    ),
                  PopupMenuButton<_NoteSort>(
                    tooltip: 'Sort notes',
                    icon: const Icon(Icons.sort_rounded),
                    initialValue: _sort,
                    onSelected: (v) => setState(() => _sort = v),
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: _NoteSort.modified,
                        child: Text('Date modified'),
                      ),
                      PopupMenuItem(
                        value: _NoteSort.created,
                        child: Text('Date created'),
                      ),
                      PopupMenuItem(
                        value: _NoteSort.title,
                        child: Text('Title A–Z'),
                      ),
                    ],
                  ),
                  IconButton(
                    tooltip: _isGrid ? 'List view' : 'Grid view',
                    onPressed: () => setState(() => _isGrid = !_isGrid),
                    icon: Icon(
                      _isGrid
                          ? Icons.view_agenda_outlined
                          : Icons.grid_view_rounded,
                    ),
                  ),
                  if (isWideBar) ...[
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: () => _openEditor(),
                      icon: const Icon(Icons.edit_outlined, size: 17),
                      label: const Text('New Note'),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),

              // Mobile folder/view strip
              if (!isDesktopSidebar) ...[
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        label: Text('All (${allNotes.length})'),
                        visualDensity: VisualDensity.compact,
                        selected: _viewKey == 'all' && _selectedTag == null,
                        onSelected: (_) => setState(() {
                          _viewKey = 'all';
                          _selectedTag = null;
                        }),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Favorites'),
                        visualDensity: VisualDensity.compact,
                        selected: _viewKey == 'favorites',
                        onSelected: (_) => setState(() {
                          _viewKey = 'favorites';
                          _selectedTag = null;
                        }),
                      ),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: const Text('Reminders'),
                        visualDensity: VisualDensity.compact,
                        selected: _viewKey == 'reminders',
                        onSelected: (_) => setState(() {
                          _viewKey = 'reminders';
                          _selectedTag = null;
                        }),
                      ),
                      for (final f in folders) ...[
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text(f.name),
                          visualDensity: VisualDensity.compact,
                          selected: _viewKey == f.id,
                          onSelected: (_) => setState(() {
                            _viewKey = f.id;
                            _selectedTag = null;
                          }),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 10),
              ],

              // Search bar
              TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded, size: 19),
                  hintText: 'Search notes, checklists, #tags...',
                  isDense: true,
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
              const SizedBox(height: 16),

              if (filtered.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 28),
                    child: EmptyStateView(
                      icon: Icons.sticky_note_2_outlined,
                      title: allNotes.isEmpty
                          ? 'No notes yet'
                          : 'No matching notes',
                      message: allNotes.isEmpty
                          ? 'Capture reminders, client info, checklists, or ideas. Your AI Chief of Staff can read and recall them anytime.'
                          : 'Try another folder, tag, or search term.',
                      actionLabel: allNotes.isEmpty ? 'Create Note' : null,
                      onAction: allNotes.isEmpty ? () => _openEditor() : null,
                    ),
                  ),
                )
              else
                LayoutBuilder(
                  builder: (context, constraints) => _buildNotesLayout(
                    notes: filtered,
                    maxWidth: constraints.maxWidth,
                  ),
                ),
            ],
          ),
        );

        if (!isDesktopSidebar) return mainArea;

        return Row(
          children: [
            Material(
              color: theme.colorScheme.surface,
              child: SizedBox(
                width: 224,
                child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(10, 14, 10, 16),
                      children: [
                        _folderNavTile(
                          label: 'All notes',
                          icon: Icons.sticky_note_2_outlined,
                          count: allNotes.length,
                          selected: _viewKey == 'all' && _selectedTag == null,
                          onTap: () => setState(() {
                            _viewKey = 'all';
                            _selectedTag = null;
                          }),
                        ),
                        _folderNavTile(
                          label: 'Favorites',
                          icon: Icons.star_border_rounded,
                          count: allNotes.where((n) => n.isFavorite).length,
                          selected: _viewKey == 'favorites',
                          onTap: () => setState(() {
                            _viewKey = 'favorites';
                            _selectedTag = null;
                          }),
                        ),
                        _folderNavTile(
                          label: 'Reminders',
                          icon: Icons.alarm_rounded,
                          count: allNotes
                              .where((n) => n.reminderAt != null)
                              .length,
                          selected: _viewKey == 'reminders',
                          onTap: () => setState(() {
                            _viewKey = 'reminders';
                            _selectedTag = null;
                          }),
                        ),
                        const SizedBox(height: 10),
                        const Divider(height: 1),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(10, 10, 4, 4),
                          child: Row(
                            children: [
                              Text(
                                'FOLDERS',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  letterSpacing: 0.8,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'New Folder',
                                visualDensity: VisualDensity.compact,
                                onPressed: _createFolder,
                                icon: const Icon(
                                  Icons.create_new_folder_outlined,
                                  size: 18,
                                ),
                              ),
                            ],
                          ),
                        ),
                        for (final f in folders)
                          _folderNavTile(
                            label: f.name,
                            icon: Icons.folder_rounded,
                            iconColor: f.color,
                            count: allNotes
                                .where((n) => n.folderId == f.id)
                                .length,
                            selected: _viewKey == f.id,
                            onTap: () => setState(() {
                              _viewKey = f.id;
                              _selectedTag = null;
                            }),
                            onRename: () => _renameFolder(f),
                            onDelete: () => _deleteFolder(f),
                          ),
                        if (tags.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          const Divider(height: 1),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                            child: Text(
                              'TAGS',
                              style: theme.textTheme.labelSmall?.copyWith(
                                letterSpacing: 0.8,
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 6),
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (final t in tags)
                                  ChoiceChip(
                                    label: Text(
                                      '#$t',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                    selected: _selectedTag == t,
                                    onSelected: (_) => setState(() {
                                      _selectedTag =
                                          _selectedTag == t ? null : t;
                                    }),
                                  ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: mainArea),
          ],
        );
      },
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    super.key,
    required this.note,
    required this.compact,
    required this.onTap,
    required this.onAction,
  });

  final UserNote note;
  final bool compact;
  final VoidCallback onTap;
  final ValueChanged<_NoteCardAction> onAction;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = note.colorKey.cardTint(theme.brightness);
    final bodyPreview = note.content.trim();

    return Card(
      color: tint,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.displayTitle,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (note.isPinned)
                    Padding(
                      padding: const EdgeInsets.only(left: 4, top: 2),
                      child: Icon(
                        Icons.push_pin_rounded,
                        size: 14,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  if (note.isFavorite)
                    Padding(
                      padding: const EdgeInsets.only(left: 3, top: 2),
                      child: Icon(
                        Icons.star_rounded,
                        size: 15,
                        color: Colors.amber.shade700,
                      ),
                    ),
                  SizedBox(
                    width: 24,
                    height: 24,
                    child: PopupMenuButton<_NoteCardAction>(
                      padding: EdgeInsets.zero,
                      iconSize: 17,
                      onSelected: onAction,
                      itemBuilder: (_) => [
                        PopupMenuItem(
                          value: _NoteCardAction.pin,
                          child: Text(note.isPinned ? 'Unpin' : 'Pin'),
                        ),
                        PopupMenuItem(
                          value: _NoteCardAction.favorite,
                          child: Text(
                            note.isFavorite ? 'Unfavorite' : 'Favorite',
                          ),
                        ),
                        const PopupMenuItem(
                          value: _NoteCardAction.move,
                          child: Text('Move to Folder'),
                        ),
                        const PopupMenuItem(
                          value: _NoteCardAction.share,
                          child: Text('Share'),
                        ),
                        const PopupMenuItem(
                          value: _NoteCardAction.askAi,
                          child: Text('Ask AI'),
                        ),
                        const PopupMenuDivider(),
                        const PopupMenuItem(
                          value: _NoteCardAction.delete,
                          child: Text('Delete'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (bodyPreview.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  bodyPreview,
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.38,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: compact ? 4 : 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
              if (note.checklist.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.checklist_rounded,
                        size: 13,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${note.checklistDoneCount}/${note.checklist.length}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (note.reminderAt != null || note.tags.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (note.reminderAt != null)
                      Text(
                        DateFormat('MMM d, h:mm a')
                            .format(note.reminderAt!.toLocal()),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    for (final t in note.tags.take(3))
                      Text(
                        '#$t',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Text(
                [
                  if (note.folderName != null && note.folderName!.isNotEmpty)
                    note.folderName!,
                  DateFormat('MMM d').format(note.updatedAt.toLocal()),
                ].join(' · '),
                style: TextStyle(
                  fontSize: 10.5,
                  color: theme.colorScheme.onSurfaceVariant
                      .withValues(alpha: 0.8),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
