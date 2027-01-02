import 'package:material_ui/material_ui.dart';
import 'package:reelcount/screens/settings_screen.dart';
import 'package:reelcount/screens/stats_screen.dart';
import 'package:reelcount/screens/today_screen.dart';
import 'package:reelcount/services/reelcount_gateway.dart';
import 'package:reelcount/theme/app_theme.dart';

/// Bottom tab shell. All tabs stay alive, and each tab refreshes when it
/// becomes the visible tab.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.gateway});

  final ReelCountGateway gateway;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;

  static const List<({IconData icon, String title})> _tabs = [
    (icon: Icons.calendar_today, title: 'Today'),
    (icon: Icons.bar_chart, title: 'Stats'),
    (icon: Icons.settings, title: 'Settings'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_tabs[_index].title)),
      body: IndexedStack(
        index: _index,
        children: [
          TodayScreen(gateway: widget.gateway, isActive: _index == 0),
          StatsScreen(gateway: widget.gateway, isActive: _index == 1),
          SettingsScreen(gateway: widget.gateway, isActive: _index == 2),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        backgroundColor: AppColors.card,
        indicatorColor: AppColors.successSoft,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          for (final tab in _tabs)
            NavigationDestination(
              icon: Icon(tab.icon),
              selectedIcon: Icon(tab.icon, color: AppColors.accent),
              label: tab.title,
            ),
        ],
      ),
    );
  }
}
