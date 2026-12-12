import 'package:shared_preferences/shared_preferences.dart';

import '../../core/dates.dart';
import '../../core/reminders.dart';
import 'memories_calc.dart';
import 'private_store.dart';

/// Loading and saving the phone-only lists, and their reminders.
class Memories {
  Memories._();

  static Future<List<VaultItem>> vault() async => [for (final j in await PrivateStore.read('vault')) VaultItem.fromJson(j)];
  static Future<void> saveVault(List<VaultItem> v) => PrivateStore.write('vault', [for (final i in v) i.toJson()]);

  static Future<List<Selfie>> selfies() async => [for (final j in await PrivateStore.read('selfies')) Selfie.fromJson(j)];
  static Future<void> saveSelfies(List<Selfie> v) => PrivateStore.write('selfies', [for (final s in v) s.toJson()]);

  static Future<List<Letter>> letters() async => [for (final j in await PrivateStore.read('letters')) Letter.fromJson(j)];
  static Future<void> saveLetters(List<Letter> v) => PrivateStore.write('letters', [for (final l in v) l.toJson()]);

  static Future<List<JarNote>> jar() async => [for (final j in await PrivateStore.read('jar')) JarNote.fromJson(j)];
  static Future<void> saveJar(List<JarNote> v) => PrivateStore.write('jar', [for (final n in v) n.toJson()]);

  static Future<void> addJarNote(String text, {String? date}) async {
    final all = await jar();
    all.add(JarNote(id: PrivateStore.newId(), date: date ?? todayIso(), text: text.trim()));
    await saveJar(all);
  }

  /// Saves a selfie for a day and slot, replacing (and deleting) any earlier one.
  static Future<void> putSelfie(Selfie s) async {
    final all = await selfies();
    for (final old in all.where((x) => x.date == s.date && x.slot == s.slot)) {
      if (old.file != s.file) await PrivateStore.remove(old.file);
    }
    all.removeWhere((x) => x.date == s.date && x.slot == s.slot);
    all.add(s);
    await saveSelfies(all);
  }
}

/// Settings for the vault and the other memory features, kept on this phone.
class MemorySettings {
  MemorySettings({
    this.nudges = true,
    this.nudgeTime = '20:00',
    this.showNames = false,
    this.pausedUntil,
    this.morningSelfie = false,
    this.morningTime = '07:30',
    this.nightSelfie = false,
    this.nightTime = '22:30',
    this.windDown = false,
    this.windDownTime = '22:15',
    this.lastActive,
  });

  bool nudges, showNames, morningSelfie, nightSelfie, windDown;
  String nudgeTime, morningTime, nightTime, windDownTime;
  String? pausedUntil;

  /// The last day anything was logged, saved by Today so reminders can be
  /// worked out when the app is closed.
  String? lastActive;

  static Future<MemorySettings> load() async {
    final p = await SharedPreferences.getInstance();
    return MemorySettings(
      nudges: p.getBool('mem_nudges') ?? true,
      nudgeTime: p.getString('mem_nudge_time') ?? '20:00',
      showNames: p.getBool('mem_show_names') ?? false,
      pausedUntil: p.getString('mem_paused_until'),
      morningSelfie: p.getBool('mem_selfie_am') ?? false,
      morningTime: p.getString('mem_selfie_am_time') ?? '07:30',
      nightSelfie: p.getBool('mem_selfie_pm') ?? false,
      nightTime: p.getString('mem_selfie_pm_time') ?? '22:30',
      windDown: p.getBool('mem_wind') ?? false,
      windDownTime: p.getString('mem_wind_time') ?? '22:15',
      lastActive: p.getString('mem_last_active'),
    );
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('mem_nudges', nudges);
    await p.setString('mem_nudge_time', nudgeTime);
    await p.setBool('mem_show_names', showNames);
    pausedUntil == null ? await p.remove('mem_paused_until') : await p.setString('mem_paused_until', pausedUntil!);
    await p.setBool('mem_selfie_am', morningSelfie);
    await p.setString('mem_selfie_am_time', morningTime);
    await p.setBool('mem_selfie_pm', nightSelfie);
    await p.setString('mem_selfie_pm_time', nightTime);
    await p.setBool('mem_wind', windDown);
    await p.setString('mem_wind_time', windDownTime);
    await MemoryReminders.apply();
  }

  static Future<void> setLastActive(String day) async {
    final p = await SharedPreferences.getInstance();
    if (p.getString('mem_last_active') == day) return;
    await p.setString('mem_last_active', day);
    await MemoryReminders.apply();
  }
}

/// Notification ids 3000–3299: vault nudges, selfie and wind-down reminders,
/// and letters on the day they open.
class MemoryReminders {
  MemoryReminders._();

  static Future<void> apply() async {
    if (!Reminders.supported) return;
    try {
      await Reminders.cancelRange(3000, 3300);
      final s = await MemorySettings.load();
      final today = todayIso();
      if (s.nudges && (s.pausedUntil == null || today.compareTo(s.pausedUntil!) > 0)) {
        final items = await Memories.vault();
        var id = 3000;
        for (final (date, title, body) in nudgePlan(today: today, lastActive: s.lastActive, items: items, showNames: s.showNames)) {
          if (s.pausedUntil != null && date.compareTo(s.pausedUntil!) <= 0) continue;
          await Reminders.onceAt(id++, date, s.nudgeTime, title, body);
        }
      }
      if (s.morningSelfie) await Reminders.dailyAt(3100, s.morningTime, 'Morning selfie ☀️', 'How do you look and feel today? One photo.');
      if (s.nightSelfie) await Reminders.dailyAt(3101, s.nightTime, 'Night selfie 🌙', 'One photo before bed.');
      if (s.windDown) await Reminders.dailyAt(3102, s.windDownTime, 'Time to wind down 🌙', 'Plan tomorrow\'s top 3, then a calm sound and lights off.');
      var id = 3200;
      for (final l in await Memories.letters()) {
        if (l.openedOn == null && l.opensOn.compareTo(today) > 0 && id < 3290) {
          await Reminders.onceAt(id++, l.opensOn, '09:00', 'A letter from past you ✉️', 'Written on ${shortDate(l.writtenOn)}. It\'s ready to open.');
        }
      }
    } catch (_) {}
  }
}
