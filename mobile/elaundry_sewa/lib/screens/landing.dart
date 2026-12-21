import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../ui.dart';
import 'sign_in.dart';

/// The first page for someone who isn't signed in: what eLaundry Sewa does, and the way in.
class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  static const _services = [
    (Icons.local_laundry_service_outlined, 'Wash & fold'),
    (Icons.dry_cleaning_outlined, 'Dry clean'),
    (Icons.iron_outlined, 'Ironing'),
    (Icons.snowshoeing_outlined, 'Shoe care'),
  ];

  static const _steps = [(Art.tshirt, 'Scan your\nclothes'), (Art.calendar, 'Book now or\nschedule'), (Art.truck, 'Track it to\nyour door')];

  void _open(BuildContext context, {bool register = false, bool servicer = false}) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SignInScreen(register: register, servicer: servicer),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: midnight,
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A2E52), midnight]),
              ),
              padding: EdgeInsets.fromLTRB(24, top + 16, 24, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Image.asset('assets/logo-on-dark.png', height: 24, semanticLabel: 'eLaundry Sewa'),
                  const SizedBox(height: 20),
                  const Center(child: _Hero()),
                  const SizedBox(height: 26),
                  const Text(
                    'Your laundry,\npicked up from your door',
                    style: TextStyle(color: ivory, fontSize: 30, height: 1.15, fontWeight: FontWeight.w800, letterSpacing: -.8),
                  ),
                  const SizedBox(height: 10),
                  const Text('Choose a laundry near you, scan your clothes and we bring them back fresh.', style: TextStyle(color: Color(0xBFF8F4EC), fontSize: 15, height: 1.45)),
                  const SizedBox(height: 16),
                  Text(
                    [for (final (_, label) in _services) label].join('  ·  '),
                    style: const TextStyle(color: champagne, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          SliverFillRemaining(
            hasScrollBody: false,
            child: Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: EdgeInsets.fromLTRB(24, 22, 24, MediaQuery.paddingOf(context).bottom + 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'HOW IT WORKS',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 1.4, color: deepGold),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final (icon, title) in _steps)
                        Expanded(
                          child: Column(
                            children: [
                              Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
                                alignment: Alignment.center,
                                child: ArtImage(icon, size: 32),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                title,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, height: 1.3, color: ink),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  const Spacer(),
                  FilledButton(onPressed: () => _open(context, register: true), child: const Text('Get started')),
                  const SizedBox(height: 10),
                  OutlinedButton(onPressed: () => _open(context), child: const Text('I have an account')),
                  const SizedBox(height: 6),
                  TextButton(onPressed: () => _open(context, register: true, servicer: true), child: const Text('Run a laundry? Join as a partner')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The mark inside thin gold rings that fade outwards, easing in when the page opens.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: 0, end: 1),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutCubic,
    builder: (context, t, _) => SizedBox(
      width: 220,
      height: 176,
      child: Stack(
        alignment: Alignment.center,
        children: [
          for (final (size, alpha) in [(216.0, .12), (168.0, .22), (122.0, .4)])
            Transform.scale(
              scale: .85 + .15 * t,
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: champagne.withValues(alpha: alpha * t), width: 1),
                ),
              ),
            ),
          Container(
            width: 122,
            height: 122,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: RadialGradient(
                colors: [
                  champagne.withValues(alpha: .18 * t),
                  champagne.withValues(alpha: 0),
                ],
              ),
            ),
          ),
          Opacity(opacity: t, child: const BrandMark(size: 84, onDark: true)),
          // 3D clothes drift in around the mark.
          for (final (art, x, y, size) in const [(Art.tshirt, 0.0, 6.0, 50.0), (Art.bubbles, 174.0, 0.0, 44.0), (Art.basket, 2.0, 112.0, 58.0), (Art.sparkles, 180.0, 122.0, 36.0)])
            Positioned(
              left: x,
              top: y + 12 * (1 - t),
              child: Opacity(
                opacity: t,
                child: ArtImage(art, size: size),
              ),
            ),
        ],
      ),
    ),
  );
}
