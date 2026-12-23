import 'package:material_ui/material_ui.dart';

import 'binders_page.dart';
import 'search_page.dart';
import 'wishlists_page.dart';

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
        children: const [BindersPage(), WishlistsPage(), SearchView()],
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
          icon: Icon(Icons.bookmark_border),
          label: 'Wishlist',
        ),
        NavigationDestination(icon: Icon(Icons.search), label: 'Cerca'),
      ],
    ),
  );
}
