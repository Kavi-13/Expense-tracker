import 'package:budget_tracker/controllers/app_controller.dart';
import 'package:budget_tracker/data/memory_repository.dart';
import 'package:budget_tracker/data/repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('appearance defaults to Light even when nothing is saved', () async {
    final app = AppController(MemoryRepository(), clock: () => DateTime(2026, 11, 24));
    await app.loadPrefs();
    expect(app.themePref, ThemePref.light);
  });

  test('appearance is saved and read back; notifies immediately', () async {
    final repo = MemoryRepository();
    final app = AppController(repo, clock: () => DateTime(2026, 11, 24));
    var notified = 0;
    app.addListener(() => notified++);
    await app.setThemePref(ThemePref.dark);
    expect(app.themePref, ThemePref.dark);
    expect(notified, 1);
    expect(await repo.getInt(SettingKeys.themePref), ThemePref.dark.index);

    final fresh = AppController(repo, clock: () => DateTime(2026, 11, 24));
    await fresh.loadPrefs();
    expect(fresh.themePref, ThemePref.dark);

    await app.setThemePref(ThemePref.dark); // no-op
    expect(notified, 1);
  });

  test('a corrupt stored value falls back into range', () async {
    final repo = MemoryRepository();
    await repo.setInt(SettingKeys.themePref, 99);
    final app = AppController(repo, clock: () => DateTime(2026, 11, 24));
    await app.loadPrefs();
    expect(app.themePref, ThemePref.dark);
  });
}
