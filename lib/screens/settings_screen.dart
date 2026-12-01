import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import '../l10n/app_localizations.dart'; // استيراد ملفات الترجمة

import '../constants.dart';
import '../models/domain.dart';
import '../services/notification_service.dart';
import '../services/pending_navigation.dart';
import '../store/backup.dart';
import '../store/meridian_store.dart';
import '../store/seed.dart';
import '../theme/app_theme.dart';
import '../utils/format_utils.dart';
import '../widgets/shared/confirm_dialog.dart';
import '../widgets/shared/field_label.dart';
import '../widgets/shared/mrd_bidi_text_field.dart';
import '../widgets/tasks/custom_category_modal.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String? _importError;
  late final TextEditingController _nameCtrl;

  @override
  void initState() {
    super.initState();
    // read (not watch): only need the value once to seed the controller —
    // the field itself is now the source of truth for what's on screen
    // while the user is typing.
    final initialName = context.read<MeridianStore>().settings.userName ?? '';
    _nameCtrl = TextEditingController(text: initialName);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleExport(BuildContext context, MeridianStore store) async {
    try {
      final json = await backupToJsonString(store.rawData);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/${backupFileName()}');
      await file.writeAsString(json);
      await SharePlus.instance.share(
        ShareParams(files: [XFile(file.path)], text: 'Meridian backup'),
      );
      if (context.mounted) {
        store.notify(ToastKind.success, AppLocalizations.of(context)!.backupReadyToast);
      }
    } catch (_) {
      if (context.mounted) {
        store.notify(ToastKind.error, AppLocalizations.of(context)!.backupCreateErrorToast);
      }
    }
  }

  String _backupErrorMessage(AppLocalizations l10n, BackupImportError reason) {
    switch (reason) {
      case BackupImportError.invalidJson:
        return l10n.backupErrorInvalidJson;
      case BackupImportError.notABackup:
        return l10n.backupErrorNotABackup;
      case BackupImportError.wrongApp:
        return l10n.backupErrorWrongApp;
      case BackupImportError.missingData:
        return l10n.backupErrorMissingData;
      case BackupImportError.corruptData:
        return l10n.backupErrorCorruptData;
    }
  }

  Future<void> _handleImport(BuildContext context, MeridianStore store) async {
    setState(() => _importError = null);
    try {
      final files = await FilePicker.pickFiles(
            type: FileType.custom,
            allowedExtensions: ['json'],
          );
      if (files.isEmpty || files.single.path == null) return;
      final text = await File(files.single.path!).readAsString();
      final parsed = await parseBackupFile(text);
      if (!context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      if (!parsed.ok) {
        setState(() => _importError = _backupErrorMessage(l10n, parsed.reason!));
        return;
      }
      await showMrdConfirm(
        context,
        title: l10n.restoreBackupTitle,
        description: l10n.restoreBackupDescription,
        confirmLabel: l10n.restoreLabel,
        onConfirm: () {
          store.replaceAllData(parsed.data!);
          store.notify(ToastKind.success, l10n.backupRestoredToast);
        },
      );
    } catch (_) {
      setState(() => _importError = context.mounted
          ? AppLocalizations.of(context)!.couldntReadFileError
          : "Couldn't read that file.");
    }
  }

  Future<void> _handleNotificationsToggle(
      BuildContext context, MeridianStore store, bool enabled) async {
    store.updateSettings((s) => s.copyWith(notificationsEnabled: enabled));
    if (!enabled) return;
    final granted = await NotificationService.requestPermission();
    if (!granted && context.mounted) {
      store.notify(ToastKind.info, AppLocalizations.of(context)!.notificationsOffFocusToast);
    }
  }

  Future<void> _handleTaskRemindersToggle(
      BuildContext context, MeridianStore store, bool enabled) async {
    store.updateSettings((s) => s.copyWith(taskRemindersEnabled: enabled));
    if (!enabled) return;
    final granted = await NotificationService.requestPermission();
    if (!granted && context.mounted) {
      store.notify(ToastKind.info, AppLocalizations.of(context)!.notificationsOffTaskToast);
    }
    await NotificationService.requestExactAlarmPermissionIfNeeded();
  }

  Future<void> _handleHabitRemindersToggle(
      BuildContext context, MeridianStore store, bool enabled) async {
    store.updateSettings((s) => s.copyWith(habitRemindersEnabled: enabled));
    if (!enabled) return;
    final granted = await NotificationService.requestPermission();
    if (!granted && context.mounted) {
      store.notify(ToastKind.info, AppLocalizations.of(context)!.notificationsOffHabitToast);
    }
    await NotificationService.requestExactAlarmPermissionIfNeeded();
  }

  Future<void> _handleDailyPlanningToggle(
      BuildContext context, MeridianStore store, bool enabled) async {
    store.updateSettings(
        (s) => s.copyWith(dailyPlanningRemindersEnabled: enabled));
    if (!enabled) return;
    final granted = await NotificationService.requestPermission();
    if (!granted && context.mounted) {
      store.notify(ToastKind.info, AppLocalizations.of(context)!.notificationsOffDailyPlanningToast);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final themeController = context.watch<ThemeController>();
    final store = context.watch<MeridianStore>();
    final settings = store.settings;
    final l10n = AppLocalizations.of(context)!; // جلب نصوص الترجمة

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
      children: [
        Text(l10n.settingsSubtitle,
            style: TextStyle(fontSize: 13, color: c.textDim)),
        const SizedBox(height: 22),

        // --- قسم الملف الشخصي (الاسم) ---
        // UI/UX FIX: this used to be a full "PROFILE" section (uppercase
        // header + bordered card) for exactly one field. Reported as
        // unnecessary text/structure for a single setting — dropped the
        // section title (see `_Section.title` now being optional) and
        // shortened the field's own label from "Your name" to "Name."
        _Section(
          c: c,
          children: [
            _Row(
              c: c,
              label: l10n.nameLabel,
              isLast: true,
              child: MrdBidiTextField(
                controller: _nameCtrl,
                maxLength: 40,
                style: TextStyle(color: c.text, fontSize: 13.5),
                decoration: mrdInputDecoration(c, hint: l10n.yourNameHint),
                onChanged: (v) => store
                    .updateSettings((s) => s.copyWith(userName: v.trim())),
              ),
            ),
          ],
        ),

        // ------------------------------------

        // --- قسم اختيار اللغة المضاف حديثاً ---
        _Section(
          title: l10n.localization,
          c: c,
          children: [
            _Row(
              c: c,
              label: l10n.language,
              isLast: true,
              child: DropdownButtonHideUnderline(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: c.border),
                  ),
                  child: DropdownButton<String?>(
                    value: settings.languageCode,
                    isExpanded: true,
                    dropdownColor: c.surface,
                    icon: Icon(Icons.language, size: 18, color: c.textDim),
                    style: TextStyle(
                        color: c.text,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w500),
                    items: [
                      DropdownMenuItem(
                          value: null, child: Text(l10n.systemDefault)),
                      const DropdownMenuItem(
                          value: 'en', child: Text('English')),
                      const DropdownMenuItem(
                          value: 'ar', child: Text('العربية')),
                      const DropdownMenuItem(
                          value: 'ru', child: Text('Русский')),
                    ],
                    onChanged: (val) {
                      store
                          .updateSettings((s) => s.copyWith(languageCode: val));
                    },
                  ),
                ),
              ),
            ),
          ],
        ),

        // ------------------------------------

        _Section(
          title: l10n.appearanceTitle,
          c: c,
          children: [
            _Row(
              c: c,
              label: l10n.themeLabel,
              description: l10n.themeDescription,
              // UI/UX FIX (design critique, round 3): these three rows
              // used Wrap, which sizes each button to its own text width
              // ("Dark" narrower than "System", "12-hour" wider than
              // "Sunday") — so buttons never lined up consistently across
              // rows, reported as "buttons not aligned under each other."
              // Row + Expanded gives every button in a row equal width,
              // so the three theme buttons, and separately the two
              // time-format and two week-start buttons, each form one
              // clean, evenly-spaced strip.
              child: Column(
                children: [
                  Row(children: [
                    Expanded(
                      child: _toggleBtn(
                          c,
                          Icons.dark_mode_outlined,
                          l10n.darkLabel,
                          themeController.appThemeMode == AppThemeMode.dark,
                          () => themeController.setAppThemeMode(AppThemeMode.dark)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _toggleBtn(
                          c,
                          Icons.light_mode_outlined,
                          l10n.lightLabel,
                          themeController.appThemeMode == AppThemeMode.light,
                          () => themeController.setAppThemeMode(AppThemeMode.light)),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                      child: _toggleBtn(
                          c,
                          Icons.palette,
                          l10n.pinkPurpleThemeLabel,
                          themeController.appThemeMode == AppThemeMode.pinkPurple,
                          () => themeController.setAppThemeMode(AppThemeMode.pinkPurple)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _toggleBtn(
                          c,
                          Icons.brightness_auto_outlined,
                          l10n.systemLabel,
                          themeController.appThemeMode == AppThemeMode.system,
                          () => themeController.setAppThemeMode(AppThemeMode.system)),
                    ),
                  ]),
                ],
              ),
            ),
            _Row(
              c: c,
              label: l10n.timeFormatLabel,
              description: l10n.timeFormatDescription,
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      null,
                      l10n.format12h,
                      !settings.timeFormat24,
                      () => store.updateSettings(
                          (s) => s.copyWith(timeFormat24: false))),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      null,
                      l10n.format24h,
                      settings.timeFormat24,
                      () => store.updateSettings(
                          (s) => s.copyWith(timeFormat24: true))),
                ),
              ]),
            ),
            _Row(
              c: c,
              label: l10n.weekStartsLabel,
              description: l10n.weekStartsDescription,
              isLast: true,
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      null,
                      l10n.sundayLabel,
                      settings.weekStart == 0,
                      () => store
                          .updateSettings((s) => s.copyWith(weekStart: 0))),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      null,
                      l10n.mondayLabel,
                      settings.weekStart == 1,
                      () => store
                          .updateSettings((s) => s.copyWith(weekStart: 1))),
                ),
              ]),
            ),
          ],
        ),
        _Section(
          title: l10n.customCategoriesTitle,
          c: c,
          children: [
            const SizedBox(height: 14),
            if (settings.customCategories.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  l10n.customCategoriesEmpty,
                  style: TextStyle(color: c.textDim, fontSize: 13, height: 1.5),
                ),
              )
            else
              ...settings.customCategories.map((cat) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: c.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: c.border),
                    ),
                    child: Row(
                      children: [
                        Text(cat.emoji, style: const TextStyle(fontSize: 18)),
                        const SizedBox(width: 8),
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: hexToColor(cat.colorHex),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            cat.name,
                            style: TextStyle(
                              color: c.text,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.editLabel,
                          icon: Icon(Icons.edit_outlined,
                              size: 18, color: c.textDim),
                          onPressed: () => showCustomCategoryModal(
                            context,
                            category: cat,
                          ),
                        ),
                        IconButton(
                          tooltip: l10n.deleteLabel,
                          icon: Icon(Icons.delete_outline,
                              size: 18, color: c.danger),
                          onPressed: () {
                            showMrdConfirm(
                              context,
                              title: l10n.deleteCategoryTitle,
                              description: l10n.deleteCategoryBody(cat.name),
                              confirmLabel: l10n.deleteLabel,
                              onConfirm: () =>
                                  store.deleteCustomCategory(cat.id),
                            );
                          },
                        ),
                      ],
                    ),
                  )),
            const SizedBox(height: 4),
            // UX FIX: this button had no horizontal padding, so the label
            // touched (and in Arabic overflowed) its own border, and the
            // label used the brand fill colour, which is too faint as text
            // (see the contrast note on MeridianColors). It now spans the
            // card like every other full-width control on this screen, with
            // real padding and the accessible text colour.
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => showCustomCategoryModal(context),
                icon: Icon(Icons.add, size: 20, color: c.primaryText),
                label: Text(
                  l10n.addCategoryButton,
                  style: TextStyle(
                    color: c.primaryText,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(
                      color: c.primaryText.withValues(alpha: 0.45)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
          ],
        ),

        _Section(
          title: l10n.focusMode, // استخدام الترجمة
          c: c,
          children: [
            _Row(
              c: c,
              label: l10n.focusDuration, // استخدام الترجمة
              description: l10n.pomodoroFocusDescription,
              child: _NumberStepper(
                value: settings.pomodoroFocus,
                min: 5,
                max: 180,
                step: 5,
                presets: const [15, 25, 45, 60, 90],
                suffix: l10n.minUnit, // استخدام الترجمة
                onChanged: (v) =>
                    store.updateSettings((s) => s.copyWith(pomodoroFocus: v)),
              ),
            ),
            _Row(
              c: c,
              label: l10n.breakDuration, // استخدام الترجمة
              description: l10n.pomodoroBreakDescription,
              child: _NumberStepper(
                value: settings.pomodoroBreak,
                min: 1,
                max: 60,
                step: 1,
                presets: const [5, 10, 15],
                suffix: l10n.minUnit, // استخدام الترجمة
                onChanged: (v) =>
                    store.updateSettings((s) => s.copyWith(pomodoroBreak: v)),
              ),
            ),
            _Row(
              c: c,
              label: l10n.focusNotificationsLabel,
              description: l10n.focusNotificationsDescription,
              isLast: true,
              // UI FIX (reported: fields/buttons not consistently aligned
              // under each other) — was Wrap, which sizes each pill to its
              // own label+icon width, leaving a narrow left-hugging cluster
              // unlike the full-width Theme/Time-format/Week-start rows
              // above. Row + Expanded matches that same pattern here.
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_active_outlined,
                      l10n.onLabel,
                      settings.notificationsEnabled,
                      () => _handleNotificationsToggle(context, store, true)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_off_outlined,
                      l10n.offLabel,
                      !settings.notificationsEnabled,
                      () =>
                          _handleNotificationsToggle(context, store, false)),
                ),
              ]),
            ),
          ],
        ),

        _Section(
          title: l10n.notifications, // استخدام الترجمة
          c: c,
          children: [
            _Row(
              c: c,
              label: l10n.taskReminders, // استخدام الترجمة
              description: l10n.taskRemindersSub, // استخدام الترجمة
              // UI FIX: same Row+Expanded treatment as the other On/Off
              // rows below — see focusNotificationsLabel row above.
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_active_outlined,
                      l10n.onLabel,
                      settings.taskRemindersEnabled,
                      () => _handleTaskRemindersToggle(context, store, true)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_off_outlined,
                      l10n.offLabel,
                      !settings.taskRemindersEnabled,
                      () =>
                          _handleTaskRemindersToggle(context, store, false)),
                ),
              ]),
            ),
            _Row(
              c: c,
              label: l10n.habitReminders, // استخدام الترجمة
              description: l10n.habitRemindersDescription,
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_active_outlined,
                      l10n.onLabel,
                      settings.habitRemindersEnabled,
                      () =>
                          _handleHabitRemindersToggle(context, store, true)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_off_outlined,
                      l10n.offLabel,
                      !settings.habitRemindersEnabled,
                      () =>
                          _handleHabitRemindersToggle(context, store, false)),
                ),
              ]),
            ),
            _Row(
              c: c,
              label: l10n.dailyPlanning, // استخدام الترجمة
              description: l10n.dailyPlanningSub, // استخدام الترجمة
              child: Row(children: [
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_active_outlined,
                      l10n.onLabel,
                      settings.dailyPlanningRemindersEnabled,
                      () =>
                          _handleDailyPlanningToggle(context, store, true)),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _toggleBtn(
                      c,
                      Icons.notifications_off_outlined,
                      l10n.offLabel,
                      !settings.dailyPlanningRemindersEnabled,
                      () =>
                          _handleDailyPlanningToggle(context, store, false)),
                ),
              ]),
            ),
            _Row(
              c: c,
              label: l10n.morningReminderHourLabel,
              description: l10n.clock24hDescription,
              child: _NumberStepper(
                value: settings.dailyPlanningMorningHour,
                min: 0,
                max: 23,
                step: 1,
                suffix: l10n.hourUnit,
                onChanged: (v) => store.updateSettings(
                    (s) => s.copyWith(dailyPlanningMorningHour: v)),
              ),
            ),
            _Row(
              c: c,
              label: l10n.eveningReminderHourLabel,
              description: l10n.clock24hDescription,
              isLast: true,
              child: _NumberStepper(
                value: settings.dailyPlanningEveningHour,
                min: 0,
                max: 23,
                step: 1,
                suffix: l10n.hourUnit,
                onChanged: (v) => store.updateSettings(
                    (s) => s.copyWith(dailyPlanningEveningHour: v)),
              ),
            ),
          ],
        ),

        _Section(
          title: l10n.yourDataTitle,
          c: c,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.dataPrivacyText,
                    style: TextStyle(
                        fontSize: 12.5, color: c.textDim, height: 1.5),
                  ),
                  const SizedBox(height: 12),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _dataActionBtn(c, Icons.download_outlined, l10n.exportBackupButton,
                        () => _handleExport(context, store)),
                    _dataActionBtn(c, Icons.upload_outlined, l10n.importBackupButton,
                        () => _handleImport(context, store)),
                    if (!store.hasAnyData)
                      _dataActionBtn(c, Icons.auto_awesome, l10n.loadExampleDataButton,
                          () => store.loadDemoData(seedData())),
                  ]),
                  if (_importError != null) ...[
                    const SizedBox(height: 10),
                    Row(children: [
                      Icon(Icons.error_outline, size: 13, color: c.danger),
                      const SizedBox(width: 6),
                      Expanded(
                          child: Text(_importError!,
                              style: TextStyle(fontSize: 12, color: c.dangerText))),
                    ]),
                  ],
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.border))),
              child: OutlinedButton.icon(
                onPressed: () => showMrdConfirm(
                  context,
                  title: l10n.resetAllDataTitle,
                  description: l10n.resetAllDataDescription,
                  confirmLabel: l10n.resetEverythingButton,
                  onConfirm: store.resetAllData,
                ),
                style: OutlinedButton.styleFrom(
                    foregroundColor: c.danger,
                    side: BorderSide(color: c.danger),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 11)),
                icon: const Icon(Icons.replay, size: 14),
                label: Text(l10n.resetAllDataButtonLabel,
                    style:
                        const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),

        _Section(
          title: l10n.tourTitle,
          c: c,
          children: [
            Text(
              l10n.tourSettingsSubtitle,
              style: TextStyle(fontSize: 13, color: c.textDim),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _dataActionBtn(
                c,
                Icons.explore_outlined,
                l10n.tourStartButton,
                () {
                  // On a phone Settings is its own page: close it and let
                  // AppShell open the tour over the tabs. On a wide window it
                  // is already inside the shell, so there is nothing to close.
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                  PendingNavigation.requestTour();
                },
              ),
            ),
          ],
        ),

        _Section(
          title: l10n.aboutTitle,
          c: c,
          children: [
            for (final row in [
              [l10n.versionLabel, '$kAppVersionName ($kAppBuildNumber)'],
              [l10n.storageLabel, l10n.storageValue],
              [l10n.accountsLabel, l10n.accountsValue],
            ])
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: c.border))),
                child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(row[0],
                          style: TextStyle(fontSize: 13, color: c.textDim)),
                      Text(row[1],
                          style: TextStyle(
                              fontSize: 12.5,
                              fontFamily: 'monospace',
                              color: c.text)),
                    ]),
              ),
          ],
        ),

      ],
    );
  }

  /// One option of a two/three-way choice (theme, 12/24 h, On/Off...).
  ///
  /// UX FIX: the label used to sit at the start edge of a stretched tile (the
  /// Row inside the Container was never centred), the tile was ~40 px tall
  /// (below the 48 dp touch-target guideline), the ripple was painted under
  /// the Container's own fill so it never showed, and the selected state was
  /// colour-only. Now: centred, 48 px minimum, a real ripple, and a tick on
  /// the selected option when it has no icon of its own.
  Widget _toggleBtn(MeridianColors c, IconData? icon, String label, bool active,
      VoidCallback onTap) {
    final fg = active ? c.primaryText : c.textDim;
    final shownIcon = icon ?? (active ? Icons.check : null);
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? c.primaryBg : c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
              color: active ? c.primaryText : c.border,
              width: active ? 1.4 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            alignment: Alignment.center,
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (shownIcon != null) ...[
                  Icon(shownIcon, size: 16, color: fg),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dataActionBtn(
      MeridianColors c, IconData icon, String label, VoidCallback onTap) {
    return OutlinedButton.icon(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
          foregroundColor: c.text,
          side: BorderSide(color: c.border),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11)),
      icon: Icon(icon, size: 14),
      label: Text(label,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
    );
  }
}

