import 'package:flutter/material.dart';

import 'habits_page.dart';
import 'money_page.dart';
import 'tasks_page.dart';
import 'today_page.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const StrideApp());
}

class StrideApp extends StatelessWidget {
  const StrideApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stride',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const HomeShell(),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell>
    with SingleTickerProviderStateMixin {
  int _currentIndex = 0;
  int _todayVersion = 0;
  late final AnimationController _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _fade = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      value: 1,
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.02),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fade, curve: Curves.easeOutCubic));
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  void _goToTab(int index) {
    if (index != _currentIndex) {
      _fade.forward(from: 0);
    }
    setState(() {
      _currentIndex = index;
      if (index == 0) {
        _todayVersion++;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: IndexedStack(
            index: _currentIndex,
            children: [
              TodayPage(key: ValueKey(_todayVersion), onOpenTab: _goToTab),
              const MoneyPage(),
              const TasksPage(),
              const HabitsPage(),
            ],
          ),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: _goToTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.today), label: 'Today'),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet),
            label: 'Money',
          ),
          NavigationDestination(
            icon: Icon(Icons.check_circle_outline),
            label: 'Tasks',
          ),
          NavigationDestination(
            icon: Icon(Icons.local_fire_department),
            label: 'Habits',
          ),
        ],
      ),
    );
  }
}
