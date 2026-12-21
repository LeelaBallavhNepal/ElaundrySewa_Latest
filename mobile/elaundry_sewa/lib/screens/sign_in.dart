import 'package:material_ui/material_ui.dart';

import '../state.dart';
import '../ui.dart';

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
  final _email = TextEditingController(), _password = TextEditingController();
  late bool _register = widget.register, _servicer = widget.servicer;
  bool _hidden = true;

  @override
  void dispose() {
    for (final c in [_first, _last, _phone, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final email = _email.text.trim();
    if (_register) {
      final result = await api.post('auth/register', {
        'firstName': _first.text.trim(),
        'lastName': _last.text.trim(),
        'phone': _phone.text.trim(),
        'email': email,
        'password': _password.text,
        'servicer': _servicer,
      });
      if (result['needsEmailConfirmation'] == true) {
        if (!mounted) return;
        setState(() => _register = false);
        showMessage(context, 'Account created. Open the link we emailed you, then sign in.');
        return;
      }
    }
    await session.signIn(email, _password.text);
  }

  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 14);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: Navigator.canPop(context) ? AppBar(backgroundColor: Colors.white) : null,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(24, Navigator.canPop(context) ? 4 : 36, 24, 24),
          child: Form(
            key: _form,
            child: AutofillGroup(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: midnight, borderRadius: BorderRadius.circular(16)),
                    child: const BrandMark(size: 40, onDark: true),
                  ),
                  const SizedBox(width: 14),
                  Expanded(child: Image.asset('assets/logo.png', height: 26, alignment: Alignment.centerLeft, semanticLabel: 'eLaundrySewa')),
                ]),
                const SizedBox(height: 28),
                Text(_register ? 'Create your account' : 'Welcome back', style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: ink)),
                const SizedBox(height: 4),
                Text(
                  _register ? 'Scan your clothes and we handle the rest.' : 'Sign in to schedule your laundry.',
                  style: const TextStyle(color: muted, fontSize: 15),
                ),
                const SizedBox(height: 24),
                if (_register) ...[
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(value: false, label: Text('Customer'), icon: Icon(Icons.person_outline_rounded)),
                      ButtonSegment(value: true, label: Text('Servicer'), icon: Icon(Icons.local_laundry_service_outlined)),
                    ],
                    selected: {_servicer},
                    onSelectionChanged: (s) => setState(() => _servicer = s.first),
                  ),
                  if (_servicer)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: Text('For laundry partners and riders. We approve each servicer before they can take jobs.', style: TextStyle(color: muted)),
                    ),
                  gap,
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                  ]),
                  gap,
                  TextFormField(
                    controller: _phone,
                    decoration: const InputDecoration(labelText: 'Phone number'),
                    keyboardType: TextInputType.phone,
                    textInputAction: TextInputAction.next,
                    validator: _required,
                  ),
                  gap,
                ],
                TextFormField(
                  controller: _email,
                  decoration: InputDecoration(labelText: _register ? 'Email' : 'Email or phone number'),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: (v) => _register && !v!.contains('@') ? 'Enter your email' : v!.trim().isEmpty ? 'Enter your email or phone number' : null,
                ),
                gap,
                TextFormField(
                  controller: _password,
                  obscureText: _hidden,
                  autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                  decoration: InputDecoration(
                    labelText: 'Password',
                    helperText: _register ? 'At least 6 characters, with upper and lower case, a number and a symbol' : null,
                    helperMaxLines: 2,
                    suffixIcon: IconButton(
                      tooltip: _hidden ? 'Show password' : 'Hide password',
                      icon: Icon(_hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                      onPressed: () => setState(() => _hidden = !_hidden),
                    ),
                  ),
                  validator: (v) => (v ?? '').isEmpty ? 'Enter your password' : null,
                ),
                const SizedBox(height: 22),
                BusyButton(label: _register ? 'Create account' : 'Sign in', onPressed: _submit),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => setState(() => _register = !_register),
                  child: Text(_register ? 'I already have an account' : 'New here? Create an account'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
