import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/printing.dart';

/// Rapporto larghezza/altezza di una carta (63 x 88 mm).
const cardAspectRatio = 63 / 88;

/// Le immagini restano sul telefono: la raccolta si consulta anche offline.
final _cardImageCache = CacheManager(
  Config(
    'cardImages',
    stalePeriod: const Duration(days: 365),
    maxNrOfCacheObjects: 5000,
  ),
);

class CardImage extends StatelessWidget {
  const CardImage(this.printing, {super.key});

  final Printing printing;

  @override
  Widget build(BuildContext context) {
    final url = printing.imageUrl;
    final fallback = _NameOnly(printing.name);
    // Il nome della carta e' gia' letto da chi la contiene.
    return ExcludeSemantics(
      child: AspectRatio(
      aspectRatio: cardAspectRatio,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: url == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: url,
                cacheManager: _cardImageCache,
                fit: BoxFit.contain,
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fallback,
              ),
      ),
      ),
    );
  }
}

class _NameOnly extends StatelessWidget {
  const _NameOnly(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Container(
    color: AppColors.surface,
    padding: const EdgeInsets.all(5),
    alignment: Alignment.topLeft,
    child: Text(
      name,
      overflow: TextOverflow.fade,
      style: const TextStyle(
        fontFamily: 'BarlowCondensed',
        fontWeight: FontWeight.w600,
        fontSize: 13,
        height: 1.15,
        color: AppColors.text,
      ),
    ),
  );
}
