import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/theme.dart';
import 'widgets/common.dart';

/// Pagina per offrire un caffe' all'autore. Finche' e' vuota il pulsante non
/// si vede.
const donationUrl = '';

/// Chi ha fatto l'app e di chi sono dati, prezzi e immagini.
class CreditsPage extends StatelessWidget {
  const CreditsPage({super.key, this.donation = donationUrl});

  final String donation;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Crediti')),
    body: ListView(
      padding: EdgeInsets.only(bottom: bottomSpace(context)),
      children: [
        const _Link(
          icon: Icons.code,
          title: 'Sviluppata da Malupp',
          subtitle: 'Il codice è pubblico su GitHub',
          url: 'https://github.com/Malupp/CardWatch',
        ),
        const _Link(
          icon: Icons.style_outlined,
          title: 'Scryfall',
          subtitle: 'Dati e immagini delle carte Magic',
          url: 'https://scryfall.com',
        ),
        const _Link(
          icon: Icons.euro,
          title: 'Cardmarket',
          subtitle: 'Listino pubblico dei prezzi',
          url: 'https://www.cardmarket.com',
        ),
        ListTile(
          leading: const Icon(Icons.description_outlined),
          title: const Text('Licenze'),
          subtitle: const Text('Font e librerie usate dall\'app'),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'CardWatch',
          ),
        ),
        if (donation.isNotEmpty) ...[
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 24, 20, 12),
            child: Text(
              'CardWatch è gratuita e lo resta. Se ti è utile puoi offrirmi '
              'un caffè: è una donazione libera e non sblocca nulla.',
              style: AppText.small,
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: FilledButton.icon(
              onPressed: () => _open(context, donation),
              icon: const Icon(Icons.local_cafe_outlined),
              label: const Text('Offrimi un caffè con PayPal'),
            ),
          ),
        ],
        const Padding(
          padding: EdgeInsets.all(20),
          // Testo chiesto dalla Fan Content Policy di Wizards.
          child: Text(
            'CardWatch non è prodotta né approvata da Scryfall o '
            'Cardmarket.\n\n'
            'CardWatch is unofficial Fan Content permitted under the Fan '
            'Content Policy. Not approved/endorsed by Wizards. Portions of '
            'the materials used are property of Wizards of the Coast. '
            '©Wizards of the Coast LLC.',
            style: AppText.small,
          ),
        ),
      ],
    ),
  );
}

class _Link extends StatelessWidget {
  const _Link({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.url,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String url;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: Icon(icon),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: const Icon(Icons.open_in_new, size: 18),
    onTap: () => _open(context, url),
  );
}

/// Apre [url] nel browser o nella sua app.
Future<void> _open(BuildContext context, String url) async {
  var opened = false;
  try {
    opened = await launchUrl(
      Uri.parse(url),
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException catch (error) {
    debugPrint('Pagina non aperta: $error');
  }
  if (!opened && context.mounted) {
    showMessage(context, 'Non riesco ad aprire il browser');
  }
}