class _Section extends StatelessWidget {
  // UI/UX FIX: title is now optional. A field reported as "too much
  // wrapper text for what's just one setting" — the whole "PROFILE"
  // section, for a single name field — gets folded down to the bordered
  // card alone, with no uppercase section label above it. Every other
  // section (Localization, Appearance, ...) still passes a title as
  // before and is unaffected.
  final String? title;
  final MeridianColors c;
  final List<Widget> children;
  const _Section({this.title, required this.c, required this.children});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            // UX FIX: 11.5 px in the faintest text colour was hard to read,
            // above all in Arabic where the letters are small at that size.
            Text(title!.toUpperCase(),
                style: TextStyle(
                    fontSize: 12.5,
                    letterSpacing: 0.6,
                    fontWeight: FontWeight.w700,
                    color: c.textDim)),
            const SizedBox(height: 8),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
                border: Border.all(color: c.border),
                borderRadius: BorderRadius.circular(16),
                color: c.surface),
            child: Column(children: children),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  final MeridianColors c;
  final String label;
  final String? description;
  final Widget child;
  final bool isLast;
  const _Row(
      {required this.c,
      required this.label,
      this.description,
      required this.child,
      this.isLast = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: BoxDecoration(
          border: isLast ? null : Border(bottom: BorderSide(color: c.border))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style: TextStyle(
                  fontSize: 13.5, fontWeight: FontWeight.w600, color: c.text)),
          if (description != null) ...[
            const SizedBox(height: 2),
            Text(description!,
                style: TextStyle(fontSize: 12, height: 1.4, color: c.textDim)),
          ],
          const SizedBox(height: 10),
          child,
        ],
      ),
    );
  }
}

