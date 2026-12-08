import 'curriculum.dart';

/// Eine Lektion im Suchindex (`assets/content/search_index.json`, erzeugt
/// von `tool/build_search_index.py`).
class SearchEntry {
  const SearchEntry({
    required this.path,
    required this.moduleId,
    required this.title,
    required this.summary,
    required this.text,
    this.language,
  });

  final String path;
  final String moduleId;

  /// `python`/`csharp` bei sprachabhängigen Lektionen, sonst `null`.
  final String? language;
  final String title;
  final String summary;
  final String text;

  factory SearchEntry.fromJson(Map<String, dynamic> json) => SearchEntry(
        path: json['path'] as String,
        moduleId: json['module'] as String,
        language: json['language'] as String?,
        title: json['title'] as String,
        summary: json['summary'] as String? ?? '',
        text: json['text'] as String? ?? '',
      );
}

class ModuleHit {
  const ModuleHit(this.module, this.score);

  final CurriculumModule module;
  final int score;
}

class LessonHit {
  const LessonHit(this.entry, this.module, this.score);

  final SearchEntry entry;
  final CurriculumModule module;
  final int score;
}

class SearchResult {
  const SearchResult(this.modules, this.lessons);

  final List<ModuleHit> modules;
  final List<LessonHit> lessons;

  bool get isEmpty => modules.isEmpty && lessons.isEmpty;
}

/// Kleinschreibung und Umlaute vereinheitlichen, damit „Uebung“, „übung“ und
/// „Übung“ gleich gefunden werden.
String normalizeSearch(String s) => s
    .toLowerCase()
    .replaceAll('ä', 'ae')
    .replaceAll('ö', 'oe')
    .replaceAll('ü', 'ue')
    .replaceAll('ß', 'ss');

List<String> searchTokens(String query) => normalizeSearch(query)
    .split(RegExp(r'[\s,;]+'))
    .where((t) => t.isNotEmpty)
    .toList();

/// Durchsucht Module (Titel, Beschreibung, Fach, Themen) und Lektionen
/// (Titel, Kurzbeschreibung, Erklärtext). Alle Suchwörter müssen vorkommen.
/// Lektionen anderer Programmiersprachen werden ausgeblendet.
SearchResult searchCurriculum({
  required Curriculum curriculum,
  required List<SearchEntry> index,
  required String query,
  required String language,
  int maxLessons = 50,
}) {
  final tokens = searchTokens(query);
  if (tokens.isEmpty) return const SearchResult([], []);

  final moduleText = <String, (String, String, String)>{};
  for (final m in curriculum.modules) {
    final subject = curriculum.subject(m.subject);
    final topics = m.topics.map((t) => curriculum.topic(t).title).join(' ');
    moduleText[m.id] = (
      normalizeSearch(m.titleFor(language)),
      normalizeSearch('${m.description} ${subject.id} ${subject.title}'),
      normalizeSearch(topics),
    );
  }

  int? scoreFields(List<(String, int)> fields) {
    var total = 0;
    for (final t in tokens) {
      var best = 0;
      for (final (text, weight) in fields) {
        if (weight > best && text.contains(t)) best = weight;
      }
      if (best == 0) return null; // jedes Wort muss irgendwo vorkommen
      total += best;
    }
    return total;
  }

  final modules = <ModuleHit>[];
  for (final m in curriculum.modules) {
    final (title, desc, topics) = moduleText[m.id]!;
    final score = scoreFields([(title, 10), (topics, 6), (desc, 4)]);
    if (score != null) modules.add(ModuleHit(m, score));
  }

  final byId = {for (final m in curriculum.modules) m.id: m};
  final lessons = <LessonHit>[];
  for (final e in index) {
    if (e.language != null && e.language != language) continue;
    final module = byId[e.moduleId];
    if (module == null) continue;
    final (modTitle, _, topics) = moduleText[module.id]!;
    final score = scoreFields([
      (normalizeSearch(e.title), 10),
      (normalizeSearch(e.summary), 6),
      (modTitle, 4),
      (topics, 3),
      (normalizeSearch(e.text), 2),
    ]);
    if (score != null) lessons.add(LessonHit(e, module, score));
  }

  // Bessere Treffer zuerst, bei Gleichstand in Lehrplan-Reihenfolge.
  final order = {for (var i = 0; i < curriculum.modules.length; i++) curriculum.modules[i].id: i};
  modules.sort((a, b) => b.score != a.score
      ? b.score.compareTo(a.score)
      : order[a.module.id]!.compareTo(order[b.module.id]!));
  lessons.sort((a, b) => b.score != a.score
      ? b.score.compareTo(a.score)
      : order[a.module.id]!.compareTo(order[b.module.id]!));

  return SearchResult(modules, lessons.take(maxLessons).toList());
}
