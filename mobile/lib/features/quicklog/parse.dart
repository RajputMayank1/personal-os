// A Dart port of src/lib/quicklog/parse.ts: understands short notes like
// "ran 5k, felt great, spent 200 on lunch" offline, with plain rules for
// common English and Hinglish. Keep the two in step.

RegExp _re(String s) => RegExp(s, caseSensitive: false, unicode: true);

class LogItem {
  LogItem(this.kind, {this.amount, this.category, this.text, this.value, this.bedtime, this.wakeTime, this.habitId, this.source = ''});
  final String kind; // expense income water steps weight sleep mood energy stress workout habit task win grateful note
  final num? amount;
  final String? category;
  final String? text; // description, title, habit name or journal text
  final num? value; // ml, steps, kg or a 1-5 rating
  String? bedtime;
  final String? wakeTime;
  final String? habitId;
  String source;

  /// A task for tomorrow rather than today (from a spoken recap of the day).
  bool tomorrow = false;

  LogItem withSource(String s) => this..source = s;

  /// What the review list shows.
  String get label => switch (kind) {
        'expense' => 'Spent ${_money(amount!)} · $category${text != null && text!.isNotEmpty ? ' · $text' : ''}',
        'income' => 'Got ${_money(amount!)} · $category',
        'water' => 'Water +${value!.toInt()} ml',
        'steps' => 'Steps ${value!.toInt()}',
        'weight' => 'Weight $value kg',
        'sleep' => 'Sleep ${bedtime ?? '?'} → ${wakeTime ?? '?'}',
        'mood' || 'energy' || 'stress' => '${kind[0].toUpperCase()}${kind.substring(1)} ${value!.toInt()}/5',
        'workout' => 'Workout · $text',
        'habit' => 'Habit done · $text',
        'task' => tomorrow ? 'Task for tomorrow · $text' : 'Top task · $text',
        'win' => 'Win · $text',
        'grateful' => 'Grateful · $text',
        _ => 'Note · $text',
      };

  String get icon => const {
        'expense': '💸', 'income': '💰', 'water': '💧', 'steps': '👟', 'weight': '⚖️', 'sleep': '😴', 'mood': '🙂',
        'energy': '⚡', 'stress': '🌡️', 'workout': '🏃', 'habit': '✅', 'task': '🎯', 'win': '🏆', 'grateful': '🙏', 'note': '📝',
      }[kind] ?? '•';

  static String _money(num v) => v == v.roundToDouble() ? '₹${v.toInt()}' : '₹$v';
}

class HabitRef {
  const HabitRef(this.id, this.name, this.kind);
  final String id, name, kind;
}

class Parsed {
  Parsed(this.items, this.unknown);
  final List<LogItem> items;
  final List<String> unknown;
}

