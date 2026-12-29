import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'database/app_database.dart';
import 'models/habit.dart';
import 'models/money_entry.dart';
import 'models/note.dart';
import 'models/task_item.dart';
import 'note_sheet.dart';
import 'theme/app_theme.dart';
import 'theme/theme_controller.dart';
import 'widgets/animated_number.dart';
import 'widgets/confirm_delete.dart';
import 'widgets/fade_slide_in.dart';

class HomePage extends StatefulWidget {
  final void Function(int tabIndex) onOpenTab;

  const HomePage({super.key, required this.onOpenTab});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _loading = true;
  double _spentToday = 0;
  double _spentMonth = 0;
  List<MoneyEntry> _allEntries = [];
  List<MoneyEntry> _todayEntries = [];
  List<TaskItem> _allTasks = [];
  List<TaskItem> _dueTasks = [];
  List<Habit> _habits = [];
  Map<int, Set<String>> _checkins = {};
  List<Note> _notes = [];

  bool _searching = false;
  String _query = '';
  final TextEditingController _queryController = TextEditingController();

  static const List<String> _weekdays = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];
  static const List<String> _months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  @override
  void initState() {
    super.initState();
    _load();
    AppDatabase.changes.addListener(_load);
  }

  @override
  void dispose() {
    AppDatabase.changes.removeListener(_load);
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final db = AppDatabase.instance;
    final entries = await db.getEntries();
    final tasks = await db.getTasks();
    final habits = await db.getHabits();
    final checkins = await db.getCheckins();
    final notes = await db.getNotes();
    if (!mounted) return;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    double spentToday = 0;
    double spentMonth = 0;
    final List<MoneyEntry> todayEntries = [];

    for (final e in entries) {
      final sameMonth = e.date.year == now.year && e.date.month == now.month;
      final isToday = sameMonth && e.date.day == now.day;
      if (isToday) {
        todayEntries.add(e);
      }
      if (e.isExpense && sameMonth) {
        spentMonth += e.amount;
        if (isToday) {
          spentToday += e.amount;
        }
      }
    }

    final due = tasks
        .where(
          (t) => !t.isDone && t.dueDate != null && !t.dueDate!.isAfter(today),
        )
        .toList();
    due.sort((a, b) => a.dueDate!.compareTo(b.dueDate!));

    setState(() {
      _spentToday = spentToday;
      _spentMonth = spentMonth;
      _allEntries = entries;
      _todayEntries = todayEntries;
      _allTasks = tasks;
      _dueTasks = due;
      _habits = habits;
      _checkins = checkins;
      _notes = notes;
      _loading = false;
    });
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _dueLabel(DateTime due) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = due.difference(today).inDays;
    if (diff == 0) return 'Today';
    if (diff < 0) return 'Overdue by ${-diff}d';
    return '${due.day}/${due.month}/${due.year}';
  }

  // ---------- Actions ----------

  Future<void> _deleteEntry(MoneyEntry e) async {
    final ok = await confirmDelete(context, '"${e.title}"');
    if (!ok) return;
    await AppDatabase.instance.deleteEntry(e.id!);
  }

  Future<void> _deleteTask(TaskItem t) async {
    final ok = await confirmDelete(context, '"${t.title}"');
    if (!ok) return;
    await AppDatabase.instance.deleteTask(t.id!);
  }

  Future<void> _completeTask(TaskItem t) async {
    HapticFeedback.lightImpact();
    await AppDatabase.instance.setTaskDone(t.id!, true);
  }

  Future<void> _toggleHabit(Habit h) async {
    HapticFeedback.lightImpact();
    final key = dayKey(DateTime.now());
    final done = _checkins[h.id]?.contains(key) ?? false;
    await AppDatabase.instance.setCheckin(h.id!, key, !done);
  }

  Future<void> _openNote(Note? note) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => NoteSheet(note: note),
    );
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _query = '';
        _queryController.clear();
      }
    });
  }

  void _openThemeSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Appearance', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ValueListenableBuilder<ThemeMode>(
              valueListenable: ThemeController.mode,
              builder: (context, mode, _) => SegmentedButton<ThemeMode>(
                segments: const [
                  ButtonSegment(
                    value: ThemeMode.system,
                    icon: Icon(Icons.brightness_auto),
                    label: Text('System'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.light,
                    icon: Icon(Icons.light_mode),
                    label: Text('Light'),
                  ),
                  ButtonSegment(
                    value: ThemeMode.dark,
                    icon: Icon(Icons.dark_mode),
                    label: Text('Dark'),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) => ThemeController.set(s.first),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  // ---------- Search ----------

  Widget _searchField() {
    final colors = Theme.of(context).colorScheme;

    return Container(
      key: const ValueKey('search'),
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(20),
      ),
      child: TextField(
        controller: _queryController,
        autofocus: true,
        textInputAction: TextInputAction.search,
        onChanged: (v) => setState(() => _query = v.trim()),
        decoration: const InputDecoration(
          hintText: 'Search everything',
          border: InputBorder.none,
          isDense: true,
        ),
      ),
    );
  }

  Widget _resultHeader(String title, int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        '$title ($count)',
        style: Theme.of(context).textTheme.titleSmall,
      ),
    );
  }

  Widget _searchBody() {
    final q = _query.toLowerCase();

    if (q.isEmpty) {
      return const Center(
        child: Text('Search entries, tasks, notes and habits'),
      );
    }

    final entries = _allEntries
        .where(
          (e) =>
              e.title.toLowerCase().contains(q) ||
              e.category.toLowerCase().contains(q) ||
              e.amount.toStringAsFixed(0).contains(q),
        )
        .toList();
    final tasks = _allTasks
        .where((t) => t.title.toLowerCase().contains(q))
        .toList();
    final notes = _notes
        .where(
          (n) =>
              n.title.toLowerCase().contains(q) ||
              n.body.toLowerCase().contains(q),
        )
        .toList();
    final habits = _habits
        .where((h) => h.name.toLowerCase().contains(q))
        .toList();

    if (entries.isEmpty && tasks.isEmpty && notes.isEmpty && habits.isEmpty) {
      return Center(child: Text('Nothing found for "$_query"'));
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (entries.isNotEmpty) ...[
          _resultHeader('Money', entries.length),
          for (final e in entries.take(20))
            ListTile(
              leading: Icon(
                e.isExpense ? Icons.arrow_upward : Icons.arrow_downward,
                color: e.isExpense ? AppColors.expense : AppColors.income,
              ),
              title: Text(e.title),
              subtitle: Text(
                '${e.category} · ${e.date.day}/${e.date.month}/${e.date.year}',
              ),
              trailing: Text(
                '${e.isExpense ? '-' : '+'}₹${e.amount.toStringAsFixed(0)}',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: e.isExpense ? AppColors.expense : AppColors.income,
                ),
              ),
              onTap: () => widget.onOpenTab(1),
            ),
        ],
        if (tasks.isNotEmpty) ...[
          _resultHeader('Tasks', tasks.length),
          for (final t in tasks.take(20))
            ListTile(
              leading: Icon(
                t.isDone ? Icons.check_circle : Icons.radio_button_unchecked,
              ),
              title: Text(
                t.title,
                style: t.isDone
                    ? const TextStyle(
                        decoration: TextDecoration.lineThrough,
                        color: Colors.grey,
                      )
                    : null,
              ),
              subtitle: t.dueDate == null ? null : Text(_dueLabel(t.dueDate!)),
              onTap: () => widget.onOpenTab(2),
            ),
        ],
        if (notes.isNotEmpty) ...[
          _resultHeader('Notes', notes.length),
          for (final n in notes.take(20))
            ListTile(
              leading: const Icon(Icons.sticky_note_2_outlined),
              title: Text(n.title.isEmpty ? 'Note' : n.title),
              subtitle: Text(
                n.body.replaceAll('\n', ' '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => _openNote(n),
            ),
        ],
        if (habits.isNotEmpty) ...[
          _resultHeader('Habits', habits.length),
          for (final h in habits.take(20))
            ListTile(
              leading: const Icon(Icons.local_fire_department),
              title: Text(h.name),
              onTap: () => widget.onOpenTab(3),
            ),
        ],
      ],
    );
  }

  // ---------- Notes ----------

  Widget _notesSection() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
            child: Row(
              children: [
                const Icon(Icons.sticky_note_2_outlined, size: 20),
                const SizedBox(width: 8),
                Text('Notes', style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.add),
                  tooltip: 'New note',
                  onPressed: () => _openNote(null),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 112,
            child: _notes.isEmpty
                ? Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: _NoteEmpty(onTap: () => _openNote(null)),
                  )
                : ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: _notes.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(width: 10),
                    itemBuilder: (context, index) => _NoteCard(
                      note: _notes[index],
                      onTap: () => _openNote(_notes[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ---------- Small pieces ----------

  Widget _deleteButton(VoidCallback onPressed) {
    return IconButton(
      icon: const Icon(Icons.delete_outline, size: 20),
      tooltip: 'Delete',
      visualDensity: VisualDensity.compact,
      onPressed: onPressed,
    );
  }

  Widget _entryRow(MoneyEntry e) {
    final color = e.isExpense ? AppColors.expense : AppColors.income;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        e.isExpense ? Icons.arrow_upward : Icons.arrow_downward,
        color: color,
      ),
      title: Text(e.title),
      subtitle: Text(e.category),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${e.isExpense ? '-' : '+'}₹${e.amount.toStringAsFixed(0)}',
            style: TextStyle(fontWeight: FontWeight.w600, color: color),
          ),
          _deleteButton(() => _deleteEntry(e)),
        ],
      ),
    );
  }

  Widget _taskRow(TaskItem t) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final overdue = t.dueDate != null && t.dueDate!.isBefore(today);

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(value: false, onChanged: (_) => _completeTask(t)),
      title: Text(t.title),
      subtitle: t.dueDate == null
          ? null
          : Text(
              _dueLabel(t.dueDate!),
              style: TextStyle(
                color: overdue ? Theme.of(context).colorScheme.error : null,
              ),
            ),
      trailing: _deleteButton(() => _deleteTask(t)),
    );
  }

  Widget _habitRow(Habit h) {
    final days = _checkins[h.id] ?? <String>{};
    final streak = currentStreak(days);
    final doneToday = days.contains(dayKey(DateTime.now()));

    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(h.name),
      subtitle: streak > 0
          ? Text(streak == 1 ? '1 day streak' : '$streak day streak')
          : null,
      trailing: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, animation) =>
            ScaleTransition(scale: animation, child: child),
        child: doneToday
            ? IconButton.filled(
                key: const ValueKey('done'),
                onPressed: () => _toggleHabit(h),
                icon: const Icon(Icons.check),
              )
            : IconButton.outlined(
                key: const ValueKey('todo'),
                onPressed: () => _toggleHabit(h),
                icon: const Icon(Icons.check),
              ),
      ),
    );
  }

  // ---------- Cards ----------

  Widget _moneyCard() {
    final shown = _todayEntries.take(5).toList();

    return _SectionCard(
      icon: Icons.account_balance_wallet,
      title: 'Money',
      onHeaderTap: () => widget.onOpenTab(1),
      children: [
        Row(
          children: [
            Expanded(
              child: _Stat(label: 'Spent today', value: _spentToday),
            ),
            Expanded(
              child: _Stat(label: 'This month', value: _spentMonth),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (shown.isEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text('No entries today.'),
          ),
        for (final e in shown) _entryRow(e),
        if (_todayEntries.length > 5)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('+${_todayEntries.length - 5} more today'),
          ),
      ],
    );
  }

  Widget _tasksCard() {
    return _SectionCard(
      icon: Icons.check_circle_outline,
      title: 'Tasks due',
      onHeaderTap: () => widget.onOpenTab(2),
      children: _dueTasks.isEmpty
          ? const [Text('Nothing due today.')]
          : [
              for (final t in _dueTasks.take(5)) _taskRow(t),
              if (_dueTasks.length > 5)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('+${_dueTasks.length - 5} more'),
                ),
            ],
    );
  }

  Widget _habitsCard() {
    final todayKey = dayKey(DateTime.now());
    final doneCount = _habits
        .where((h) => _checkins[h.id]?.contains(todayKey) ?? false)
        .length;

    return _SectionCard(
      icon: Icons.local_fire_department,
      title: 'Habits',
      onHeaderTap: () => widget.onOpenTab(3),
      children: _habits.isEmpty
          ? const [Text('No habits yet. Open Habits to start one.')]
          : [
              Text('$doneCount of ${_habits.length} done today'),
              const SizedBox(height: 8),
              TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: doneCount / _habits.length),
                duration: const Duration(milliseconds: 500),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => LinearProgressIndicator(
                  value: v,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(height: 4),
              for (final h in _habits) _habitRow(h),
            ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: _searching
              ? _searchField()
              : const Text('Home', key: ValueKey('title')),
        ),
        actions: [
          IconButton(
            icon: Icon(_searching ? Icons.close : Icons.search),
            tooltip: _searching ? 'Close search' : 'Search',
            onPressed: _toggleSearch,
          ),
          if (!_searching)
            IconButton(
              icon: const Icon(Icons.brightness_6_outlined),
              tooltip: 'Appearance',
              onPressed: _openThemeSheet,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _searching
          ? _searchBody()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting(),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                        ),
                      ],
                    ),
                  ),
                  FadeSlideIn(index: 0, child: _notesSection()),
                  FadeSlideIn(index: 1, child: _moneyCard()),
                  FadeSlideIn(index: 2, child: _tasksCard()),
                  FadeSlideIn(index: 3, child: _habitsCard()),
                ],
              ),
            ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  final Note note;
  final VoidCallback onTap;

  const _NoteCard({required this.note, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = kNoteColors[note.colorIndex % kNoteColors.length];

    return Material(
      color: color.withValues(alpha: 0.22),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: 150,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      note.title.isEmpty ? 'Note' : note.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  if (note.pinned) const Icon(Icons.push_pin, size: 14),
                ],
              ),
              const SizedBox(height: 4),
              Expanded(
                child: Text(
                  note.body,
                  maxLines: 3,
                  overflow: TextOverflow.fade,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteEmpty extends StatelessWidget {
  final VoidCallback onTap;

  const _NoteEmpty({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Material(
      color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: const Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.edit_note),
              SizedBox(width: 8),
              Text('Jot something down'),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onHeaderTap;
  final List<Widget> children;

  const _SectionCard({
    required this.icon,
    required this.title,
    required this.onHeaderTap,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: onHeaderTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 6),
              child: Row(
                children: [
                  Icon(icon, size: 20),
                  const SizedBox(width: 8),
                  Text(title, style: Theme.of(context).textTheme.titleSmall),
                  const Spacer(),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: children,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label;
  final double value;

  const _Stat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelMedium),
        const SizedBox(height: 2),
        AnimatedNumber(
          value: value,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
      ],
    );
  }
}
