import 'dart:typed_data';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/printing.dart';
import 'common.dart';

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

/// Immagine dal telefono o dalla rete, `null` se non si riesce ad averla.
Future<Uint8List?> loadCardImage(String url) async {
  try {
    return await (await _cardImageCache.getSingleFile(url)).readAsBytes();
  } catch (error) {
    debugPrint('Immagine non disponibile: $error');
    return null;
  }
}

/// Le carte vere hanno angoli di circa 3 mm su 63 di larghezza.
double cardCornerRadius(double width) => width * 3 / 63;

class CardImage extends StatelessWidget {
  const CardImage(this.printing, {super.key, this.small = false});

  final Printing printing;

  /// Versione leggera, per le miniature degli elenchi.
  final bool small;

  /// Larghezza in punti a cui decodificare le carte nelle tasche: a grandezza
  /// piena, sedici per pagina rallentano lo sfogliare.
  static const _pocketPixels = 320;

  @override
  Widget build(BuildContext context) {
    final url = small ? printing.smallImageUrl : printing.imageUrl;
    final fallback = _NameOnly(printing.name);
    // Il nome della carta e' gia' letto da chi la contiene.
    return ExcludeSemantics(
      child: AspectRatio(
        aspectRatio: cardAspectRatio,
        child: LayoutBuilder(
          builder: (context, box) => ClipRRect(
            borderRadius: BorderRadius.circular(cardCornerRadius(box.maxWidth)),
            child: url == null
                ? fallback
                : CachedNetworkImage(
                    // Cambiando carta non deve restare la figura di prima.
                    key: ValueKey(url),
                    imageUrl: url,
                    fadeInDuration: const Duration(milliseconds: 120),
                    fadeOutDuration: Duration.zero,
                    cacheManager: _cardImageCache,
                    // Riempie la sagoma: nessun filo scuro ai lati.
                    fit: BoxFit.cover,
                    // Due misure soltanto, o ingrandendosi si ricaricherebbe.
                    memCacheWidth:
                        !small &&
                            box.maxWidth *
                                    MediaQuery.devicePixelRatioOf(context) <=
                                _pocketPixels
                        ? _pocketPixels
                        : null,
                    placeholder: (_, _) => fallback,
                    errorWidget: (_, _, _) => fallback,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Contorno di selezione che segue gli angoli della carta senza coprirla.
class CardOutline extends StatelessWidget {
  const CardOutline({super.key, required this.visible, required this.child});

  static const width = 3.0;

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => Stack(
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: [
        child,
        Positioned.fill(
          left: -width,
          top: -width,
          right: -width,
          bottom: -width,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: visible ? 1 : 0,
              duration: motion(context, 180),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.accent, width: width),
                  borderRadius: BorderRadius.circular(
                    cardCornerRadius(box.maxWidth) + width,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ),
  );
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
