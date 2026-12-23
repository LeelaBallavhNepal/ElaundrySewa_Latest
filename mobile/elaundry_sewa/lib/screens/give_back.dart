import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../art.dart';
import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';

const _green = Color(0xFF1A8F4C), _greenDeep = Color(0xFF155F36), _greenSoft = Color(0xFFEFF8F2);

/// More than cleaning: donating old clothes with a pickup, and what's coming next (selling old clothes, repairs).
class GiveBack extends StatefulWidget {
  const GiveBack({super.key, required this.feed, required this.startOrder});
  final HomeFeed feed;

  /// Opens the way to their next pickup: their laundry, or the list of laundries.
  final VoidCallback startOrder;

  @override
  State<GiveBack> createState() => _GiveBackState();
}

class _GiveBackState extends State<GiveBack> {
  late Set<String> _asked = widget.feed.askedFeatures;

  @override
  void didUpdateWidget(GiveBack old) {
    super.didUpdateWidget(old);
    if (old.feed != widget.feed) _asked = widget.feed.askedFeatures;
  }

  Future<void> _notify(String id) async {
    try {
      final r = await api.post('interest/$id');
      if (!mounted) return;
      setState(() => _asked = {..._asked, id});
      showMessage(context, r['message']);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message);
    }
  }

  void _howItWorks() {
    final coins = widget.feed.coinsPerDonatedPiece;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Donate old clothes',
                          style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ink),
                        ),
                        SizedBox(height: 4),
                        Text('Give your pre-loved clothes a new life and support people in need.', style: TextStyle(color: muted, height: 1.35)),
                      ],
                    ),
                  ),
                  Photo(Photos.donationBox, size: 120),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'How it works',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ink),
              ),
              const SizedBox(height: 10),
              _Step(1, 'Book your next pickup as usual.'),
              _Step(2, 'At checkout, turn on "Donate old clothes" and say how many.'),
              _Step(3, 'Keep them in a separate bag. The laundry counts them at your door and passes them on.'),
              if (coins > 0) _Step(4, 'Get $coins coins for each piece, off your next wash.'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                  onPressed: () {
                    Navigator.pop(context);
                    widget.startOrder();
                  },
                  icon: const Icon(Icons.event_available_rounded),
                  label: const Text('Book a pickup'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final feed = widget.feed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Give back'),
        Pressable(
          onTap: _howItWorks,
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFE3F4E9), _greenSoft]),
              border: Border.all(color: const Color(0xFFB7E2C6)),
            ),
            child: Row(
              children: [
                const ArtImage(Art.package, size: 54),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'DONATE OLD CLOTHES',
                        style: TextStyle(color: _green, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        feed.donated > 0 ? "You've donated ${feed.donated} ${feed.donated == 1 ? 'piece' : 'pieces'}" : 'Give them away with your pickup',
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: ink),
                      ),
                      Text(
                        feed.coinsPerDonatedPiece > 0
                            ? 'We pass them on to people who need them. +${feed.coinsPerDonatedPiece} coins a piece.'
                            : 'We pass them on to people who need them.',
                        style: const TextStyle(color: _greenDeep, fontSize: 12.5, height: 1.35),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(Icons.chevron_right_rounded, color: _green),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _soon('sell', Art.moneyBag, 'Sell old clothes', 'Cleaned, checked and sold for you.')),
            const SizedBox(width: 12),
            Expanded(child: _soon('repair', Art.thread, 'Repair and alter', 'Buttons, zips and hems with your wash.')),
          ],
        ),
      ],
    );
  }

  Widget _soon(String id, Art art, String title, String text) {
    final asked = _asked.contains(id);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 10),
      decoration: softCard(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ArtImage(art, size: 36),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: const Color(0xFFFFF1D6), borderRadius: BorderRadius.circular(20)),
                child: const Text(
                  'COMING SOON',
                  style: TextStyle(color: deepGold, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: .6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            title,
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: ink),
          ),
          const SizedBox(height: 2),
          Text(text, style: const TextStyle(color: muted, fontSize: 12, height: 1.3)),
          const SizedBox(height: 6),
          asked
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Icon(Icons.notifications_active_rounded, size: 16, color: _green),
                      SizedBox(width: 6),
                      Text(
                        "We'll tell you",
                        style: TextStyle(color: _green, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                    ],
                  ),
                )
              : TextButton.icon(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                  onPressed: () => _notify(id),
                  icon: const Icon(Icons.notifications_none_rounded, size: 18),
                  label: const Text('Notify me'),
                ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step(this.number, this.text);
  final int number;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: goldGradient),
          child: Text(
            '$number',
            style: const TextStyle(color: navy, fontWeight: FontWeight.w800, fontSize: 13),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(text, style: const TextStyle(color: ink, height: 1.35)),
          ),
        ),
      ],
    ),
  );
}
