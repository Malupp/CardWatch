import 'package:material_ui/material_ui.dart';

import 'binders_page.dart';
import 'search_page.dart';
import 'tracking_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      bottom: false,
      child: IndexedStack(
        index: _tab,
        children: const [BindersPage(), TrackingPage(), SearchView()],
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: _tab,
      onDestinationSelected: (tab) => setState(() => _tab = tab),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.menu_book_outlined),
          label: 'Raccoglitori',
        ),
        NavigationDestination(
          icon: Icon(Icons.trending_down),
          label: 'Tracking',
        ),
        NavigationDestination(icon: Icon(Icons.search), label: 'Cerca'),
      ],
    ),
  );
}
