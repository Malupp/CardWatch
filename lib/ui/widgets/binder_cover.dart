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
      BinderCover.red => (
        cover: const Color(0xFF9E2B2B),
        spine: const Color(0xFF6E1C1C),
        ink: AppColors.text,
      ),
      BinderCover.orange => (
        cover: const Color(0xFFB8561B),
        spine: const Color(0xFF853B10),
        ink: AppColors.text,
      ),
      BinderCover.green => (
        cover: const Color(0xFF2F6B3F),
        spine: const Color(0xFF1F4A2B),
        ink: AppColors.text,
      ),
      BinderCover.teal => (
        cover: const Color(0xFF1F6A70),
        spine: const Color(0xFF14494D),
        ink: AppColors.text,
      ),
      BinderCover.blue => (
        cover: const Color(0xFF2A4F8F),
        spine: const Color(0xFF1B3563),
        ink: AppColors.text,
      ),
      BinderCover.purple => (
        cover: const Color(0xFF5E3A87),
        spine: const Color(0xFF41275F),
        ink: AppColors.text,
      ),
      BinderCover.pink => (
        cover: const Color(0xFFA84472),
        spine: const Color(0xFF772E50),
        ink: AppColors.text,
      ),
      BinderCover.brown => (
        cover: const Color(0xFF6B4A32),
        spine: const Color(0xFF4A3221),
        ink: AppColors.text,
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
