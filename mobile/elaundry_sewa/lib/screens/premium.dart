import 'package:material_ui/material_ui.dart';

import '../art.dart';
import '../state.dart';
import '../ui.dart';

/// What Premium gives. Only list what the app and server really do.
/// Add a line here when a new Premium benefit is built, for example free delivery or extra coins.
const premiumBenefits = [(Art.chart, 'Laundry reports', 'See what you spend on laundry, by month and by laundry, in Account.')];

const _gold = Color(0xFFE2B857);

/// Brushed gold, light to dark and back, for the members' card and gold buttons.
const _metal = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF6F5020), Color(0xFFC9A55C), Color(0xFFF2DC9C), Color(0xFFB98C3F), Color(0xFF7A5823)],
  stops: [0, .3, .5, .72, 1],
);

/// Premium membership: a gold members' card on a deep night background, then its benefits.
class PremiumScreen extends StatelessWidget {
  const PremiumScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final premium = session.account?.premium ?? false;
    return Scaffold(
      backgroundColor: const Color(0xFF070B16),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        leading: Padding(
          padding: const EdgeInsets.all(8),
          child: Material(
            color: Colors.white.withValues(alpha: .14),
            shape: const CircleBorder(),
            child: const BackButton(color: Colors.white),
          ),
        ),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -1.1),
            radius: 1.3,
            colors: [Color(0xFF2D4C93), Color(0xFF111B36), Color(0xFF070B16)],
            stops: [0, .45, 1],
          ),
        ),
        child: ListView(
          padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 64, 20, 32),
          children: [
            AspectRatio(aspectRatio: 1.6, child: _MembersCard(member: premium ? session.account!.name : null)),
            const SizedBox(height: 40),
            const _GoldLabel('BENEFITS'),
            const SizedBox(height: 20),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white.withValues(alpha: .12)),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white.withValues(alpha: .07), Colors.white.withValues(alpha: .02)],
                ),
              ),
              child: Column(
                children: [
                  for (final (i, (art, title, text)) in premiumBenefits.indexed) ...[
                    if (i > 0) Divider(height: 1, indent: 20, endIndent: 20, color: Colors.white.withValues(alpha: .1)),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 22, 16, 22),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 3),
                                      child: Icon(Icons.auto_awesome, color: _gold, size: 13),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(text, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 14, height: 1.4)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ArtImage(art, size: 72),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 32),
            _GoldLabel(premium ? 'YOUR MEMBERSHIP' : 'HOW TO JOIN'),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
              decoration: BoxDecoration(
                gradient: premium ? _metal : null,
                color: premium ? null : Colors.white.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(18),
                border: premium ? null : Border.all(color: _gold.withValues(alpha: .5)),
              ),
              child: Text(
                premium ? "You're a Premium member." : 'The eLaundry Sewa team turns on Premium for your account. Ask them when you next order.',
                textAlign: TextAlign.center,
                style: TextStyle(color: premium ? const Color(0xFF3A280A) : Colors.white, fontWeight: FontWeight.w700, fontSize: 15, height: 1.4),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A letter-spaced gold label between two thin lines.
class _GoldLabel extends StatelessWidget {
  const _GoldLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: Divider(color: Colors.white.withValues(alpha: .18))),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        child: Text(
          text,
          style: const TextStyle(color: _gold, letterSpacing: 5, fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ),
      Expanded(child: Divider(color: Colors.white.withValues(alpha: .18))),
    ],
  );
}

/// The brushed-gold members' card with the mark and PREMIUM pressed into it.
class _MembersCard extends StatelessWidget {
  const _MembersCard({this.member});

  /// The member's name, or null for someone who isn't a member yet.
  final String? member;

  @override
  Widget build(BuildContext context) {
    const engraved = Color(0xFF3E2B0C);
    const highlight = [Shadow(color: Color(0x80FFF3CF), offset: Offset(0, 1))];
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: _metal,
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 28, offset: Offset(0, 14))],
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: CustomPaint(painter: _BrushedLines()),
            ),
          ),
          Positioned.fill(
            child: Container(
              margin: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFF5E4418).withValues(alpha: .55), width: 1.2),
              ),
            ),
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CustomPaint(
                  size: Size.square(46),
                  painter: BrandMarkPainter(colour: engraved, gold: Color(0xFF6E4E1C)),
                ),
                const SizedBox(height: 6),
                const Text(
                  'eLaundry Sewa',
                  style: TextStyle(color: engraved, fontSize: 16, fontWeight: FontWeight.w600, shadows: highlight),
                ),
                const Text(
                  'PREMIUM',
                  style: TextStyle(color: engraved, fontSize: 38, fontWeight: FontWeight.w800, letterSpacing: 7, height: 1.1, shadows: highlight),
                ),
                const SizedBox(height: 4),
                Text(
                  member == null ? 'Members get more from every order' : 'Member: $member',
                  style: const TextStyle(color: Color(0xFF4A3510), fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Fine diagonal lines, like brushed metal.
class _BrushedLines extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: .07)
      ..strokeWidth = 1;
    for (var x = -size.height; x < size.width; x += 5) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
  }

  @override
  bool shouldRepaint(_BrushedLines old) => false;
}

class PremiumStrip extends StatelessWidget {
  const PremiumStrip({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final premium = session.account?.premium ?? false;
    return Pressable(
      onTap: onTap,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(colors: [Color(0xFF0F4E55), navy, Color(0xFF070B16)], begin: Alignment.topLeft, end: Alignment.bottomRight),
          border: Border.all(color: _gold.withValues(alpha: .5)),
        ),
        child: Stack(
          children: [
            const Positioned(right: -20, top: -24, child: Opacity(opacity: .08, child: BrandMark(size: 120, onDark: true))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
              child: Row(
                children: [
                  const ArtImage(Art.crown, size: 46),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          premium ? "You're Premium" : 'eLaundry Sewa Premium',
                          style: const TextStyle(color: ivory, fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(premium ? 'See your member benefits' : 'See what members get', style: const TextStyle(color: Color(0xB3F8F4EC), fontSize: 13)),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: _gold),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
