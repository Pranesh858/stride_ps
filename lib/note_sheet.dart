import 'package:flutter/material.dart';

import 'database/app_database.dart';
import 'models/note.dart';
import 'widgets/confirm_delete.dart';

const List<Color> kNoteColors = [
  Colors.green,
  Colors.amber,
  Colors.blue,
  Colors.pink,
  Colors.purple,
  Colors.teal,
];

class NoteSheet extends StatefulWidget {
  final Note? note;

  const NoteSheet({super.key, this.note});

  @override
  State<NoteSheet> createState() => _NoteSheetState();
}

class _NoteSheetState extends State<NoteSheet> {
  late final TextEditingController _title;
  late final TextEditingController _body;
  late int _color;
  late bool _pinned;

  @override
  void initState() {
    super.initState();
    _title = TextEditingController(text: widget.note?.title ?? '');
    _body = TextEditingController(text: widget.note?.body ?? '');
    _color = widget.note?.colorIndex ?? 0;
    _pinned = widget.note?.pinned ?? false;
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    final body = _body.text.trim();

    if (title.isEmpty && body.isEmpty) {
      Navigator.pop(context);
      return;
    }

    final now = DateTime.now();
    final db = AppDatabase.instance;

    if (widget.note == null) {
      await db.insertNote(
        Note(
          title: title,
          body: body,
          colorIndex: _color,
          pinned: _pinned,
          createdAt: now,
          updatedAt: now,
        ),
      );
    } else {
      await db.updateNote(
        widget.note!.copyWith(
          title: title,
          body: body,
          colorIndex: _color,
          pinned: _pinned,
          updatedAt: now,
        ),
      );
    }

    if (!mounted) return;
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final ok = await confirmDelete(context, 'this note');
    if (!ok || !mounted) return;
    await AppDatabase.instance.deleteNote(widget.note!.id!);
    if (!mounted) return;
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.note != null;
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    editing ? 'Edit note' : 'New note',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (editing)
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete',
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Title (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _body,
              autofocus: !editing,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (int i = 0; i < kNoteColors.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: GestureDetector(
                      onTap: () => setState(() => _color = i),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: kNoteColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: _color == i
                                ? colors.onSurface
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Pin to top'),
              value: _pinned,
              onChanged: (v) => setState(() => _pinned = v),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _save, child: const Text('Save')),
            ),
          ],
        ),
      ),
    );
  }
}