String _cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String _tidy(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
String _clip(String s, int n) => s.length > n ? s.substring(0, n) : s;

num _num(String s) {
  final m = _re(r'(\d+(?:\.\d+)?)\s*(k|thousand|hazaar|hazar)?').firstMatch(s.replaceAll(',', ''));
  if (m == null) return double.nan;
  return num.parse(m[1]!) * (m[2] != null ? 1000 : 1);
}

final _currency = _re(r'(?:₹|\brs\b\.?|\binr\b|\brupees?\b|\brupay[ea]?\b|\bbucks\b)');
final _moneyNumber = _re(r'(?:₹|rs\.?\s*|inr\s*)?(\d[\d,]*(?:\.\d+)?\s*(?:k\b|thousand|hazaa?r)?)\s*(?:₹|rs\.?|inr|rupees?|rupay[ea]?|bucks)?');
final _otherUnits = _re(r'\d\s*(?:steps?|ml|l\b|ltrs?|litres?|liters?|glass(?:es)?|bottles?|km|kms|kilomet|miles?|kg|kgs|kilos?|pages?|mins?|minutes?|hrs?|hours?|am\b|pm\b|reps?|sets?|times?|x\b|%)');

final _expenseWords = <(String, RegExp)>[
  ('Food', _re(r'lunch|dinner|breakfast|food|snacks?|chai|tea\b|coffee|zomato|swiggy|blinkit|zepto|restaurant|cafe|pizza|burger|biryani|groceries|grocery|vegetables?|sabzi|milk|doodh|fruits?|meal|dosa|momos|maggi|samosa|juice|sweets')),
  ('Travel', _re(r'uber|ola\b|cab|auto\b|rickshaw|taxi|bus\b|train|metro|flight|rapido|travel|ticket|toll|parking')),
  ('Fuel', _re(r'petrol|diesel|fuel|cng')),
  ('Bills', _re(r'bill|electricity|bijli|recharge|wifi|internet|broadband|mobile|netflix|spotify|prime|hotstar|subscription|emi|insurance|gas cylinder')),
  ('Rent', _re(r'\brent\b|kiraya')),
  ('Education', _re(r'books?\b|course|fees|tuition|class(?:es)?\b|udemy|exam')),
  ('Health', _re(r'medicine|dawai|doctor|pharmacy|chemist|hospital|medical|clinic|test\b|gym\b|protein')),
  ('Entertainment', _re(r'movie|film|cinema|game|concert|party|drinks|beer|outing|show\b')),
  ('Family', _re(r'gift|family|mom|mum|dad|papa|mummy|bhai|sister|wife|husband|kids?')),
  ('Personal', _re(r'haircut|salon|parlour|grooming|cosmetics')),
  ('Shopping', _re(r'shopping|clothes|shoes|amazon|flipkart|myntra|meesho|shirt|jeans|t-?shirt|dress|bag\b|watch\b|phone case|headphones')),
];

String _expenseCategory(String t) {
  for (final (c, re) in _expenseWords) {
    if (re.hasMatch(t)) return c;
  }
  return 'Other';
}

String _incomeCategory(String t) {
  if (_re(r'salary|tankhwah|payroll').hasMatch(t)) return 'Salary';
  if (_re(r'freelanc|client|project|consult|tuition|gig').hasMatch(t)) return 'Professional';
  if (_re(r'business|sales?\b|shop|dukaan|order').hasMatch(t)) return 'Business';
  return 'Other income';
}

String _describe(String clause, RegExp verbs) {
  var d = clause
      .replaceAll(verbs, ' ')
      .replaceFirst(_moneyNumber, ' ')
      .replaceFirst(_currency, ' ')
      .replaceAll(_re(r'\b(?:i|today|aaj|on|for|at|in|ka|ke|ki|pe|par|me|mein|from|to|of|kiye|kiya|diye|diya|rupees?)\b'), ' ');
  d = _tidy(d.replaceAll(_re(r"[^\p{L}\p{N}\s'&-]"), ' '));
  return d.isEmpty ? '' : _clip(_cap(d), 200);
}

typedef _Detector = List<LogItem>? Function(String c);

final _spendVerbs = _re(r'\b(?:spent|spend|spending|paid|pay|paying|bought|buy|purchased|ordered|kharch(?:a|e)?|kharcha|lagaye|lage|cost|gave|donated|lost)\b');
final _earnVerbs = _re(r'\b(?:earned|earn|got paid|received|receive|got|salary|income|credited|made|kamaye|kamaya|mila|mile|refund(?:ed)?|cashback)\b');

List<LogItem>? _money(String c) {
  if (!RegExp(r'\d').hasMatch(c)) return null;
  final spend = _spendVerbs.hasMatch(c);
  final earn = _earnVerbs.hasMatch(c) && !spend;
  final currency = _currency.hasMatch(c);
  if (_otherUnits.hasMatch(c) && !currency) return null;
  final m = _moneyNumber.firstMatch(c);
  if (m == null) return null;
  final amount = (_num(m[1]!) * 100).round() / 100;
  if (!(amount > 0) || amount > 1e9) return null;
  if (earn && (currency || _re(r'salary|income|earned|credited|received|kamaye|freelanc|client|cashback|refund').hasMatch(c))) {
    return [LogItem('income', amount: amount, category: _incomeCategory(c), text: _describe(c, _earnVerbs))];
  }
  if (spend || currency || _expenseCategory(c) != 'Other') {
    if (!spend && !currency && _re(r'\b(?:ran|run|walked|walk|did|read|slept|weigh|drank)\b').hasMatch(c)) return null;
    return [LogItem('expense', amount: amount, category: _expenseCategory(c), text: _describe(c, _spendVerbs))];
  }
  return null;
}

List<LogItem>? _water(String c) {
  if (!_re(r'water|pani|paani|h2o|glass|bottle').hasMatch(c)) return null;
  if (_re(r'\b(?:spent|paid|bought|₹|rs)\b').hasMatch(c)) return null;
  final m = _re(r'(\d+(?:\.\d+)?|a|an|one|two|three|four|five|six|seven|eight|ek|do|teen|char)\s*(ml|l\b|ltrs?|litres?|liters?|glass(?:es)?|bottles?|cups?|gilas)').firstMatch(c);
  if (m == null) return null;
  const words = {'a': 1, 'an': 1, 'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'ek': 1, 'do': 2, 'teen': 3, 'char': 4};
  final n = words[m[1]!.toLowerCase()] ?? num.parse(m[1]!);
  final unit = m[2]!.toLowerCase();
  final ml = unit == 'ml'
      ? n
      : RegExp(r'^l|lit|ltr').hasMatch(unit)
          ? n * 1000
          : unit.contains('bottle')
              ? n * 500
              : n * 250;
  if (!(ml > 0) || ml > 10000) return null;
  return [LogItem('water', value: ml.round())];
}

List<LogItem>? _steps(String c) {
  final m = _re(r'(\d[\d,]*(?:\.\d+)?\s*k?)\s*(?:steps?|kadam)').firstMatch(c) ?? _re(r'steps?\s*(?:count|today)?\s*:?\s*(\d[\d,]*(?:\.\d+)?\s*k?)').firstMatch(c);
  if (m == null) return null;
  final n = _num(m[1]!).round();
  if (!(n > 0) || n > 200000) return null;
  return [LogItem('steps', value: n)];
}

List<LogItem>? _weight(String c) {
  final m = _re(r'(?:weight|weigh(?:ed|t)?|wajan|vajan|wt)\b\D{0,12}(\d{2,3}(?:\.\d{1,2})?)').firstMatch(c) ??
      _re(r'(?:^|\s)(\d{2,3}(?:\.\d{1,2})?)\s*(?:kg|kgs|kilos?)\b(?!.*(?:lost|gain|lose))').firstMatch(c);
  if (m == null) return null;
  if (_re(r'\b(?:lost|lose|gain|gained|kam|badh)\b').hasMatch(c) && !_re(r'weigh(?:ed)?|weight is|wajan hai').hasMatch(c)) return null;
  final kg = num.parse(m[1]!);
  if (kg < 20 || kg > 400) return null;
  return [LogItem('weight', value: kg)];
}

String? _clock(String h, String? m, String? ap, bool evening) {
  var hour = int.parse(h);
  final min = int.parse(m ?? '0');
  if (hour > 23 || min > 59) return null;
  final a = ap?.toLowerCase();
  if (a == 'pm' && hour < 12) {
    hour += 12;
  } else if (a == 'am' && hour == 12) {
    hour = 0;
  } else if (a == null && evening && hour >= 7 && hour <= 11) {
    hour += 12;
  } else if (a == null && evening && hour == 12) {
    hour = 0;
  }
  return '${hour.toString().padLeft(2, '0')}:${min.toString().padLeft(2, '0')}';
}

const _t = r'(\d{1,2})(?:[:.](\d{2}))?\s*(am|pm)?';

List<LogItem>? _sleep(String c) {
  if (!_re(r'slept|sleep|soya|soyi|bed|woke|wake|uth[ae]').hasMatch(c)) return null;
  final range = _re('(?:slept|sleep|soya|soyi|bed)\\D{0,12}?$_t\\s*(?:to|-|–|till|until|and\\s+(?:woke|got)\\s*(?:up)?\\s*(?:at)?|,?\\s*woke\\s*(?:up)?\\s*(?:at)?)\\s*$_t').firstMatch(c);
  if (range != null) {
    final bed = _clock(range[1]!, range[2], range[3], true);
    final wake = _clock(range[4]!, range[5], range[6], false);
    if (bed != null && wake != null) return [LogItem('sleep', bedtime: bed, wakeTime: wake)];
  }
  final bedOnly = _re('(?:slept|went to bed|sleep|soya|soyi)\\s*(?:at|by|around)\\s*$_t').firstMatch(c);
  final wakeOnly = _re('(?:woke|wake|got up|uth[ae])\\s*(?:up)?\\s*(?:at|by|around)?\\s*$_t').firstMatch(c);
  if (bedOnly != null || wakeOnly != null) {
    return [
      LogItem('sleep',
          bedtime: bedOnly == null ? null : _clock(bedOnly[1]!, bedOnly[2], bedOnly[3], true),
          wakeTime: wakeOnly == null ? null : _clock(wakeOnly[1]!, wakeOnly[2], wakeOnly[3], false)),
    ];
  }
  return null;
}

final _moodWords = <(int, RegExp)>[
  (5, _re(r'\b(?:great|amazing|awesome|fantastic|excellent|wonderful|superb|brilliant|on top of the world|mast|badhiya|zabardast)\b')),
  (1, _re(r'\b(?:terrible|awful|horrible|depressed|miserable|worst|very bad|very low|bahut bura)\b')),
  (4, _re(r'\b(?:good|happy|nice|positive|cheerful|productive|accha|achha|khush)\b')),
  (2, _re(r'\b(?:low|sad|down|bad|rough|tough|upset|lonely|irritated|angry|frustrated|udaas|bura)\b')),
  (3, _re(r'\b(?:ok|okay|alright|meh|fine|normal|average|so-so|theek)\b')),
];

List<LogItem>? _feelings(String c) {
  final items = <LogItem>[];
  final score = _re(r'\bmood\s*(?:is|was|:)?\s*([1-5])(?:\s*/\s*5)?\b').firstMatch(c);
  if (score != null) {
    items.add(LogItem('mood', value: int.parse(score[1]!)));
  } else if (_re(r'\b(?:felt|feel|feeling|mood|day was|today was|din)\b').hasMatch(c) ||
      _re(r'\b(?:great|good|bad|okay|ok|amazing|terrible|awful|rough|tough|productive|lovely|sad|happy) day\b').hasMatch(c)) {
    for (final (v, re) in _moodWords) {
      if (re.hasMatch(c) && !_re(r'\bnot\b').hasMatch(c)) {
        items.add(LogItem('mood', value: v));
        break;
      }
    }
    if (_re(r'\bnot (?:good|great|happy)\b').hasMatch(c)) items.add(LogItem('mood', value: 2));
  }
  if (_re(r'\b(?:tired|exhausted|drained|sleepy|lethargic|thaka|thak gaya|no energy|low energy)\b').hasMatch(c)) {
    items.add(LogItem('energy', value: 2));
  } else if (_re(r'\b(?:energetic|energised|energized|full of energy|high energy|fresh)\b').hasMatch(c)) {
    items.add(LogItem('energy', value: 4));
  }
  if (_re(r'\b(?:stressed|stressful|anxious|anxiety|tense|overwhelmed|pressure|tension)\b').hasMatch(c)) {
    items.add(LogItem('stress', value: 4));
  } else if (_re(r'\b(?:relaxed|calm|peaceful|chill|stress-free|no stress)\b').hasMatch(c)) {
    items.add(LogItem('stress', value: 2));
  }
  return items.isEmpty ? null : items;
}

List<LogItem>? _workout(String c) {
  final move = _re(r'\b(ran|run|running|jogged|jog|jogging|walked|walk|cycled|cycling|biked|swam|swimming|hiked|daud[ae]?)\b(?:[^\d]{0,20}?(\d+(?:\.\d+)?)\s*(k\b|km|kms|kilomet\w*|miles?|mins?|minutes?|hrs?|hours?))?').firstMatch(c);
  if (move != null && (move[2] != null || _re(r'\b(?:ran|run|running|jogged|jogging|cycled|cycling|swam|swimming|hiked)\b').hasMatch(c))) {
    final verb = move[1]!.toLowerCase();
    const past = {'run': 'Ran', 'running': 'Ran', 'jog': 'Jogged', 'jogging': 'Jogged', 'walk': 'Walked', 'cycling': 'Cycled', 'swimming': 'Swam', 'daud': 'Ran', 'daude': 'Ran', 'dauda': 'Ran'};
    final label = past[verb] ?? _cap(verb);
    final unit = move[3]?.toLowerCase();
    var amt = '';
    if (move[2] != null) {
      final u = unit == null
          ? ''
          : RegExp(r'^k$|km|kilomet').hasMatch(unit)
              ? 'km'
              : unit.contains('mile')
                  ? (move[2] == '1' ? 'mile' : 'miles')
                  : unit.contains('min')
                      ? 'min'
                      : 'h';
      amt = ' ${move[2]} $u';
    }
    return [LogItem('workout', text: '$label$amt'.trim())];
  }
  if (_re(r'\b(gym|workout|worked out|exercise|exercised|yoga|pilates|hiit|cardio|weights|push-?ups|squats|plank|stretch(?:ed|ing)?|football|cricket|badminton|tennis|basketball|vyayam|kasrat)\b').hasMatch(c)) {
    return [LogItem('workout', text: _clip(_tidy(_cap(c.replaceFirst(_re(r'^(?:i|today i|aaj)\s+'), ''))), 80))];
  }
  return null;
}

const _stop = {'the', 'a', 'an', 'to', 'of', 'for', 'and', 'my', 'in', 'on', 'at', 'no', 'not', 'day', 'daily', 'every', 'before', 'after', 'min', 'mins', 'minutes', 'hour', 'hours', 'pages', 'glasses', 'times'};
String _stem(String w) {
  final s = w.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '').replaceFirst(RegExp(r'(?:ing|ed|es|s|e)$'), '');
  return _clip(s, 5);
}

List<LogItem> _habit(String c, List<HabitRef> habits) {
  final words = c.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.isNotEmpty).map(_stem).toSet();
  final negated = _re(r"\b(?:no|didn'?t|did not|avoided|skipped|without|zero|nahi|nahin)\b").hasMatch(c);
  final out = <LogItem>[];
  for (final h in habits) {
    final key = h.name.toLowerCase().split(RegExp(r'[^a-z]+')).where((w) => w.length >= 3 && !_stop.contains(w)).map(_stem).toList();
    if (key.isEmpty) continue;
    final hits = key.where(words.contains).length;
    if (!(words.contains(key[0]) && hits / key.length >= 0.5)) continue;
    if (h.kind == 'quit' ? negated : !negated) out.add(LogItem('habit', habitId: h.id, text: h.name));
  }
  return out;
}

