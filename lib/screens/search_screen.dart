import 'package:flutter/material.dart';

import '../app_services.dart';
import '../models/curriculum.dart';
import '../models/search.dart';
import '../widgets/track_icon.dart';
import 'chapter_screen.dart';
import 'lesson_screen.dart';

/// Themensuche: Module und Lektionen aus allen Jahrgängen und Fächern finden,
/// um gezielt ein Thema zu lernen.
class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, this.initialQuery = ''});

  final String initialQuery;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  late final _controller = TextEditingController(text: widget.initialQuery);
  Future<(Curriculum, List<SearchEntry>)>? _data;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _query = widget.initialQuery;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data == null) {
      final repo = AppServices.of(context).repository;
      _data = Future.wait([repo.loadCurriculum(), repo.loadSearchIndex()]).then(
          (r) => (r[0] as Curriculum, r[1] as List<SearchEntry>));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _setQuery(String q) {
    _controller.value = TextEditingValue(
      text: q,
      selection: TextSelection.collapsed(offset: q.length),
    );
    setState(() => _query = q);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: widget.initialQuery.isEmpty,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Thema suchen, z. B. Subnetting',
            border: InputBorder.none,
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Löschen',
                    icon: const Icon(Icons.clear),
                    onPressed: () => _setQuery(''),
                  ),
          ),
          onChanged: (q) => setState(() => _query = q),
        ),
      ),
      body: FutureBuilder<(Curriculum, List<SearchEntry>)>(
        future: _data,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text('Fehler: ${snapshot.error}'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final (curriculum, index) = snapshot.data!;
          return _query.trim().isEmpty
              ? _Suggestions(curriculum: curriculum, onPick: _setQuery)
              : _Results(curriculum: curriculum, index: index, query: _query);
        },
      ),
    );
  }
}

/// Vorschläge, solange noch nichts eingegeben wurde: alle Themen als Chips.
class _Suggestions extends StatelessWidget {
  const _Suggestions({required this.curriculum, required this.onPick});

  final Curriculum curriculum;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Themen', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final t in curriculum.topics)
            ActionChip(label: Text(t.title), onPressed: () => onPick(t.title)),
        ]),
        const SizedBox(height: 20),
        Text('Beispiele', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 6, children: [
          for (final q in const [
            'Subnetting',
            'Rekursion',
            'SQL Join',
            'Schleifen',
            'Normalformen',
            'Design Patterns',
            'Scrum',
            'DSGVO',
          ])
            ActionChip(
              avatar: const Icon(Icons.search, size: 16),
              label: Text(q),
              onPressed: () => onPick(q),
            ),
        ]),
        const SizedBox(height: 20),
        Text(
          'Gesucht wird in allen Jahrgängen und Fächern – in Modulen, '
          'Lektionstiteln und Erklärungen. Mehrere Wörter grenzen ein.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Results extends StatelessWidget {
  const _Results({
    required this.curriculum,
    required this.index,
    required this.query,
  });

  final Curriculum curriculum;
  final List<SearchEntry> index;
  final String query;

  @override
  Widget build(BuildContext context) {
    final progress = AppServices.of(context).progress;
    final language = progress.language;
    final result = searchCurriculum(
      curriculum: curriculum,
      index: index,
      query: query,
      language: language,
    );
    final theme = Theme.of(context);

    if (result.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Nichts gefunden. Versuch es mit einem anderen Begriff.',
              textAlign: TextAlign.center),
        ),
      );
    }

    String where(CurriculumModule m) => [
          curriculum.stage(m.stage).title,
          m.subject,
          if (m.isLanguageSpecific) curriculum.languageTitle(language),
        ].join(' · ');

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (result.modules.isNotEmpty) ...[
          Text('Module (${result.modules.length})',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final hit in result.modules.take(20))
            Builder(builder: (context) {
              final m = hit.module;
              final content = m.contentFor(language);
              final available = content?.isAvailable ?? false;
              final passed = content != null && progress.isExamPassed(content.id);
              return Card(
                child: ListTile(
                  enabled: available,
                  leading: passed
                      ? const Icon(Icons.workspace_premium, color: Colors.amber)
                      : Icon(subjectIcon(curriculum.subject(m.subject).icon)),
                  title: Text(m.titleFor(language)),
                  subtitle: Text(
                      '${where(m)}\n${available ? m.description : 'Bald verfügbar'}'),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () {
                    final ctx = ChapterContext.of(curriculum, m, language);
                    if (ctx == null) return;
                    Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => ChapterScreen(chapter: ctx),
                    ));
                  },
                ),
              );
            }),
          const SizedBox(height: 16),
        ],
        if (result.lessons.isNotEmpty) ...[
          Text('Lektionen (${result.lessons.length})',
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final hit in result.lessons)
            Card(
              child: ListTile(
                leading: progress.isLessonCompleted(hit.entry.path)
                    ? const Icon(Icons.check_circle, color: Colors.green)
                    : const Icon(Icons.menu_book),
                title: Text(hit.entry.title),
                subtitle: Text(
                    '${where(hit.module)} · ${hit.module.titleFor(language)}\n'
                    '${hit.entry.summary}'),
                isThreeLine: true,
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final lesson = await AppServices.of(context)
                      .repository
                      .loadLesson(hit.entry.path);
                  if (!context.mounted) return;
                  Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) =>
                        LessonScreen(lesson: lesson, lessonPath: hit.entry.path),
                  ));
                },
              ),
            ),
        ],
      ],
    );
  }
}