/// A "−  value  +" control.
///
/// UX FIX (was: two 36 px buttons pinned to the far edges with a tiny value in
/// the middle):
///  * one pill with 52 px buttons (big enough for a thumb) and a larger value;
///  * the number sits in a fixed-width box aligned towards the unit
///    (`TextAlign.end`), so the unit never drifts away from it. The old
///    `TextAlign.right` was wrong in right-to-left layouts: it pushed the number
///    away from its unit ("25   د"), while still keeping 1-, 2- and 3-digit
///    values on the same spot as the earlier alignment fix intended;
///  * hold "−" or "+" to keep stepping (25 -> 90 minutes no longer takes 13
///    taps);
///  * optional [presets]: one tap for the common values.
class _NumberStepper extends StatefulWidget {
  final int value;
  final int min;
  final int max;
  final int step;
  final String suffix;
  final List<int> presets;
  final ValueChanged<int> onChanged;

  const _NumberStepper(
      {required this.value,
      required this.min,
      required this.max,
      required this.step,
      required this.suffix,
      required this.onChanged,
      this.presets = const []});

  @override
  State<_NumberStepper> createState() => _NumberStepperState();
}

class _NumberStepperState extends State<_NumberStepper> {
  Timer? _repeat;

  int _next(int direction) => clampInt(
      widget.value + direction * widget.step, widget.min, widget.max);

