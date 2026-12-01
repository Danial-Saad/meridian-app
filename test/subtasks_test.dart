import 'package:flutter_test/flutter_test.dart';
import 'package:meridian/models/domain.dart';

void main() {
  Map<String, dynamic> baseJson() => {
        'id': 't1',
        'title': 'Write report',
        'category': 'work',
        'priority': 'high',
        'status': 'todo',
        'start': 540,
        'duration': 60,
        'notes': '',
        'taskDate': '2026-10-01',
      };

  test('task saved before subtasks existed loads with an empty list', () {
    final t = Task.fromJson(baseJson());
    expect(t.subtasks, isEmpty);
    expect(t.toJson().containsKey('subtasks'), isFalse);
  });

  test('subtasks survive a JSON round trip', () {
    final t = Task.fromJson(baseJson()).copyWith(subtasks: const [
      Subtask(id: 'a', title: 'Outline', done: true),
      Subtask(id: 'b', title: 'Draft'),
    ]);
    final back = Task.fromJson(t.toJson());
    expect(back.subtasks.length, 2);
    expect(back.subtasks.first.done, isTrue);
    expect(back.subtasks.last.title, 'Draft');
  });

  test('malformed subtask entries are dropped instead of crashing', () {
    final json = baseJson()
      ..['subtasks'] = [
        {'id': 'ok', 'title': 'Keep me'},
        {'id': '', 'title': 'no id'},
        {'id': 'x', 'title': '   '},
        'not a map',
      ];
    final t = Task.fromJson(json);
    expect(t.subtasks.map((s) => s.id), ['ok']);
  });

  test('copyWith without subtasks keeps the existing ones', () {
    final t = Task.fromJson(baseJson())
        .copyWith(subtasks: const [Subtask(id: 'a', title: 'One')]);
    expect(t.copyWith(title: 'Renamed').subtasks.length, 1);
  });
}