List<LogItem>? _text(String c) {
  var m = _re(r"^(?:todo|to-do|to do|task|remind me to|reminder|need to|have to|must|don'?t forget to|kal)\s*:?\s+(.+)").firstMatch(c);
  if (m != null) return [LogItem('task', text: _clip(_cap(_tidy(m[1]!)), 200))];
  m = _re(r'\b(?:grateful|thankful|blessed|shukar|shukriya)\b\s*(?:for|to|that|ki)?\s*(.+)?').firstMatch(c);
  if (m != null) return [LogItem('grateful', text: _clip(_cap(_tidy(m[1] ?? c)), 500))];
  m = _re(r'^(?:win|wins|small win|proud of|proud that|achieved|achievement|finally)\s*:?\s+(.+)').firstMatch(c);
  if (m != null) return [LogItem('win', text: _clip(_cap(_tidy(m[1]!)), 500))];
  m = _re(r'^(?:note|journal|dear diary|diary)\s*:?\s+(.+)').firstMatch(c);
  if (m != null) return [LogItem('note', text: _clip(_cap(_tidy(m[1]!)), 2000))];
  m = _re(r'^(?:finished|completed|done with|submitted|launched|shipped|passed|cleared|got selected|got the)\b(.+)?').firstMatch(c);
  if (m != null) return [LogItem('win', text: _clip(_cap(_tidy(c)), 500))];
  return null;
}

