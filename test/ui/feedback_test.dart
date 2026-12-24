import 'package:card_watch/ui/feedback_page.dart';
import 'package:flutter/widgets.dart' show EditableText;
import 'package:flutter_test/flutter_test.dart';

import 'app_harness.dart';

void main() {
  test('prepara la segnalazione per GitHub', () {
    final issue = FeedbackIssue(
      kind: FeedbackKind.idea,
      text: '  ${'è' * 90} & altro?\nseconda riga  ',
      version: '2.0.1',
      system: 'android 16',
    );
    expect(issue.title, '[Idea] ${'è' * 70}…');
    expect(issue.uri.path, '/Malupp/CardWatch/issues/new');
    expect(issue.uri.queryParameters['title'], issue.title);
    expect(
      issue.uri.queryParameters['body'],
      '${'è' * 90} & altro?\nseconda riga\n\n---\nCardWatch 2.0.1\nandroid 16',
    );
  });

  testWidgets('si invia solo dopo aver scritto', (tester) async {
    final app = await AppHarness.create(tester);
    await app.start();
    await app.tap(find.byTooltip('Impostazioni'));
    await tester.ensureVisible(find.text('Segnalazioni e idee'));
    await app.tap(find.text('Segnalazioni e idee'));
    await app.tap(find.text('Copia il testo'));
    expect(find.text('Testo copiato'), findsNothing);
    await tester.enterText(find.byType(EditableText), 'Non si apre');
    await app.settle();
    await app.tap(find.text('Copia il testo'));
    expect(find.text('Testo copiato'), findsOneWidget);
    await app.close();
  });
}
