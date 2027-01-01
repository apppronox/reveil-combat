enum AlertMode { none, notification, alarm }

class Fight {
  const Fight(this.id, this.red, this.blue, this.category);
  final String id;
  final String red;
  final String blue;
  final String category;
  String get title => '$red – $blue';
}

/// Combattants inventés, dans l'ordre de passage.
const demoCard = [
  Fight('d1', 'Marek Dolan', 'Tiago Serra', 'Poids coqs'),
  Fight('d2', 'Ivo Brandt', 'Sami Keller', 'Poids plumes'),
  Fight('d3', 'Lena Varga', 'Ana Duarte', 'Poids pailles'),
  Fight('d4', 'Noah Rell', 'Davit Oren', 'Poids légers'),
  Fight('d5', 'Karl Jensen', 'Milo Santoro', 'Poids moyens'),
  Fight('d6', 'Adrian Kovac', 'Joao Teles', 'Combat principal · mi-lourds'),
];

/// Déroulé d'une soirée. [current] vaut -1 avant le début et
/// la taille de la carte une fois la soirée terminée.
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
