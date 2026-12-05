import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api.dart';
import '../../core/load.dart';
import '../../core/push_io.dart' if (dart.library.js_interop) '../../core/push_web.dart' as phone;
import '../../core/state.dart';
import '../../i18n/words.dart';
import '../../theme/theme.dart';
import '../../widgets/common.dart';

final _prefsReq = Req('push/prefs');

/// Settings → Notifications on this phone: switch push on for this phone, choose which kinds and which sites.
/// Sent from the server (seo/notifications/push.py) every 2 minutes; only kinds and sites this person may see.
class PushScreen extends ConsumerStatefulWidget {
  const PushScreen({super.key});
  @override
  ConsumerState<PushScreen> createState() => _PushScreenState();
}

class _PushScreenState extends ConsumerState<PushScreen> {
  String _state = 'unknown';
  String _endpoint = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final s = await phone.pushState();
    final e = s == 'granted' ? await phone.pushEndpoint() : '';
    if (mounted) {
      setState(() {
        _state = s;
        _endpoint = e;
      });
    }
  }

  Future<void> _turnOn(String? key) async {
    if (key == null) {
      toast(context, tr('Notifications aren\'t set up on the server yet.'));
      return;
    }
    setState(() => _busy = true);
    try {
      final sub = await phone.pushSubscribe(key);
      await Api.instance.post('push/subscribe', sub);
      ref.invalidate(apiGet(_prefsReq));
      if (mounted) toast(context, tr('Notifications are on for this phone.'));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, '$e'.contains('denied') ? tr('Notifications are blocked. Allow them in the phone\'s settings.') : tr('That didn\'t work. Try again.'));
    } finally {
      await _look();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _turnOff() async {
    setState(() => _busy = true);
    try {
      final endpoint = await phone.pushUnsubscribe();
      if (endpoint.isNotEmpty) await Api.instance.send('DELETE', 'push/subscribe', body: {'endpoint': endpoint});
      ref.invalidate(apiGet(_prefsReq));
    } catch (_) {/* already off */} finally {
      await _look();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(Map<String, Object?> data, {List<String>? off, List<int>? sitesOff}) async {
    final kinds = data['kinds'].list;
    final body = {
      'off': off ?? [for (final k in kinds) if (k.map['on'] != true) ?k.map['id'].str],
      'sites_off': sitesOff ?? [for (final s in data['sites_off'].list) ?s.integer],
    };
    try {
      await Api.instance.put('push/prefs', body);
      ref.invalidate(apiGet(_prefsReq));
    } on ApiError catch (e) {
      if (mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    final sites = ref.watch(bootProvider)?.sites ?? const [];
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Notifications on this phone')),
        leading: Navigator.of(context).canPop() ? null : IconButton(tooltip: tr('Back'), icon: const Icon(LucideIcons.arrowLeft), onPressed: () => GoRouter.of(context).go('/more')),
      ),
      body: Loaded(_prefsReq, data: (raw) {
        final data = raw.map;
        final key = data['web_key'].str;
        final on = _state == 'granted' && _endpoint.isNotEmpty;
        final kinds = data['kinds'].list;
        final off = [for (final k in kinds) if (k.map['on'] != true) k.map['id'].str!];
        final sitesOff = [for (final s in data['sites_off'].list) s.integer!];

        Widget status() {
          switch (_state) {
            case 'needs-home-screen':
              return _Note(LucideIcons.share, tr('Add the app to your Home Screen first'),
                  tr('On iPhone, notifications only work from the Home Screen icon: in Safari tap Share, then Add to Home Screen, and open the app from there.'));
            case 'unsupported':
              return _Note(LucideIcons.bellOff, tr('This browser can\'t show notifications.'), null);
            case 'not-set-up':
              return _Note(LucideIcons.hammer, tr('Notifications on Android are being set up.'), tr('They will work after the next app update.'));
            case 'denied':
              return _Note(LucideIcons.bellOff, tr('Notifications are blocked.'), tr('Allow them for SEO CC in the phone\'s settings, then come back here.'));
          }
          return Panel(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Icon(on ? LucideIcons.bellRing : LucideIcons.bell, color: on ? c.up : c.text2),
              const SizedBox(width: 12),
              Expanded(child: Text(on ? tr('On for this phone') : tr('Off for this phone'), style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
              _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : (on ? OutlinedButton(onPressed: _turnOff, child: Text(tr('Turn off'))) : FilledButton(onPressed: () => _turnOn(key), child: Text(tr('Turn on')))),
            ]),
          );
        }

        return ListView(padding: const EdgeInsets.only(top: 4, bottom: 24), children: [
          status(),
          Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 6), child: Text(tr('What to send'), style: Theme.of(context).textTheme.titleMedium)),
          Panel(
            child: Column(children: [
              for (final k in kinds)
                SwitchListTile(
                  title: Text(tr(k.map['label'].str ?? ''), style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
                  value: k.map['on'] == true,
                  onChanged: (v) => _save(data, off: v ? (off..remove(k.map['id'].str)) : [...off, k.map['id'].str!]),
                ),
            ]),
          ),
          if (sites.length > 1) ...[
            Padding(padding: const EdgeInsets.fromLTRB(16, 10, 16, 6), child: Text(tr('Which sites'), style: Theme.of(context).textTheme.titleMedium)),
            Panel(
              child: Column(children: [
                for (final s in sites)
                  SwitchListTile(
                    title: Text(s.host, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500)),
                    value: !sitesOff.contains(s.id),
                    onChanged: (v) => _save(data, sitesOff: v ? (sitesOff..remove(s.id)) : [...sitesOff, s.id]),
                  ),
              ]),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(tr('Checked every 2 minutes. Only sites and areas you can open.'), style: TextStyle(color: c.muted, fontSize: 12.5)),
          ),
        ]);
      }),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.title, this.detail);
  final IconData icon;
  final String title;
  final String? detail;
  @override
  Widget build(BuildContext context) {
    final c = C.of(context);
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: c.warn),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15)),
            if (detail != null) Padding(padding: const EdgeInsets.only(top: 4), child: Text(detail!, style: TextStyle(color: c.text2, fontSize: 13))),
          ]),
        ),
      ]),
    );
  }
}
