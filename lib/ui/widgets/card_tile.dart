import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/printing.dart';
import 'card_image.dart';

/// Riga con miniatura, nome, set e un dettaglio opzionale.
class CardTile extends StatelessWidget {
  const CardTile({
    super.key,
    required this.printing,
    this.title,
    this.detail,
    this.highlightDetail = false,
    this.smallImage = false,
    this.heroTag,
    this.trailing,
    this.onTap,
  });

  final Printing printing;
  final String? title;
  final String? detail;
  final bool highlightDetail;
  final bool smallImage;

  /// Anima l'immagine verso la stessa carta della pagina successiva.
  final String? heroTag;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final number = printing.collectorNumber;
    final image = CardImage(printing, small: smallImage);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.divider)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 56,
              child: switch (heroTag) {
                null => image,
                final tag => Hero(tag: tag, child: image),
              },
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title ?? printing.name, style: AppText.strong),
                  Text(
                    number == null
                        ? printing.setName
                        : '${printing.setName}, $number',
                    style: AppText.small,
                  ),
                  if (detail case final detail?)
                    Text(
                      detail,
                      style: AppText.small.copyWith(
                        color: highlightDetail ? AppColors.accent : null,
                      ),
                    ),
                ],
              ),
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 12),
              trailing,
            ],
          ],
        ),
      ),
    );
  }
}
