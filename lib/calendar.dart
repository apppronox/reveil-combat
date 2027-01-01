enum AlertMode { none, notification, alarm }

/// Remplaçable dans les tests.
DateTime Function() now = DateTime.now;

class Fighter {
  Fighter.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String,
        nickname = j['nickname'] as String?,
        country = j['country'] as String?,
        code = j['code'] as String?,
        record = j['record'] as String?;
  final String name;
  final String? nickname, country, code, record;

  String get lastName {
    final i = name.indexOf(' ');
    return i < 0 ? name : name.substring(i + 1);
  }

  /// Drapeau en emoji à partir du code pays à deux lettres.
  String get flag {
    final c = code?.toUpperCase();
    if (c == null || !RegExp(r'^[A-Z]{2}$').hasMatch(c)) return '';
    return String.fromCharCodes(c.codeUnits.map((u) => 0x1F1E6 + u - 65));
  }
}

class Fight {
  Fight.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        section = j['section'] as String,
        category = j['category'] as String,
        rounds = j['rounds'] as int,
        title = j['title'] as bool,
        done = j['done'] as bool? ?? false,
        winner = j['winner'] as String?,
        method = j['method'] as String?,
        endRound = j['endRound'] as int?,
        time = j['time'] as String?,
        red = Fighter.fromJson(j['red'] as Map<String, dynamic>),
        blue = Fighter.fromJson(j['blue'] as Map<String, dynamic>);
  final String id, section, category;
  final int rounds;
  final bool title, done;

  /// Résultat, montré seulement sur demande. [winner] est vide pour un match nul.
  final String? winner, method, time;
  final int? endRound;

  /// « KO, round 1, 0:58 » ou « Décision unanime ».
  String get ending => method == null
      ? ''
      : method!.startsWith('Décision') || endRound == null
          ? method!
          : '$method, round $endRound${time == null ? '' : ', $time'}';
  final Fighter red, blue;

  String get names => '${red.lastName} contre ${blue.lastName}';
}

class Event {
  Event.fromJson(Map<String, dynamic> j)
      : id = j['id'] as String,
        title = j['title'] as String,
        date = DateTime.parse(j['date'] as String),
        venue = j['venue'] as String? ?? '',
        city = j['city'] as String? ?? '',
        confirmed = j['confirmed'] as bool? ?? false,
        times = {
          for (final e in ((j['times'] as Map<String, dynamic>?) ?? {}).entries)
            e.key: DateTime.parse(e.value as String).toLocal()
        },
        fights = [
          for (final f in j['fights'] as List) Fight.fromJson(f as Map<String, dynamic>)
        ];
  final String id, title, venue, city;

  /// Jour de la soirée, sur place.
  final DateTime date;
  final bool confirmed;

  /// Début de chaque partie, à l'heure du téléphone. Vide si inconnu.
  final Map<String, DateTime> times;

  /// Dans l'ordre de passage : le combat principal est le dernier.
  final List<Fight> fights;

  bool get isNumbered => RegExp(r'^UFC \d+').hasMatch(title);
  Fight? get mainFight =>
      fights.isEmpty || fights.last.section == 'announced' ? null : fights.last;

  /// Début de la soirée. Tant que la carte est incomplète, on garde l'horaire
  /// le plus tôt ; ensuite, celui de la première partie qui a des combats.
  DateTime? get start {
    final complete = fights.any((f) => f.section == 'prelims') &&
        !fights.any((f) => f.section == 'announced');
    final all = [
      for (final t in times.entries)
        if (!complete || fights.any((f) => f.section == t.key)) t.value
    ]..sort();
    return all.isEmpty ? null : all.first;
  }

  DateTime get startOrDay => start ?? DateTime(date.year, date.month, date.day);

  DateTime get end =>
      times['main']?.add(const Duration(hours: 4)) ??
      DateTime(date.year, date.month, date.day + 1, 12);

  /// Vrai si la soirée commence, se déroule ou finit dans la journée de [t].
  bool isOn(DateTime t) {
    final dayStart = DateTime(t.year, t.month, t.day);
    final dayEnd = DateTime(t.year, t.month, t.day + 1);
    return startOrDay.isBefore(dayEnd) && end.isAfter(dayStart) && end.isAfter(t);
  }

  /// Heure probable d'un combat. Volontairement un peu en avance : mieux vaut
  /// attendre quelques minutes que rater le début.
  DateTime? estimate(Fight f) {
    final begin = times[f.section];
    if (begin == null) return null;
    final same = fights.where((x) => x.section == f.section).toList();
    final i = same.indexWhere((x) => x.id == f.id);
    if (i < 0) return null;
    var slot = const Duration(minutes: 25);
    final later = times.values.where((t) => t.isAfter(begin)).toList()..sort();
    if (later.isNotEmpty) {
      final share = later.first.difference(begin) ~/ same.length;
      if (share < slot) slot = share;
    }
    return begin.add(slot * i);
  }
}

List<Event> parseEvents(Map<String, dynamic> j) =>
    [for (final e in j['events'] as List) Event.fromJson(e as Map<String, dynamic>)]
      ..sort((a, b) => a.startOrDay.compareTo(b.startOrDay));

const days = ['lundi', 'mardi', 'mercredi', 'jeudi', 'vendredi', 'samedi', 'dimanche'];
const months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
];

String cap(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
String frDay(DateTime d) =>
    '${days[d.weekday - 1]} ${d.day == 1 ? '1er' : d.day} ${months[d.month - 1]}';
String frTime(DateTime d) =>
    d.minute == 0 ? '${d.hour} h' : '${d.hour} h ${d.minute.toString().padLeft(2, '0')}';

/// « 15 jours », « 1 jour 4 h », « 3 h 20 min », « 12 min ».
String countdown(Duration d) {
  if (d.inMinutes < 1) return 'moins d’une minute';
  final j = d.inDays, h = d.inHours % 24, m = d.inMinutes % 60;
  if (j >= 3) return '$j jours';
  if (j >= 1) return '$j jour${j > 1 ? 's' : ''}${h > 0 ? ' $h h' : ''}';
  if (h >= 1) return '$h h${m > 0 ? ' $m min' : ''}';
  return '$m min';
}
