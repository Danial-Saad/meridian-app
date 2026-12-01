import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../models/domain.dart';
import '../store/meridian_store.dart';

/// BUG FIX (audit): three places in the app open a task's `link` field —
/// tasks_screen.dart, dashboard_screen.dart, and planner_screen.dart. Only
/// the first had any protection: the other two called a bare
/// `launchUrl(Uri.parse(task.link!), ...)` with no validation, no
/// try/catch, and no feedback on failure. `Uri.parse` (unlike `tryParse`)
/// throws outright on a malformed string, and a plain domain with no
/// scheme (exactly what the New Task modal's own Link field hint
/// suggests typing — "e.g. coursera.org/learn/your-course") produces a
/// URI `launchUrl` can't actually open. Tasks created through the task
/// modal's own `_submit()` already normalize the link at save time (see
/// task_modal.dart's `_normalizeLink`), so this mainly matters for data
/// that entered some other way — an older backup, a future import path —
/// but there's no reason a tap handler shouldn't be defensive too.
///
/// Extracted here (rather than left duplicated a third time) so every
/// call site shares one implementation: normalize (add `https://` if
/// missing), validate, launch inside a try/catch, and surface a toast on
/// any failure instead of doing nothing visible.
Future<void> openTaskLink(
    BuildContext context, String rawLink, AppLocalizations l10n) async {
  final store = context.read<MeridianStore>();
  final raw = rawLink.trim();
  if (raw.isEmpty) {
    store.notify(ToastKind.error, l10n.resourceInvalidLinkError);
    return;
  }
  final uri = Uri.tryParse(raw.startsWith('http') ? raw : 'https://$raw');
  if (uri == null || !uri.hasAuthority) {
    store.notify(ToastKind.error, l10n.resourceInvalidLinkError);
    return;
  }
  try {
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched) store.notify(ToastKind.error, l10n.resourceOpenLinkError);
  } catch (_) {
    store.notify(ToastKind.error, l10n.resourceOpenLinkError);
  }
}
