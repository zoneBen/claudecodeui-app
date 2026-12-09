import 'package:material_ui/material_ui.dart';

class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 44});

  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(
            color: scheme.primary.withValues(alpha: 0.28),
            blurRadius: size * 0.45,
            offset: Offset(0, size * 0.16),
          ),
        ],
      ),
      child: Center(
        child: Text(
          '>_',
          style: TextStyle(
            color: scheme.onPrimary,
            fontFamily: 'monospace',
            fontWeight: FontWeight.w800,
            fontSize: size * 0.34,
            letterSpacing: -1.5,
            height: 1,
          ),
        ),
      ),
    );
  }
}
