import 'dart:math' as math;

import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../photos.dart';
import '../ui.dart';
import 'auth_look.dart';
import 'sign_in.dart';

/// The first page for someone who isn't signed in: what eLaundry Sewa does, and the way in.
class LandingScreen extends StatelessWidget {
  const LandingScreen({super.key});

  static const _services = ['Wash & fold', 'Dry clean', 'Ironing', 'Shoe care'];

  void _open(BuildContext context, {bool register = false, bool servicer = false}) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => SignInScreen(register: register, servicer: servicer),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: authTeal,
        body: Stack(
          children: [
            const Positioned.fill(child: SilkBackdrop()),
            // One screen, never scrolled: the top part shrinks to fit what the card leaves, on any phone and text size.
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) {
                      final picture = math.min(box.maxWidth * .86, box.maxHeight * .66);
                      return Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            right: -picture * .14,
                            top: pad.top + 44,
                            child: Photo(Photos.basket, size: picture),
                          ),
                          // Darkens the bottom of the picture so the words stay readable over it.
                          const Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [Color(0x000A454A), Color(0xD90A454A)],
                                    stops: [.42, .78],
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: 24,
                            top: pad.top + 22,
                            child: Image.asset('assets/logo-on-dark.png', height: 30, semanticLabel: 'eLaundry Sewa'),
                          ),
                          Positioned(
                            left: 24,
                            right: 20,
                            bottom: 30,
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxHeight: math.max(0, box.maxHeight - pad.top - 80)),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.bottomLeft,
                                child: SizedBox(
                                  width: box.maxWidth - 44,
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Two lines however wide the font: the headline shrinks rather than wrap.
                                      const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          'Your laundry,\npicked up from your door',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 32,
                                            height: 1.12,
                                            fontWeight: FontWeight.w800,
                                            letterSpacing: -.8,
                                            shadows: [Shadow(color: Color(0x66000000), blurRadius: 12)],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      const GoldStroke(width: 160),
                                      const SizedBox(height: 14),
                                      const Text(
                                        'Choose a laundry near you, scan your clothes and we bring them back fresh.',
                                        style: TextStyle(color: Color(0xE6FFFFFF), fontSize: 16, height: 1.4),
                                      ),
                                      const SizedBox(height: 16),
                                      Text(
                                        _services.join('  ·  '),
                                        style: const TextStyle(color: brandYellow, fontWeight: FontWeight.w700, fontSize: 14.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: authCard(),
                  padding: EdgeInsets.fromLTRB(22, 26, 22, pad.bottom + 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'HOW IT WORKS',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, letterSpacing: 2.2, color: deepGold),
                      ),
                      const SizedBox(height: 16),
                      const HowItWorks(),
                      const SizedBox(height: 22),
                      GoldButton(label: 'Get started', onPressed: () => _open(context, register: true)),
                      const SizedBox(height: 14),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(56),
                          side: const BorderSide(color: authInk, width: 1.6),
                          foregroundColor: authInk,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          textStyle: const TextStyle(fontFamily: brandFont, fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        onPressed: () => _open(context),
                        child: const Text('I have an account'),
                      ),
                      const SizedBox(height: 6),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: const Color(0xFFA8741F),
                          textStyle: const TextStyle(fontFamily: brandFont, fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                        onPressed: () => _open(context, register: true, servicer: true),
                        child: const Text('Run a laundry? Join as a partner'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
