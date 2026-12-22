import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../photos.dart';
import '../ui.dart';

/// The deep teal behind the welcome and sign-in pages.
const authTeal = Color(0xFF073A40);

/// Dark teal for words and the chosen segment on the frosted card.
const authInk = Color(0xFF0B3C42);

/// The welcome pages' backdrop: deep teal with soft sweeps of light, like silk.
class SilkBackdrop extends StatelessWidget {
  const SilkBackdrop({super.key});

  @override
  Widget build(BuildContext context) => const DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF13605F), Color(0xFF0B4B50), authTeal]),
    ),
    child: CustomPaint(painter: _Silk(), size: Size.infinite),
  );
}

class _Silk extends CustomPainter {
  const _Silk();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    // Folds are laid out by the width, so they sit in the top of any phone however tall.
    void sweep(List<double> p, double width, Color colour, double blur) {
      final path = Path()
        ..moveTo(p[0] * w, p[1] * w)
        ..cubicTo(p[2] * w, p[3] * w, p[4] * w, p[5] * w, p[6] * w, p[7] * w);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = width * w
          ..color = colour
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur),
      );
    }

    canvas.drawCircle(
      Offset(w * .82, w * .22),
      w * .55,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: .10), Colors.white.withValues(alpha: 0)])
            .createShader(Rect.fromCircle(center: Offset(w * .82, w * .22), radius: w * .55)),
    );
    sweep([-.2, .62, .35, .18, .7, .86, 1.25, .38], .2, const Color(0x1CFFFFFF), 34);
    sweep([-.2, .98, .4, .66, .62, 1.18, 1.2, .76], .16, const Color(0x24000000), 30);
    sweep([-.1, 1.28, .3, .98, .78, 1.42, 1.2, 1.04], .12, const Color(0x16FFFFFF), 26);
    sweep([-.1, .66, .38, .26, .68, .9, 1.15, .45], .006, const Color(0x1FFFFFFF), 3);
  }

  @override
  bool shouldRepaint(_Silk oldDelegate) => false;
}

/// The frosted cream card the welcome and sign-in pages put their actions on.
BoxDecoration authCard() => BoxDecoration(
  borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
  gradient: const LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFFDCE8E7), Color(0xFFF2F3EF), Color(0xFFF7F4EC), Color(0xFFEBEEEA)],
    stops: [0, .4, .72, 1],
  ),
  border: Border.all(color: const Color(0xB3FFFFFF), width: 1.2),
  boxShadow: const [BoxShadow(color: Color(0x47000000), blurRadius: 26, offset: Offset(0, -4))],
);

/// A short gold brush stroke, thin at the ends, under a headline.
class GoldStroke extends StatelessWidget {
  const GoldStroke({super.key, this.width = 140});
  final double width;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(width, 10), painter: const _Stroke());
}

class _Stroke extends CustomPainter {
  const _Stroke();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, h)
      ..quadraticBezierTo(w * .4, -h * .15, w, h * .1)
      ..quadraticBezierTo(w * .45, h * .75, 0, h);
    canvas.drawPath(
      path,
      Paint()..shader = const LinearGradient(colors: [Color(0xFFB98A36), Color(0xFFF2CF84), Color(0x99E3AE45)]).createShader(Offset.zero & size),
    );
  }

  @override
  bool shouldRepaint(_Stroke oldDelegate) => false;
}

/// A white shirt folded on a stack of teal towels, for the sign-in header.
class ShirtOnTowels extends StatelessWidget {
  const ShirtOnTowels({super.key, required this.size});
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size * .86,
    child: Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned(
          left: 0,
          bottom: -size * .04,
          child: Photo(Photos.towels, size: size),
        ),
        Positioned(
          left: size * .1,
          top: -size * .02,
          child: Photo(Photos.garment('white-shirt'), size: size * .78),
        ),
      ],
    ),
  );
}

/// The three steps of "How it works": scan, book, track.
class HowItWorks extends StatelessWidget {
  const HowItWorks({super.key});

  @override
  Widget build(BuildContext context) {
    Widget step(Widget picture, String label) => Expanded(
      child: Column(
        children: [
          SizedBox(height: 62, child: Center(child: picture)),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, height: 1.25, color: ink, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
    const divider = SizedBox(height: 70, child: VerticalDivider(width: 1, color: Color(0xFFDCD8CE)));
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        step(
          CustomPaint(
            painter: const _ScanCorners(),
            child: SizedBox.square(dimension: 58, child: Center(child: Photo(Photos.garment('navy-tshirt'), size: 42))),
          ),
          'Scan your\nclothes',
        ),
        divider,
        step(
          SizedBox.square(
            dimension: 60,
            child: Stack(
              children: [
                const Center(child: ArtImage(Art.calendar, size: 48)),
                Positioned(
                  right: 2,
                  bottom: 4,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(colors: [Color(0xFFF2CF84), Color(0xFFD29C3E)]),
                    ),
                    child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
          'Book or\nschedule',
        ),
        divider,
        step(Photo(Photos.van, size: 66), 'Track to\nyour door'),
      ],
    );
  }
}

/// Gold scanner corners around the scanning step's shirt.
class _ScanCorners extends CustomPainter {
  const _ScanCorners();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFD29C3E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    const arm = 12.0, r = 4.0;
    final w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1.0, 1.0), (w, 0.0, -1.0, 1.0), (0.0, h, 1.0, -1.0), (w, h, -1.0, -1.0)]) {
      final path = Path()
        ..moveTo(x, y + dy * arm)
        ..lineTo(x, y + dy * r)
        ..arcToPoint(Offset(x + dx * r, y), radius: const Radius.circular(r), clockwise: dx * dy > 0)
        ..lineTo(x + dx * arm, y);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_ScanCorners oldDelegate) => false;
}
