import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_model.dart';
import 'backend.dart';
import 'help_page.dart';
import 'theme.dart';

final _pinRule = RegExp(r'^\d{6,12}$');

/// Tester ID first; then the PIN, or a new PIN if this ID doesn't have one yet. Only this needs a connection.
class LoginPage extends StatefulWidget {
  final AppModel model;
  const LoginPage(this.model, {super.key});
  @override
  State<LoginPage> createState() => _LoginPageState();
}

enum _Step { id, pin, create }

class _LoginPageState extends State<LoginPage> {
  late final _id = TextEditingController(text: widget.model.user ?? '');
  final _pin = TextEditingController(), _again = TextEditingController(), _pinFocus = FocusNode();
  var _step = _Step.id;
  var _busy = false;
  late String _error = widget.model.signInNote ?? '';

  @override
  void dispose() {
    for (final c in [_id, _pin, _again]) {
      c.dispose();
    }
    _pinFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final user = _id.text.replaceAll(RegExp(r'\s'), '').toLowerCase(), pin = _pin.text;
    final problem = user.isEmpty ? 'Type your tester ID (for example tester01).'
        : !userIds.contains(user) ? 'Unknown ID "$user". Use tester01 to tester10.'
        : _step != _Step.id && !_pinRule.hasMatch(pin) ? 'The PIN is 6 to 12 digits.'
        : _step == _Step.create && pin != _again.text ? 'The two PINs are different.' : null;
    if (problem != null) return setState(() => _error = problem);
    setState(() {
      _error = '';
      _busy = true;
    });
    final backend = widget.model.backend;
    try {
      if (_step == _Step.id) {
        final pinSet = await backend.hasPin(user);
        if (!mounted) return;
        _id.text = user;
        setState(() => _step = pinSet ? _Step.pin : _Step.create);
        _pinFocus.requestFocus();
      } else {
        await backend.signIn(user, pin, create: _step == _Step.create);
        TextInput.finishAutofillContext();
        await widget.model.signedIn(user);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (e is ApiError && e.code == 'pin_exists') _step = _Step.pin;
        if (e is ApiError && e.code == 'no_pin') _step = _Step.create;
        _error = e is ApiError ? e.message : "Can't reach the server. Signing in needs a connection; after that the app works offline.";
      });
    }
    if (mounted) setState(() => _busy = false);
  }

  Widget _pinBox(String key, TextEditingController c, {FocusNode? focus}) => TextField(key: Key(key), controller: c, focusNode: focus, obscureText: true, keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(12)],
        autofillHints: [_step == _Step.create ? AutofillHints.newPassword : AutofillHints.password], onSubmitted: (_) => _submit());

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Panel(
                  child: AutofillGroup(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 8, children: [
                      const Text('Overstimulation Launcher', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                      const Muted('Enter your tester ID to start. Each app you open adds to an estimate of how overstimulated you are; you can correct it any time.'),
                      const Muted('Tester ID'),
                      TextField(key: const Key('uid'), controller: _id, autocorrect: false, enableSuggestions: false, decoration: const InputDecoration(hintText: 'e.g. tester01'),
                        autofillHints: const [AutofillHints.username], textInputAction: TextInputAction.next, onSubmitted: (_) => _submit(),
                        onChanged: (_) => setState(() {
                          _step = _Step.id;
                          _pin.clear();
                          _again.clear();
                          _error = '';
                        })),
                      if (_step != _Step.id) ...[
                        Muted(_step == _Step.create ? "This ID has no PIN yet. Choose one (6 to 12 digits); you'll use it on every device." : 'PIN'),
                        _pinBox('pin', _pin, focus: _pinFocus),
                      ],
                      if (_step == _Step.create) ...[const Muted('PIN again'), _pinBox('pin2', _again)],
                      if (_error.isNotEmpty) Semantics(liveRegion: true, child: Text(_error, key: const Key('loginErr'), style: TextStyle(color: context.pal.frayed))),
                      WideButton(switch (_step) { _Step.id => 'Next', _Step.create => 'Set PIN and start', _Step.pin => 'Start' }, key: const Key('loginBtn'), onTap: _busy ? null : _submit),
                      Center(child: TextButton(onPressed: () => openHelp(context, widget.model), child: const Text('Help & how it works'))),
                    ]),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
