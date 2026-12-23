import 'package:material_ui/material_ui.dart';

const green = Color(0xFF16261F), greenUp = Color(0xFF21382E), greenLine = Color(0xFF3B5548);
const glaze = Color(0xFF1D2F63), gilt = Color(0xFFE2BD72), milk = Color(0xFFFFF6E6), milkDim = Color(0xFFCFD3C4);
const display = 'Chonburi';

final appTheme = ThemeData(
  brightness: Brightness.dark,
  fontFamily: 'Figtree',
  scaffoldBackgroundColor: green,
  colorScheme: const ColorScheme.dark(primary: gilt, onPrimary: green, surface: green, onSurface: milk),
  textTheme: const TextTheme(
    displayLarge: TextStyle(fontFamily: display, fontSize: 68, height: .98, color: milk),
    headlineMedium: TextStyle(fontFamily: display, fontSize: 32, height: 1.1, color: milk),
    titleMedium: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: milk),
    bodyLarge: TextStyle(fontSize: 18, height: 1.4, color: milk),
    bodyMedium: TextStyle(fontSize: 16, height: 1.4, color: milk),
  ),
);

const textShade = [Shadow(blurRadius: 14, color: Color(0xCC000000)), Shadow(blurRadius: 3, color: Color(0x99000000))];

/// The one main action on a screen: cobalt glaze with a gilt rim, like the cup.
class GlazeButton extends StatelessWidget {
  const GlazeButton(this.label, {super.key, required this.onTap, this.big = false, this.leading});
  final String label;
  final VoidCallback? onTap;
  final bool big;
  final Widget? leading;
  @override
  Widget build(BuildContext context) => Opacity(
    opacity: onTap == null ? .55 : 1,
    child: DecoratedBox(
      decoration: const ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: gilt, width: 2)),
        gradient: RadialGradient(center: Alignment(-.5, -1.3), radius: 3.2, colors: [Color(0xFF4663B5), glaze, Color(0xFF121D40)], stops: [0, .5, 1]),
        shadows: [BoxShadow(color: Color(0x73000000), blurRadius: 22, offset: Offset(0, 9))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: big ? 64 : 54, minWidth: big ? 200 : 0),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: big ? 40 : 24, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 10)],
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: big ? 22 : 18, fontWeight: FontWeight.w700, color: milk),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A quiet action.
class PlainButton extends StatelessWidget {
  const PlainButton(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onTap,
    style: TextButton.styleFrom(
      foregroundColor: milk,
      disabledForegroundColor: milkDim,
      minimumSize: const Size(48, 52),
      padding: const EdgeInsets.symmetric(horizontal: 18),
      textStyle: const TextStyle(fontFamily: 'Figtree', fontSize: 18, fontWeight: FontWeight.w600, decoration: TextDecoration.underline, decorationColor: gilt),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

/// A gilt coin stamped with a cup, drawn so it stays sharp at any size.
class Coin extends StatelessWidget {
  const Coin({super.key, this.size = 24});
  final double size;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(size), painter: _CoinPainter()),
  );
}

class _CoinPainter extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final r = s.width / 2, o = Offset(r, r);
    c.drawCircle(
      o,
      r,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFBE3A6), Color(0xFFD59B3A), Color(0xFF9A6418)],
        ).createShader(Offset.zero & s),
    );
    c.drawCircle(o, r * .78, Paint()..color = const Color(0xFFE9BA5C));
    c.drawCircle(
      o,
      r * .78,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .09
        ..color = const Color(0xFFA36F20),
    );
    final p = Paint()..color = const Color(0xFF6E4510);
    c.drawPath(
      Path()
        ..moveTo(r * .56, r * .72)
        ..lineTo(r * 1.3, r * .72)
        ..quadraticBezierTo(r * 1.26, r * 1.34, r * .93, r * 1.36)
        ..quadraticBezierTo(r * .6, r * 1.34, r * .56, r * .72),
      p,
    );
    c.drawArc(
      Rect.fromCircle(center: Offset(r * 1.3, r * .95), radius: r * .17),
      -1.4,
      3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * .1
        ..color = p.color,
    );
  }

  @override
  bool shouldRepaint(_CoinPainter o) => false;
}
