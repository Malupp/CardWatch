import 'package:card_watch/app/theme.dart';
import 'package:card_watch/ui/credits_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'app_harness.dart';

void main() {
  testWidgets('i crediti si aprono dalle impostazioni', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start();
    await app.tap(find.byTooltip('Impostazioni'));
    await tester.scrollUntilVisible(
      find.text('Crediti'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await app.tap(find.text('Crediti'));
    expect(find.text('Scryfall'), findsOneWidget);
    expect(find.textContaining('unofficial Fan Content'), findsOneWidget);
    await app.close();
  });

  testWidgets('il caffe compare solo con un indirizzo', (tester) async {
    Future<void> show(String donation) => tester.pumpWidget(
      MaterialApp(theme: buildTheme(), home: CreditsPage(donation: donation)),
    );
    await show('');
    expect(find.textContaining('caffè'), findsNothing);
    await show('https://paypal.me/esempio');
    expect(find.text('Offrimi un caffè con PayPal'), findsOneWidget);
  });
}
