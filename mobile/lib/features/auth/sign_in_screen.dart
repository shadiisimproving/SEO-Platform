import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api.dart';
import '../../core/server.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';

/// Sign in with the same account as the web (username or email + password). Same words as design/mockups/login.html.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});
  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false, _hide = true;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = tr('Enter your username and password.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).signIn(_email.text.trim(), _password.text);
    } on ApiError catch (e) {
      setState(() => _error = e.offline
          ? tr("Can't reach the app. Check it's running, then try again.")
          : e.status == 401
              ? tr('Wrong username or password, or too many tries: wait 15 minutes.')
              : e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Emails a link that opens the web page to choose a new password. The answer is the same whether or not the account exists.
  Future<void> _forgot() async {
    final field = TextEditingController(text: _email.text.trim());
    final who = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Reset your password'), style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(tr("We'll email you a link to choose a new one."), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: field, autocorrect: false, keyboardType: TextInputType.emailAddress, decoration: InputDecoration(labelText: tr('Username or email'))),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, field.text), child: Text(tr('Email me a link'))),
        ]),
      ),
    );
    if (who == null || who.trim().isEmpty || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await Api.instance.post('auth/forgot', {'email': who.trim(), 'lang': Words.lang});
      if (mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(tr('Check your email')),
            content: Text(tr('If this account has an email address, a link is on its way. It works for 30 minutes. Nothing after a few minutes? Check spam, or ask your admin.')),
            actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Close')))],
          ),
        );
      }
    } on ApiError catch (e) {
      if (mounted) setState(() => _error = e.offline ? tr("Can't reach the app. Check it's running, then try again.") : tr(e.message));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeServer() async {
    final field = TextEditingController(text: Server.base);
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(ctx).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Server address'), style: Theme.of(ctx).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(tr('The address of your SEO Command Center.'), style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 12),
          TextField(controller: field, keyboardType: TextInputType.url, autocorrect: false, decoration: const InputDecoration(hintText: Server.live)),
          const SizedBox(height: 12),
          FilledButton(onPressed: () => Navigator.pop(ctx, field.text), child: Text(tr('Save'))),
          TextButton(onPressed: () => Navigator.pop(ctx, Server.live), child: Text(tr('Use the live site'))),
        ]),
      ),
    );
    if (picked != null && picked.trim().isNotEmpty) {
      await Server.set(ref.read(prefsProvider), picked);
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final note = ref.watch(sessionProvider).note;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(children: [
                    Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(color: c.ink, borderRadius: BorderRadius.circular(11)),
                      child: Icon(LucideIcons.chartNoAxesCombined, color: c.sky, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Text('SEO Command Center', style: Theme.of(context).textTheme.titleMedium),
                  ]),
                  const SizedBox(height: 28),
                  Semantics(header: true, child: Text(tr('Sign in'), style: Theme.of(context).textTheme.headlineLarge)),
                  if (note != null && _error == null)
                    Padding(padding: const EdgeInsets.only(top: 8), child: Text(note, style: TextStyle(color: c.text2))),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _email,
                    autofillHints: const [AutofillHints.username, AutofillHints.email],
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(labelText: tr('Username or email')),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _password,
                    obscureText: _hide,
                    autofillHints: const [AutofillHints.password],
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _go(),
                    decoration: InputDecoration(
                      labelText: tr('Password'),
                      suffixIcon: IconButton(
                        tooltip: tr(_hide ? 'Show password' : 'Hide password'),
                        icon: Icon(_hide ? LucideIcons.eye : LucideIcons.eyeOff, size: 19),
                        onPressed: () => setState(() => _hide = !_hide),
                      ),
                    ),
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Semantics(
                        liveRegion: true,
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(LucideIcons.circleAlert, size: 16, color: c.down),
                          const SizedBox(width: 8),
                          Expanded(child: Text(_error!, style: TextStyle(color: c.down, fontWeight: FontWeight.w500))),
                        ]),
                      ),
                    ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _go,
                    child: _busy ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: c.onInk)) : Text(tr('Sign in')),
                  ),
                  const SizedBox(height: 16),
                  Center(child: TextButton(onPressed: _busy ? null : _forgot, child: Text(tr('Forgot password?')))),
                  if (Server.canChange) ...[
                    const SizedBox(height: 18),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: _changeServer,
                        icon: const Icon(LucideIcons.server, size: 16),
                        label: Text(Server.host),
                      ),
                    ),
                  ],
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
