enum AlertMode { none, notification, alarm }

class Fighter {
  Fighter.fromJson(Map<String, dynamic> j)
      : name = j['name'] as String,
        nickname = j['nickname'] as String?,
        country = j['country'] as String?,
        code = j['code'] as String?,
        record = j['record'] as String?,
        photo = j['photo'] as String?,
        credit = j['credit'] as String?,
        source = j['source'] as String?;
  final String name;
  final String? nickname, country, code, record, photo, credit, source;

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
        red = Fighter.fromJson(j['red'] as Map<String, dynamic>),
        blue = Fighter.fromJson(j['blue'] as Map<String, dynamic>);
  final String id, section, category;
  final int rounds;
  final bool title;
  final Fighter red, blue;

  String get names => '${red.lastName} contre ${blue.lastName}';
}

class FightCard {
  FightCard.fromJson(Map<String, dynamic> j)
      : demo = j['demo'] as bool,
        title = j['title'] as String,
        start = j['start'] == null ? null : DateTime.parse(j['start'] as String).toLocal(),
        fights = [
          for (final f in j['fights'] as List) Fight.fromJson(f as Map<String, dynamic>)
        ];
  final bool demo;
  final String title;
  final DateTime? start;

  /// Dans l'ordre de passage : le combat principal est le dernier.
  final List<Fight> fights;
}

/// Déroulé d'une soirée. [current] vaut -1 avant le début et
/// le nombre de combats une fois la soirée terminée.
class FightNight {
  FightNight(this.fights);
  final List<Fight> fights;
  int current = -1;

  bool get notStarted => current < 0;
  bool get over => current >= fights.length;

  /// Début de soirée ou fin du combat en cours. Renvoie le combat suivant.
  Fight? advance() {
    if (over) return null;
    current++;
    return over ? null : fights[current];
  }

  void reset() => current = -1;
}

const _days = ['Lundi', 'Mardi', 'Mercredi', 'Jeudi', 'Vendredi', 'Samedi', 'Dimanche'];
const _months = [
  'janvier', 'février', 'mars', 'avril', 'mai', 'juin',
  'juillet', 'août', 'septembre', 'octobre', 'novembre', 'décembre'
];

String frenchDate(DateTime d) {
  final day = d.day == 1 ? '1er' : '${d.day}';
  final minutes = d.minute == 0 ? '' : d.minute.toString().padLeft(2, '0');
  return '${_days[d.weekday - 1]} $day ${_months[d.month - 1]} à ${d.hour} h $minutes'.trim();
}
