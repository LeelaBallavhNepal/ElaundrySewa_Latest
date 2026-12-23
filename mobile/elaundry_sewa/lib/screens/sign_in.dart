import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../models.dart';
import '../state.dart';
import '../ui.dart';
import 'auth_look.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, this.register = false, this.servicer = false});

  /// Opens on the sign-up form rather than sign in, and for a servicer rather than a customer.
  final bool register, servicer;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController(), _last = TextEditingController(), _phone = TextEditingController();
  final _email = TextEditingController(), _password = TextEditingController(), _code = TextEditingController();
  late bool _register = widget.register, _servicer = widget.servicer;
  bool _hidden = true, _haveCode = false;

  /// The answer to "How did you hear about us?", one of [heardFromChoices]' keys. Optional.
  String? _heard;

  /// What the server said about the friend's code, shown under the field.
  String? _codeError;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _password, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    if (_register) {
      final Json result;
      try {
        result = await api.post('auth/register', {
          'firstName': _first.text.trim(),
          'lastName': _last.text.trim(),
          'phone': _phone.text.trim(),
          if (email.isNotEmpty) 'email': email,
          'password': _password.text,
          'servicer': _servicer,
          if (!_servicer && _haveCode) 'referralCode': _code.text.trim(),
          'heardFrom': ?_heard,
        });
      } on ApiException catch (e) {
        // A wrong friend's code is shown on its field; the account isn't made until it's fixed or removed.
        if (e.code != 'referral-code') rethrow;
        if (mounted) setState(() => _codeError = e.message);
        return;
      }
      if (result['needsEmailConfirmation'] == true) {
        if (!mounted) return;
        setState(() => _register = false);
        showMessage(context, 'Account created. Open the link we emailed you, then sign in.');
        return;
      }
    }
    // Signed up without an email: the phone number signs in.
    await session.signIn(email.isEmpty ? _phone.text.trim() : email, _password.text);
  }

  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  /// A field label above its box, as on the sign-in card.
  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(left: 18, bottom: 6),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: ink),
    ),
  );

  /// Customer or servicer: a rounded switch, the chosen side filled in dark teal with a tick.
  Widget _roleSwitch() {
    Widget side(bool servicer, String label, IconData icon) {
      final chosen = _servicer == servicer;
      final colour = chosen ? Colors.white : authInk;
      return Expanded(
        child: Semantics(
          button: true,
          selected: chosen,
          child: Material(
            color: chosen ? authInk : Colors.transparent,
            child: InkWell(
              onTap: () => setState(() => _servicer = servicer),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(chosen ? Icons.check_rounded : icon, color: colour, size: 22),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      label,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: colour, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 54,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(27),
        border: Border.all(color: const Color(0xFF9DAEB0), width: 1.2),
        color: const Color(0x66FFFFFF),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [side(false, 'Customer', Icons.person_outline_rounded), side(true, 'Servicer', Icons.local_laundry_service_outlined)],
      ),
    );
  }

  /// The teal top of the page: back arrow on sign-up, the logo, and the shirt on its towels.
  double _headerHeight(double top) => top + (_register ? 156 : 250);

  Widget _header(bool canPop, double top, double width) {
    final picture = width * (_register ? .42 : .62);
    return SizedBox(
      height: _headerHeight(top),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            right: _register ? 10 : -picture * .06,
            bottom: _register ? -2 : -14,
            child: ShirtOnTowels(size: picture),
          ),
          Positioned(
            left: _register ? 20 : 24,
            top: top + (_register ? 4 : 92),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_register && canPop) ...[
                  IconButton(
                    tooltip: 'Back',
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white, size: 28),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(height: 4),
                ],
                Padding(
                  padding: EdgeInsets.only(left: _register ? 8 : 0),
                  child: Image.asset('assets/logo-on-dark.png', height: 30, semanticLabel: 'eLaundry Sewa'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 16);
    final canPop = Navigator.canPop(context);
    final pad = MediaQuery.paddingOf(context);
    final theme = Theme.of(context);
    final fields = theme.copyWith(
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        fillColor: const Color(0x8CFFFFFF),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        hintStyle: const TextStyle(color: Color(0xFF7A8587), fontSize: 16.5),
        labelStyle: const TextStyle(color: Color(0xFF5E6B6E), fontSize: 16.5),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: Color(0xFFAEBBBD), width: 1.1),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: authInk, width: 1.6),
        ),
      ),
    );
    final link = TextButton.styleFrom(
      foregroundColor: const Color(0xFFA8741F),
      textStyle: const TextStyle(fontFamily: brandFont, fontSize: 16, fontWeight: FontWeight.w700),
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: authTeal,
        body: Stack(
          children: [
            const Positioned.fill(child: SilkBackdrop()),
            SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(canPop, pad.top, MediaQuery.sizeOf(context).width),
                  Container(
                    // Reaches the bottom of the screen when the form is short.
                    constraints: BoxConstraints(minHeight: MediaQuery.sizeOf(context).height - _headerHeight(pad.top)),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    decoration: authCard(),
                    padding: EdgeInsets.fromLTRB(22, _register || !canPop ? 30 : 14, 22, pad.bottom + 20),
                    child: Theme(
                      data: fields,
                      child: Form(
                        key: _form,
                        child: AutofillGroup(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!_register && canPop)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: IconButton(
                                    tooltip: 'Back',
                                    icon: const Icon(Icons.arrow_back_rounded, color: ink, size: 28),
                                    onPressed: () => Navigator.maybePop(context),
                                  ),
                                ),
                              Padding(
                                padding: const EdgeInsets.only(left: 4, top: 8),
                                child: Text(
                                  _register ? 'Create your account' : 'Welcome back',
                                  style: const TextStyle(fontSize: 32, height: 1.15, fontWeight: FontWeight.w800, color: ink, letterSpacing: -.8),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Padding(
                                padding: const EdgeInsets.only(left: 4),
                                child: Text(
                                  _register ? 'Scan your clothes and we handle the rest.' : 'Sign in to schedule your laundry.',
                                  style: const TextStyle(color: muted, fontSize: 16),
                                ),
                              ),
                              const SizedBox(height: 26),
                              if (_register) ...[
                                _roleSwitch(),
                                if (_servicer)
                                  const Padding(
                                    padding: EdgeInsets.fromLTRB(6, 10, 6, 0),
                                    child: Text(
                                      'For laundry partners and riders. We approve each servicer before they can take jobs.',
                                      style: TextStyle(color: muted),
                                    ),
                                  ),
                                const SizedBox(height: 20),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: TextFormField(
                                        controller: _first,
                                        decoration: const InputDecoration(labelText: 'First name'),
                                        textCapitalization: TextCapitalization.words,
                                        textInputAction: TextInputAction.next,
                                        validator: _required,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextFormField(
                                        controller: _last,
                                        decoration: const InputDecoration(labelText: 'Last name'),
                                        textCapitalization: TextCapitalization.words,
                                        textInputAction: TextInputAction.next,
                                        validator: _required,
                                      ),
                                    ),
                                  ],
                                ),
                                gap,
                                TextFormField(
                                  controller: _phone,
                                  decoration: const InputDecoration(labelText: 'Phone number'),
                                  keyboardType: TextInputType.phone,
                                  textInputAction: TextInputAction.next,
                                  validator: _required,
                                ),
                                gap,
                              ] else
                                _label('Email or phone'),
                              TextFormField(
                                controller: _email,
                                decoration: InputDecoration(
                                  labelText: _register ? 'Email (optional)' : null,
                                  hintText: _register ? null : 'Email or phone number',
                                  helperText: _register ? 'Without one, you sign in with your phone number.' : null,
                                  helperStyle: const TextStyle(color: muted, fontSize: 13.5),
                                  helperMaxLines: 2,
                                ),
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.email],
                                textInputAction: TextInputAction.next,
                                validator: (v) {
                                  final text = v!.trim();
                                  if (_register) {
                                    final valid = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text);
                                    return text.isNotEmpty && !valid ? 'Enter a valid email, or leave it empty' : null;
                                  }
                                  return text.isEmpty ? 'Enter your email or phone number' : null;
                                },
                              ),
                              if (_register) gap else ...[const SizedBox(height: 20), _label('Password')],
                              TextFormField(
                                controller: _password,
                                obscureText: _hidden,
                                autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                                decoration: InputDecoration(
                                  labelText: _register ? 'Password' : null,
                                  hintText: _register ? null : 'Password',
                                  helperText: _register ? 'At least 6 characters, with upper and lower case, a number and a symbol' : null,
                                  helperStyle: const TextStyle(color: muted, fontSize: 13.5),
                                  helperMaxLines: 2,
                                  suffixIcon: Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: IconButton(
                                      tooltip: _hidden ? 'Show password' : 'Hide password',
                                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: ink),
                                      onPressed: () => setState(() => _hidden = !_hidden),
                                    ),
                                  ),
                                ),
                                validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                              ),
                              if (_register) ...[
                                gap,
                                DropdownButtonFormField<String>(
                                  initialValue: _heard,
                                  isExpanded: true,
                                  decoration: const InputDecoration(labelText: 'How did you hear about us? (optional)'),
                                  items: [for (final MapEntry(:key, :value) in heardFromChoices.entries) DropdownMenuItem(value: key, child: Text(value))],
                                  onChanged: (v) => setState(() => _heard = v),
                                ),
                              ],
                              if (_register && !_servicer) ...[
                                if (_haveCode) ...[
                                  gap,
                                  TextFormField(
                                    controller: _code,
                                    autofocus: true,
                                    textCapitalization: TextCapitalization.characters,
                                    decoration: InputDecoration(
                                      labelText: "Friend's code",
                                      helperText: 'You both get coins after your first order',
                                      errorText: _codeError,
                                      suffixIcon: IconButton(
                                        tooltip: "Remove friend's code",
                                        icon: const Icon(Icons.close_rounded),
                                        onPressed: () => setState(() {
                                          _haveCode = false;
                                          _codeError = null;
                                          _code.clear();
                                        }),
                                      ),
                                    ),
                                    onChanged: (_) {
                                      if (_codeError != null) setState(() => _codeError = null);
                                    },
                                    validator: (v) => v!.trim().isEmpty ? "Enter your friend's code, or remove it" : null,
                                  ),
                                ] else ...[
                                  const SizedBox(height: 10),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _haveCode = true),
                                    child: const Padding(
                                      padding: EdgeInsets.fromLTRB(16, 12, 14, 12),
                                      child: Row(
                                        children: [
                                          Icon(Icons.card_giftcard_rounded, color: Color(0xFFA8741F), size: 24),
                                          SizedBox(width: 14),
                                          Expanded(
                                            child: Text(
                                              "Have a friend's code?",
                                              style: TextStyle(color: Color(0xFFA8741F), fontSize: 16.5, fontWeight: FontWeight.w700),
                                            ),
                                          ),
                                          Icon(Icons.keyboard_arrow_down_rounded, color: ink, size: 26),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                              SizedBox(height: _register ? 22 : 40),
                              BusyButton(label: _register ? 'Create account' : 'Sign in', onPressed: _submit, gold: true),
                              const SizedBox(height: 16),
                              TextButton(
                                style: link,
                                onPressed: () => setState(() => _register = !_register),
                                child: Text(_register ? 'I already have an account' : 'New here? Create an account'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Keeps the logo and pictures from sliding under the clock when the form scrolls.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: MediaQuery.paddingOf(context).top,
              child: const IgnorePointer(child: ColoredBox(color: Color(0xF0115859))),
            ),
          ],
        ),
      ),
    );
  }
}

/// The answers to "How did you hear about us?" at sign-up. The keys match the server's HeardFrom.Choices.
const heardFromChoices = {
  'pamphlet': 'Pamphlet or poster',
  'friend': 'A friend or family',
  'whatsapp': 'WhatsApp',
  'social': 'Instagram or Facebook',
  'google': 'Google search or Maps',
  'laundry': 'At a laundry shop',
  'society': 'My apartment or society',
  'other': 'Somewhere else',
};
