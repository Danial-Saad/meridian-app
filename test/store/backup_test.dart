import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/backup.dart';
import 'package:meridian/store/meridian_store.dart';
import 'package:meridian/store/persistence.dart';
import 'package:meridian/utils/format_utils.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MeridianStore store;
  late Directory tmp;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = MeridianStore();
    await store.init();
    tmp = await Directory.systemTemp.createTemp('meridian_backup_test');
  });

  tearDown(() async {
    store.dispose();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  NewTask repeating() => NewTask(
        title: 'Gym',
        category: TaskCategory.study,
        priority: TaskPriority.medium,
        status: TaskStatus.todo,
        start: 480,
        duration: 45,
        notes: '',
        taskDate: dayKey(DateTime.now()),
        repeat: 'daily',
      );

  test('a backup with a repeating task and focus time restores completely',
      () async {
    store.addTask(repeating());
    final taskId = store.tasks.first.id;
    store.logFocusSession(taskId, 25);
    store.dismissToast();

    final json = await backupToJsonString(store.rawData);
    final result = await parseBackupFile(json, docsDir: () async => tmp);

    expect(result.ok, isTrue);
    final data = result.data!;
    expect(data.tasks, hasLength(store.tasks.length));
    expect(data.recurrences, hasLength(1));
    expect(data.recurrences.single.id, store.rawData.recurrences.single.id);
    expect(data.recurrences.single.rule, 'daily');
    expect(data.focusLog.single.minutes, 25);
    expect(data.focusLog.single.taskId, taskId);
  });

  test('resource images are embedded and written back to the new location',
      () async {
    final source = File('${tmp.path}/original.png')
      ..writeAsBytesSync(List<int>.generate(64, (i) => i));
    final dest = Directory('${tmp.path}/restored')..createSync();

    final data = createEmptyData().copyWith(resources: [
      UserResource(
        id: 'r1',
        title: 'Docs',
        imagePath: source.path,
        url: 'https://example.com',
        createdAt: 1,
      ),
    ]);

    final json = await backupToJsonString(data);
    expect(json, contains('imageBase64'));

    final result = await parseBackupFile(json, docsDir: () async => dest);
    expect(result.ok, isTrue);
    final restoredPath = result.data!.resources.single.imagePath;
    expect(restoredPath.startsWith(dest.path), isTrue);
    expect(File(restoredPath).readAsBytesSync(),
        List<int>.generate(64, (i) => i));
  });

  group('rejects bad files with a specific reason', () {
    Future<BackupImportError?> reason(String raw) async =>
        (await parseBackupFile(raw, docsDir: () async => tmp)).reason;

    test('not JSON', () async {
      expect(await reason('not json'), BackupImportError.invalidJson);
    });

    test('JSON that is not an object', () async {
      expect(await reason('[1,2,3]'), BackupImportError.notABackup);
    });

    test('a file from another app', () async {
      expect(await reason(jsonEncode({'app': 'other', 'data': {}})),
          BackupImportError.wrongApp);
    });

    test('no data section', () async {
      expect(await reason(jsonEncode({'app': 'meridian'})),
          BackupImportError.missingData);
    });

    test('data with the wrong shape', () async {
      expect(
          await reason(jsonEncode({
            'app': 'meridian',
            'data': {'tasks': 'oops'}
          })),
          BackupImportError.corruptData);
    });
  });

  test('an old backup (version 0) without taskDate gets today\'s date',
      () async {
    final raw = jsonEncode({
      'app': 'meridian',
      'version': 0,
      'data': {
        'tasks': [
          {
            'id': 't1',
            'title': 'Old task',
            'category': 'study',
            'priority': 'medium',
            'status': 'todo',
            'start': 480,
            'duration': 30,
            'notes': '',
          }
        ],
        'habits': [],
        'resources': [],
        'settings': {},
        'focusLog': [],
        'reviews': {},
      },
    });

    final result = await parseBackupFile(raw, docsDir: () async => tmp);

    expect(result.ok, isTrue);
    expect(result.data!.tasks.single.taskDate, dayKey(DateTime.now()));
  });
}
