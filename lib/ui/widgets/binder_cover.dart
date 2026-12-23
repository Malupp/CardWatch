import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../domain/binder.dart';

({Color cover, Color spine, Color ink}) coverColors(BinderCover cover) =>
    switch (cover) {
      BinderCover.black => (
        cover: const Color(0xFF2B2B2B),
        spine: const Color(0xFF444444),
        ink: AppColors.accent,
      ),
      BinderCover.yellow => (
        cover: AppColors.accent,
        spine: const Color(0xFFC9971B),
        ink: AppColors.ground,
      ),
      BinderCover.white => (
        cover: const Color(0xFFECECEC),
        spine: const Color(0xFFB9B9B9),
        ink: AppColors.ground,
      ),
    };

/// Disegno della copertina, con dorso a sinistra e iniziale del nome.
class BinderCoverView extends StatelessWidget {
  const BinderCoverView({super.key, required this.cover, this.name = ''});

  final BinderCover cover;
  final String name;

  @override
  Widget build(BuildContext context) {
    final colors = coverColors(cover);
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: const BorderRadius.horizontal(
          left: Radius.circular(5),
          right: Radius.circular(14),
        ),
        child: ColoredBox(
          color: colors.cover,
          child: LayoutBuilder(
            builder: (context, box) => Row(
              children: [
                Container(width: box.maxWidth * 0.12, color: colors.spine),
                Expanded(
                  child: Center(
                    child: Text(
                      name.isEmpty ? '' : name.characters.first.toUpperCase(),
                      style: AppText.display.copyWith(
                        fontSize: box.maxWidth * 0.5,
                        color: colors.ink,
                      ),
                    ),
                  ),
                ),
                Container(width: box.maxWidth * 0.04, color: AppColors.ground),
                SizedBox(width: box.maxWidth * 0.1),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