  void _bump(int direction) {
    final next = _next(direction);
    if (next != widget.value) widget.onChanged(next);
  }

  void _startRepeat(int direction) {
    _repeat?.cancel();
    _repeat = Timer.periodic(const Duration(milliseconds: 110), (timer) {
      final next = _next(direction);
      if (next == widget.value) {
        timer.cancel(); // reached the limit
        return;
      }
      widget.onChanged(next);
    });
  }

  void _stopRepeat() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _repeat?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.watch<ThemeController>().colors;
    final presets =
        widget.presets.where((p) => p >= widget.min && p <= widget.max);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 52,
          decoration: BoxDecoration(
            color: c.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: c.border),
          ),
          child: Row(children: [
            _stepBtn(c, Icons.remove, widget.value <= widget.min, -1),
            Expanded(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${widget.value}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: c.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      widget.suffix,
                      style: TextStyle(fontSize: 14, color: c.textDim),
                    ),
                  ],
                ),
              ),
            ),
            _stepBtn(c, Icons.add, widget.value >= widget.max, 1),
          ]),
        ),
        if (presets.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final preset in presets)
                _presetChip(c, preset, preset == widget.value),
            ],
          ),
        ],
      ],
    );
  }

  Widget _presetChip(MeridianColors c, int preset, bool active) {
    return Semantics(
      button: true,
      selected: active,
      child: Material(
        color: active ? c.primaryBg : c.surface,
        shape: StadiumBorder(
          side: BorderSide(
              color: active ? c.primaryText : c.border,
              width: active ? 1.4 : 1),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            if (preset != widget.value) widget.onChanged(preset);
          },
          child: Container(
            constraints: const BoxConstraints(minWidth: 52, minHeight: 36),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              '$preset',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: active ? c.primaryText : c.textDim,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stepBtn(
      MeridianColors c, IconData icon, bool disabled, int direction) {
    return GestureDetector(
      // Hold to keep stepping. A plain tap still goes to the InkWell below.
      onLongPressStart: disabled ? null : (_) {
        _bump(direction);
        _startRepeat(direction);
      },
      onLongPressEnd: (_) => _stopRepeat(),
      onLongPressCancel: _stopRepeat,
      child: Semantics(
        button: true,
        enabled: !disabled,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: disabled ? null : () => _bump(direction),
            borderRadius: BorderRadius.circular(12),
            child: SizedBox(
              width: 56,
              height: 52,
              child: Icon(icon,
                  size: 22, color: disabled ? c.textFaint : c.primaryText),
            ),
          ),
        ),
      ),
    );
  }
}
