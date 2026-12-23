import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../app/app_updater.dart';
import 'binders_page.dart';
import 'search_page.dart';
import 'update_dialog.dart';
import 'wishlists_page.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkUpdate());
  }

  Future<void> _checkUpdate() async {
    try {
      final release = await context.read<AppUpdater>().check(daily: true);
      if (release != null && mounted) await showUpdateDialog(context, release);
    } catch (error) {
      // Si riprova al prossimo avvio.
      debugPrint('Aggiornamenti non controllati: $error');
    }
  }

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
