import 'package:material_ui/material_ui.dart';

import '../ui.dart';
import 'sign_in.dart';

/// The first page for someone who isn't signed in: what eLaundry Sewa does, and the way in.
class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  static const _services = [
    (Icons.local_laundry_service_rounded, 'Wash & fold'),
    (Icons.dry_cleaning_rounded, 'Dry clean'),
    (Icons.iron_rounded, 'Iron'),
    (Icons.snowshoeing_rounded, 'Shoe care'),
  ];

  static const _steps = [
    (Icons.center_focus_strong_rounded, 'Scan your\nclothes'),
    (Icons.schedule_rounded, 'Book now or\nschedule'),
    (Icons.local_shipping_outlined, 'Track it to\nyour door'),
  ];

  void _open(BuildContext context, {bool register = false, bool servicer = false}) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => SignInScreen(register: register, servicer: servicer)));

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return Scaffold(
      backgroundColor: midnight,
      body: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF1A2E52), midnight]),
            ),
            padding: EdgeInsets.fromLTRB(24, top + 16, 24, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Image.asset('assets/logo-on-dark.png', height: 24, semanticLabel: 'eLaundry Sewa'),
              const SizedBox(height: 20),
              const Center(child: _Hero()),
              const SizedBox(height: 22),
              const Text(
                'Your laundry,\npicked up from your door',
                style: TextStyle(color: ivory, fontSize: 28, height: 1.15, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              const Text(
                'Choose a laundry near you, scan your clothes and we bring them back fresh.',
                style: TextStyle(color: Color(0xCCF8F4EC), fontSize: 15, height: 1.35),
              ),
              const SizedBox(height: 16),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (icon, label) in _services)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .07),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: champagne.withValues(alpha: .45)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(icon, size: 16, color: champagne),
                      const SizedBox(width: 6),
                      Text(label, style: const TextStyle(color: ivory, fontWeight: FontWeight.w600, fontSize: 13)),
                    ]),
                  ),
              ]),
            ]),
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: Container(
            decoration: const BoxDecoration(color: Colors.white, borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
            padding: EdgeInsets.fromLTRB(24, 22, 24, MediaQuery.paddingOf(context).bottom + 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('How it works', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ink)),
              const SizedBox(height: 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, (icon, title)) in _steps.indexed)
                  Expanded(
                    child: Column(children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(color: ivory, borderRadius: BorderRadius.circular(14)),
                        child: Icon(icon, color: deepGold),
                      ),
                      const SizedBox(height: 8),
                      Text('${i + 1}. $title', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, height: 1.25, color: ink)),
                    ]),
                  ),
              ]),
              const SizedBox(height: 20),
              const Spacer(),
              FilledButton(onPressed: () => _open(context, register: true), child: const Text('Get started')),
              const SizedBox(height: 10),
              OutlinedButton(onPressed: () => _open(context), child: const Text('I have an account')),
              const SizedBox(height: 6),
              TextButton(
                onPressed: () => _open(context, register: true, servicer: true),
                child: const Text('Run a laundry? Join as a partner'),
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}

/// The mark in a soft gold ring, with service icons around it.
class _Hero extends StatelessWidget {
  const _Hero();

  @override
  Widget build(BuildContext context) {
    Widget bubble(IconData icon, double x, double y) => Positioned(
          left: x,
          top: y,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: ivory, shape: BoxShape.circle, boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .25), blurRadius: 12, offset: const Offset(0, 4))]),
            child: Icon(icon, color: midnight, size: 22),
          ),
        );
    return SizedBox(
      width: 216,
      height: 164,
      child: Stack(alignment: Alignment.center, children: [
        Container(
          width: 140,
          height: 140,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(colors: [champagne.withValues(alpha: .28), champagne.withValues(alpha: 0)]),
            border: Border.all(color: champagne.withValues(alpha: .5), width: 1.2),
          ),
        ),
        const BrandMark(size: 92, onDark: true),
        bubble(Icons.dry_cleaning_rounded, 10, 10),
        bubble(Icons.local_laundry_service_rounded, 164, 2),
        bubble(Icons.iron_rounded, 0, 110),
        bubble(Icons.checkroom_rounded, 170, 114),
      ]),
    );
  }
}
