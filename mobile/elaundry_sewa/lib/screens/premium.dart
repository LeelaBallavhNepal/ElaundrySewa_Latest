import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../ui.dart';
import 'deals.dart';

/// What Premium gives. Only list what the app and server really do.
/// Add a line here when a new Premium benefit is built, for example free delivery or extra coins.
const premiumBenefits = [(Icons.insights_rounded, 'Laundry reports', 'See what you spend on laundry, by month and by laundry, in Account.')];

const _gold = Color(0xFFE2B857);

/// Premium membership: its benefits, in the style of a members' card.
class PremiumScreen extends StatelessWidget {
  const PremiumScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final premium = session.account?.premium ?? false;
    return Scaffold(
      backgroundColor: navy,
      appBar: AppBar(
        backgroundColor: navy,
        foregroundColor: Colors.white,
        title: const Text(
          'eLaundry Sewa Premium',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          AspectRatio(
            aspectRatio: 1.6,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(colors: [Color(0xFFF3D27A), Color(0xFFB8862F)], begin: Alignment.topLeft, end: Alignment.bottomRight),
                boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 18, offset: Offset(0, 8))],
              ),
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(10),
                        child: Image.asset('assets/logo.png', width: 40, height: 40, excludeFromSemantics: true),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'eLaundry Sewa',
                        style: TextStyle(color: navy, fontSize: 18, fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const Spacer(),
                  const Text(
                    'PREMIUM',
                    style: TextStyle(color: navy, fontSize: 34, fontWeight: FontWeight.w900, letterSpacing: 4),
                  ),
                  Text(premium ? 'Member: ${session.account!.name}' : 'Members get more from every order', style: const TextStyle(color: navy)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          const Row(
            children: [
              Expanded(child: Divider(color: Colors.white24)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'BENEFITS',
                  style: TextStyle(color: _gold, letterSpacing: 4, fontWeight: FontWeight.w700),
                ),
              ),
              Expanded(child: Divider(color: Colors.white24)),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .06),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                for (final (i, (icon, title, text)) in premiumBenefits.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: Colors.white12),
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(text, style: const TextStyle(color: Colors.white70)),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Icon(icon, color: _gold, size: 44),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: premium ? _gold : Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(16)),
            child: Text(
              premium ? "You're a Premium member." : 'The eLaundry Sewa team turns on Premium for your account. Ask them when you next order.',
              textAlign: TextAlign.center,
              style: TextStyle(color: premium ? navy : Colors.white, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// The strip on the home page that leads to [PremiumScreen].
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
          gradient: const LinearGradient(colors: [Color(0xFF213A66), navy], begin: Alignment.topLeft, end: Alignment.bottomRight),
        ),
        child: Stack(
          children: [
            const Positioned(right: -20, top: -24, child: Opacity(opacity: .08, child: BrandMark(size: 120, onDark: true))),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 18, 14, 18),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: _gold.withValues(alpha: .6))),
                    child: const Icon(Icons.workspace_premium_outlined, color: _gold, size: 24),
                  ),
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