/// Splits a note into short pieces: "ran 5k, felt great and spent 200 on lunch".
List<String> clauses(String input) => input
    .replaceAll(RegExp(r'(?<=\d),(?=\d{2,3}(?!\d))'), '')
    .split(_re(r'[\n;,]+|\.(?=\s|$)|\s+(?:and then|then|and also|also|plus|aur|and|&|but)\s+'))
    .map((s) => _tidy(s.replaceFirst(RegExp(r'^[-•*]\s*'), '')))
    .where((s) => s.length > 1)
    .toList();

Parsed parseLog(String input, {List<HabitRef> habits = const []}) {
  final items = <LogItem>[];
  final unknown = <String>[];
  final whole = _text(_tidy(input));
  final keepWhole = whole != null && whole[0].kind != 'task' && _re(r'^(?:note|journal|dear diary|diary|grateful|thankful)\b').hasMatch(input.trim());
  final pieces = keepWhole ? <String>[] : clauses(_clip(input, 2000));
  if (pieces.isEmpty && whole != null) items.add(whole[0].withSource(_tidy(input)));

  for (final c in pieces) {
    final found = <LogItem>[];
    final t = _text(c);
    if (t != null && t[0].kind == 'task') {
      found.addAll(t);
    } else {
      for (final d in <_Detector>[_sleep, _water, _steps, _weight, _workout, _money]) {
        final r = d(c);
        if (r != null) {
          found.addAll(r);
          if (d == _money || d == _sleep || d == _water) break;
        }
      }
      found.addAll(_feelings(c) ?? const []);
      found.addAll(_habit(c, habits));
      if (t != null) found.addAll(t);
    }
    if (found.isEmpty) {
      unknown.add(c);
    } else {
      for (final f in found) {
        items.add(f.withSource(c));
      }
    }
  }

  // "slept 7 hours, woke up at 6:30" → bedtime 23:30.
  final hoursRe = _re(r'\b(?:slept|sleep|soya|neend)\b\D{0,10}(\d+(?:\.\d+)?)\s*(?:h|hrs?|hours?|ghante)\b');
  final hoursIdx = unknown.indexWhere(hoursRe.hasMatch);
  final wake = items.where((i) => i.kind == 'sleep' && i.wakeTime != null && i.bedtime == null).firstOrNull;
  if (hoursIdx >= 0 && wake != null) {
    final h = num.parse(_re(r'(\d+(?:\.\d+)?)\s*(?:h|hrs?|hours?|ghante)').firstMatch(unknown[hoursIdx])![1]!);
    if (h > 0 && h < 16) {
      final parts = wake.wakeTime!.split(':').map(int.parse).toList();
      final mins = (((parts[0] * 60 + parts[1] - (h * 60).round()) % 1440) + 1440) % 1440;
      wake.bedtime = '${(mins ~/ 60).toString().padLeft(2, '0')}:${(mins % 60).toString().padLeft(2, '0')}';
      unknown.removeAt(hoursIdx);
    }
  }

  // One value per day for these: keep the last mention.
  const single = {'steps', 'weight', 'mood', 'energy', 'stress', 'sleep'};
  String? keyOf(LogItem it) => it.kind == 'habit' ? 'habit:${it.habitId}' : single.contains(it.kind) ? it.kind : null;
  final last = <String, int>{};
  for (var i = 0; i < items.length; i++) {
    final k = keyOf(items[i]);
    if (k != null) last[k] = i;
  }
  final kept = [
    for (var i = 0; i < items.length; i++)
      if (keyOf(items[i]) == null || last[keyOf(items[i])] == i) items[i],
  ];
  return Parsed(kept, unknown);
}

