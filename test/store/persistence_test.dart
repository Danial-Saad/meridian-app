import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';
import 'package:meridian/store/persistence.dart';

void main() {
  group('Persistence & Migration Tests', () {
    test('createEmptyData creates valid initialized MeridianData', () {
      final data = createEmptyData();
      expect(data.version, equals(kMeridianDataVersion));
      expect(data.tasks, isEmpty);
      expect(data.habits, isEmpty);
      expect(data.resources, isEmpty);
      expect(data.settings, isNotNull);
      expect(data.focusLog, isEmpty);
      expect(data.reviews, isEmpty);
    });

    test('migration chain safely migrates legacy v0 data to v3', () {
      final legacyV0 = {
        'version': 0,
        'tasks': [
          {
            'id': 'legacy-task-1',
            'title': 'Legacy Task',
            'category': 'work',
            'priority': 'medium',
            'status': 'todo',
            'start': 600,
            'duration': 60,
            'notes': 'Old task from version 0',
            // Missing taskDate (v1), postponedCount (v3), originalDate (v3)
          }
        ],
        'habits': [],
        'settings': {
          'themeMode': 'system',
          'pomodoroFocus': 25,
          'pomodoroBreak': 5,
        },
      };

      final migrated = migrateDataForTesting(legacyV0);

      // Verify version upgraded to 3
      expect(migrated['version'], equals(3));

      // Verify v1 migration added taskDate
      final migratedTasks = (migrated['tasks'] as List).cast<Map<String, dynamic>>();
      expect(migratedTasks.first['taskDate'], isNotNull);

      // Verify v2 migration ensured resources list exists
      expect(migrated['resources'], isNotNull);

      // Verify v3 migration populated postponedCount and originalDate
      expect(migratedTasks.first['postponedCount'], equals(0));
      expect(migratedTasks.first['originalDate'], isNull);

      // Verify full parse succeeds without exceptions
      final parsed = migrateAndParseForTesting(migrated);
      expect(parsed.tasks.length, equals(1));
      expect(parsed.tasks.first.title, equals('Legacy Task'));
      expect(parsed.tasks.first.postponedCount, equals(0));
    });

    test('full serialization and parse round-trip preserves state', () {
      final initialData = MeridianData(
        version: kMeridianDataVersion,
        tasks: [
          const Task(
            id: 't1',
            title: 'Roundtrip Task',
            category: TaskCategory.study,
            priority: TaskPriority.urgent,
            status: TaskStatus.inProgress,
            start: 480,
            duration: 90,
            notes: 'Test notes',
            taskDate: '2026-09-29',
            postponedCount: 2,
            originalDate: '2026-09-27',
          ),
        ],
        habits: [
          const Habit(
            id: 'h1',
            name: 'Daily Reading',
            emoji: '📖',
            color: '#3B82F6',
            logs: {'2026-09-29': true},
            createdDate: '2026-09-29',
          ),
        ],
        resources: [
          const UserResource(
            id: 'r1',
            title: 'Flutter Docs',
            url: 'https://flutter.dev',
            imagePath: '',
            createdAt: 1727568000,
          ),
        ],
        settings: UserSettings.defaults(),
        focusLog: [
          const FocusLogEntry(
            taskId: 't1',
            minutes: 25,
            at: 1600000000,
          ),
        ],
        reviews: {},
      );

      final json = initialData.toJson();
      final reconstructed = migrateAndParseForTesting(json);

      expect(reconstructed.tasks.first.id, equals('t1'));
      expect(reconstructed.tasks.first.postponedCount, equals(2));
      expect(reconstructed.tasks.first.originalDate, equals('2026-09-27'));
      expect(reconstructed.habits.first.name, equals('Daily Reading'));
      expect(reconstructed.resources.first.url, equals('https://flutter.dev'));
      expect(reconstructed.focusLog.first.minutes, equals(25));
    });
  });
}
