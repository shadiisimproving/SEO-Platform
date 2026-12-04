import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api.dart';
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';

/// A temporary password works once: the person chooses their own before anything else (same rule as the web).
/// Also used from My account to change a password ([forced] false).
class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key, this.forced = true});
  final bool forced;
  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _current = TextEditingController();
  final _next = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    if (_next.text.length < 10) {
      setState(() => _error = tr('At least 10 characters.'));
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(sessionProvider.notifier).changePassword(_current.text, _next.text);
      if (!widget.forced && mounted) {
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(persist: false, duration: const Duration(seconds: 6), content: Text(tr('Password changed'))));
      }
    } on ApiError catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Scaffold(
      appBar: widget.forced
          ? AppBar(automaticallyImplyLeading: false, actions: [
              TextButton(onPressed: () => ref.read(sessionProvider.notifier).signOut(), child: Text(tr('Sign out'))),
            ])
          : AppBar(title: Text(tr('Change password'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (widget.forced) ...[
                Semantics(header: true, child: Text(tr('Choose your password'), style: Theme.of(context).textTheme.headlineLarge)),
                const SizedBox(height: 6),
                Text(tr('Your temporary password only works once.'), style: TextStyle(color: c.text2)),
                const SizedBox(height: 20),
              ],
              TextField(
                controller: _current,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(labelText: tr(widget.forced ? 'Temporary password' : 'Current password')),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _next,
                obscureText: true,
                autofillHints: const [AutofillHints.newPassword],
                onSubmitted: (_) => _save(),
                decoration: InputDecoration(labelText: tr('New password'), helperText: tr('At least 10 characters.')),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(children: [
                    Icon(LucideIcons.circleAlert, size: 16, color: c.down),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_error!, style: TextStyle(color: c.down))),
                  ]),
                ),
              const SizedBox(height: 20),
              FilledButton(onPressed: _busy ? null : _save, child: Text(tr(widget.forced ? 'Save and continue' : 'Save'))),
            ]),
          ),
        ),
      ),
    );
  }
}