/// Reads the AI's answer (the website's Parsed shape) into the same items.
Parsed parsedFromJson(Map<String, dynamic> j) {
  LogItem? item(Map m) {
    final s = '${m['source'] ?? ''}';
    num? n(String k) => m[k] as num?;
    String t(String k) => '${m[k] ?? ''}';
    final it = switch ('${m['kind']}') {
      'expense' || 'income' => LogItem('${m['kind']}', amount: n('amount') ?? 0, category: t('category'), text: t('description')),
      'water' => LogItem('water', value: n('ml')),
      'steps' => LogItem('steps', value: n('steps')),
      'weight' => LogItem('weight', value: n('kg')),
      'sleep' => LogItem('sleep', bedtime: m['bedtime'] as String?, wakeTime: m['wake_time'] as String?),
      'mood' || 'energy' || 'stress' => LogItem('${m['kind']}', value: n('value')),
      'workout' => LogItem('workout', text: t('text')),
      'habit' => LogItem('habit', habitId: t('habitId'), text: t('name')),
      'task' => LogItem('task', text: t('title'))..tomorrow = m['tomorrow'] == true,
      'win' || 'grateful' || 'note' => LogItem('${m['kind']}', text: t('text')),
      _ => null,
    };
    if (it == null) return null;
    if ((it.kind == 'water' || it.kind == 'steps' || it.kind == 'weight' || it.kind == 'mood' || it.kind == 'energy' || it.kind == 'stress') && it.value == null) return null;
    return it.withSource(s);
  }

  return Parsed(
    [for (final m in (j['items'] as List? ?? const [])) if (m is Map) ?item(m)],
    [for (final u in (j['unknown'] as List? ?? const [])) '$u'],
  );
}
