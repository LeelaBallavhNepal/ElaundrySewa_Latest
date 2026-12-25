import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../photos.dart';
import '../state.dart';
import '../ui.dart';

/// The live cart pill, as in quick-commerce apps: the clothes' pictures, "View cart" and the count,
/// floating above the page. It bumps each time something is added or taken out.
/// The same pill on every page that can add to the cart: put it in [CartBarSlot] or float it.
class CartBar extends StatefulWidget {
  const CartBar({super.key, required this.onTap, this.cart});
  final VoidCallback onTap;

  /// The cart to show; the customer's own cart when left out.
  final Cart? cart;

  @override
  State<CartBar> createState() => _CartBarState();
}

class _CartBarState extends State<CartBar> with SingleTickerProviderStateMixin {
  late final Cart _cart = widget.cart ?? cart;
  late final _bump = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  late int _pieces = _cart.pieces;

  @override
  void initState() {
    super.initState();
    _cart.addListener(_changed);
  }

  @override
  void dispose() {
    _cart.removeListener(_changed);
    _bump.dispose();
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    setState(() {}); // the count and pictures follow the cart, wherever the bar is shown
    if (_cart.pieces == _pieces) return;
    _pieces = _cart.pieces;
    _bump.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final pieces = _cart.pieces;
    // Newest first, as the eye reads the left-most picture first.
    final lines = _cart.lines.values.toList().reversed.take(3).toList();
    const thumb = 40.0, overlap = 14.0;
    return Center(
      child: ScaleTransition(
        scale: TweenSequence([
          TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.06), weight: 1),
          TweenSequenceItem(tween: Tween(begin: 1.06, end: 1.0), weight: 1),
        ]).animate(CurvedAnimation(parent: _bump, curve: Curves.easeOut)),
        child: Semantics(
          button: true,
          label: 'View cart, $pieces ${pieces == 1 ? 'item' : 'items'}, ${rupees(_cart.subtotal)}',
          excludeSemantics: true,
          // The shadow sits outside the Material: inside, it is cut off square at the pill's edges.
          child: DecoratedBox(
            decoration: const ShapeDecoration(
              shape: StadiumBorder(),
              shadows: [BoxShadow(color: Color(0x550B3C42), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Material(
              color: Colors.transparent,
              child: Ink(
                // Navy glass: a lighter top edge over the brand navy, with a thin bright rim.
                decoration: const ShapeDecoration(
                  shape: StadiumBorder(side: BorderSide(color: Color(0x40FFFFFF), width: 1)),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFF1A6B72), Color(0xFF0F4E55), midnight],
                    stops: [0, .55, 1],
                  ),
                ),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: widget.onTap,
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: thumb + (lines.length - 1) * (thumb - overlap),
                          height: thumb,
                          child: Stack(
                            children: [
                              for (final (i, l) in lines.indexed.toList().reversed)
                                Positioned(
                                  left: i * (thumb - overlap),
                                  child: Container(
                                    width: thumb,
                                    height: thumb,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: brandYellow, width: 1.5),
                                    ),
                                    child: ClipOval(
                                      child: l.photo != null
                                          ? ItemPicture(item: l.item, photo: l.photo, size: thumb)
                                          : Padding(
                                              padding: const EdgeInsets.all(4),
                                              child: ItemPhoto(l.item.name, size: thumb - 8),
                                            ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'View cart',
                              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16.5, height: 1.1),
                            ),
                            AnimatedSwitcher(
                              duration: const Duration(milliseconds: 220),
                              transitionBuilder: (child, a) => FadeTransition(
                                opacity: a,
                                child: SlideTransition(
                                  position: Tween(begin: const Offset(0, .5), end: Offset.zero).animate(a),
                                  child: child,
                                ),
                              ),
                              child: Text(
                                '$pieces ${pieces == 1 ? 'item' : 'items'} · ${rupees(_cart.subtotal)}',
                                key: ValueKey(pieces),
                                style: const TextStyle(color: brandYellow, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(width: 16),
                        Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF1DCA8), champagne]),
                          ),
                          child: const Icon(Icons.chevron_right_rounded, color: midnight, size: 28),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The cart pill at the bottom of a page, sliding in once something is in the cart. For a page's bottom bar.
class CartBarSlot extends StatelessWidget {
  const CartBarSlot({super.key, required this.onTap, this.cart});
  final VoidCallback onTap;
  final Cart? cart;

  @override
  Widget build(BuildContext context) {
    final shown = cart ?? globalCart;
    return ListenableBuilder(
      listenable: shown,
      builder: (context, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        transitionBuilder: (child, a) => SlideTransition(
          position: Tween(begin: const Offset(0, 1.2), end: Offset.zero).animate(a),
          child: child,
        ),
        child: shown.pieces == 0
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                  // The pill centres itself; the column keeps it to its own height.
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [CartBar(cart: shown, onTap: onTap)],
                  ),
                ),
              ),
      ),
    );
  }
}

/// The customer's own cart, for widgets with a field named [cart].
Cart get globalCart => cart;
