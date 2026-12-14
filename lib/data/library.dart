import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../gemini/client.dart';
import '../l10n.dart';

final _random = Random.secure();

String newId() =>
    '${DateTime.now().toUtc().microsecondsSinceEpoch.toRadixString(36)}-'
    '${_random.nextInt(1 << 32).toRadixString(36)}';

class Flashcard {
  Flashcard(this.front, this.back, {DateTime? due, this.interval = 0, this.ease = 2.5})
    : due = due ?? DateTime.now().toUtc();

  Flashcard.fromJson(Map<String, dynamic> j)
    : this(
        j['front'] as String,
        j['back'] as String,
        due: DateTime.parse(j['due'] as String),
        interval: j['interval'] as int,
        ease: (j['ease'] as num).toDouble(),
      );

  String front;
  String back;
  DateTime due;
  int interval; // giorni
  double ease;

  bool isDue(DateTime now) => !due.isAfter(now);

  /// Ripetizione spaziata: [grade] 0 sbagliata, 1 difficile, 2 giusta.
  void review(int grade, DateTime now) {
    if (grade == 0) {
      interval = 0;
      ease = max(1.3, ease - 0.2);
      due = now.add(const Duration(minutes: 10));
      return;
    }
    if (grade == 1) {
      interval = max(1, (interval * 1.2).round());
      ease = max(1.3, ease - 0.15);
    } else {
      interval = switch (interval) {
        0 => 1,
        1 => 3,
        _ => (interval * ease).round(),
      };
    }
    due = now.add(Duration(days: interval));
  }

  Map<String, dynamic> toJson() => {
    'front': front,
    'back': back,
    'due': due.toIso8601String(),
    'interval': interval,
    'ease': ease,
  };
}

/// L'opzione indicata come giusta, anche se il modello la scrive un po' diversa
/// (maiuscole, punto finale, "B)").
String? _option(String answer, List<String> options) {
  if (options.contains(answer)) return answer;
  String plain(String s) => s
      .trim()
      .toLowerCase()
      .replaceFirst(RegExp(r'^[a-d][).:]\s+'), '')
      .replaceFirst(RegExp(r'[\s.;]+$'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final same = options.where((o) => plain(o) == plain(answer)).firstOrNull;
  if (same != null) return same;
  final letter = RegExp(r'^[a-d](?=[).]?$)').stringMatch(answer.trim().toLowerCase());
  final i = letter == null ? -1 : letter.codeUnitAt(0) - 'a'.codeUnitAt(0);
  return i >= 0 && i < options.length ? options[i] : null;
}

class QuizItem {
  /// Una scelta multipla la cui risposta non è tra le opzioni diventa una domanda
  /// aperta, invece di risultare sempre sbagliata.
  QuizItem(this.question, String answer, [List<String> options = const []])
    : answer = _option(answer, options) ?? answer,
      options = _option(answer, options) == null ? const [] : options;

  QuizItem.fromJson(Map<String, dynamic> j)
    : this(j['question'] as String, j['answer'] as String, (j['options'] as List).cast<String>());

  final String question;
  final String answer;

  /// Vuoto per le domande a risposta aperta.
  final List<String> options;

  Map<String, dynamic> toJson() => {'question': question, 'answer': answer, 'options': options};
}

class StudyResult {
  StudyResult(this.kind, this.score, this.report, [DateTime? date])
    : date = date ?? DateTime.now().toUtc();

  StudyResult.fromJson(Map<String, dynamic> j)
    : this(
        j['kind'] as String,
        (j['score'] as num).toDouble(),
        j['report'] as String,
        DateTime.parse(j['date'] as String),
      );

  final String kind;
  final double score; // in decimi
  final String report; // markdown
  final DateTime date;

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'score': score,
    'report': report,
    'date': date.toIso8601String(),
  };
}

/// Gli id diventano nomi di file: un backup manomesso non deve uscire dalla cartella.
String _checkedId(Object? id) {
  if (id is! String || !RegExp(r'^[a-z0-9-]{1,64}$').hasMatch(id)) {
    throw const FormatException('id non valido');
  }
  return id;
}

/// Una battuta di una conversazione.
class Turn {
  Turn(this.text, {required this.mine, this.markdown = false});

  Turn.fromJson(Map<String, dynamic> j)
    : this(j['text'] as String, mine: j['mine'] as bool, markdown: j['web'] as bool);

  String text;
  final bool mine;

  /// Testo formattato (ricerche sul web e risposte scritte).
  final bool markdown;

  Map<String, dynamic> toJson() => {'text': text, 'mine': mine, 'web': markdown};
}

/// Una conversazione a voce conclusa o in corso.
class Chat {
  Chat(this.title, this.kind, this.turns, {String? id, DateTime? date, this.docId})
    : id = id ?? newId(),
      date = date ?? DateTime.now().toUtc();

  Chat.fromJson(Map<String, dynamic> j)
    : this(
        j['title'] as String,
        j['kind'] as String,
        [for (final t in j['turns'] as List) Turn.fromJson(t as Map<String, dynamic>)],
        id: _checkedId(j['id']),
        date: DateTime.parse(j['date'] as String),
        docId: j['docId'] as String?,
      );

  final String id;

  /// Il materiale di una chat scritta.
  final String? docId;
  final String title;
  final String kind;
  final List<Turn> turns;
  final DateTime date;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind,
    'date': date.toIso8601String(),
    'turns': [for (final t in turns) t.toJson()],
    'docId': ?docId,
  };
}

/// Un nodo di una mappa o di uno schema; la radice è la mappa intera.
class MapNode {
  MapNode(this.text, [List<MapNode>? children]) : children = children ?? [];

  MapNode.fromJson(Map<String, dynamic> j)
    : this(j['text'] as String, [
        for (final c in j['children'] as List) MapNode.fromJson(c as Map<String, dynamic>),
      ]);

  String text;
  List<MapNode> children;

  /// Il nodo e tutti i suoi rami, con la profondità, dall'alto in basso.
  Iterable<(MapNode, int)> walk([int depth = 0]) sync* {
    yield (this, depth);
    for (final child in children) {
      yield* child.walk(depth + 1);
    }
  }

  int get size => walk().length;

  MapNode? parentOf(MapNode node) =>
      walk().map((n) => n.$1).where((n) => n.children.contains(node)).firstOrNull;

  /// Cambia il contenuto restando lo stesso oggetto.
  void replaceWith(MapNode other) {
    text = other.text;
    children = other.children;
  }

  Map<String, dynamic> toJson() => {
    'text': text,
    'children': [for (final c in children) c.toJson()],
  };
}

/// Un materiale di studio con tutto ciò che ne deriva.
class StudyDoc {
  StudyDoc({
    String? id,
    required this.title,
    this.subject = '',
    this.text = '',
    this.summary = '',
    List<Flashcard>? cards,
    List<QuizItem>? quiz,
    List<StudyResult>? results,
    DateTime? updatedAt,
    List<MapNode>? maps,
    this.exam,
  }) : id = id ?? newId(),
       maps = maps ?? [],
       cards = cards ?? [],
       quiz = quiz ?? [],
       results = results ?? [],
       updatedAt = updatedAt ?? DateTime.now().toUtc();

  factory StudyDoc.fromJson(Map<String, dynamic> j) {
    final id = _checkedId(j['id']);
    List<T> list<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final e in j[key] as List) read(e as Map<String, dynamic>),
    ];
    return StudyDoc(
      id: id,
      title: j['title'] as String,
      subject: j['subject'] as String,
      text: j['text'] as String,
      summary: j['summary'] as String,
      cards: list('cards', Flashcard.fromJson),
      quiz: list('quiz', QuizItem.fromJson),
      results: list('results', StudyResult.fromJson),
      updatedAt: DateTime.parse(j['updatedAt'] as String),
      // Assenti nei dati salvati dalle versioni precedenti.
      maps: j['maps'] == null ? null : list('maps', MapNode.fromJson),
      exam: j['exam'] == null ? null : DateTime.parse(j['exam'] as String),
    );
  }

  final String id;
  String title;
  String subject;
  String text;
  String summary;
  List<Flashcard> cards;
  List<QuizItem> quiz;
  List<StudyResult> results;
  DateTime updatedAt;
  List<MapNode> maps;

  /// Giorno dell'esame (mezzanotte UTC, conta solo la data).
  DateTime? exam;

  /// Aggiunge materiale in coda. Un riassunto del solo pezzo nuovo non viene
  /// spacciato per il riassunto di tutto.
  void append(String more, [String moreSummary = '']) {
    String join(String a, String b) => [a, b].where((s) => s.isNotEmpty).join('\n\n');
    if (text.isEmpty || (summary.isNotEmpty && moreSummary.isNotEmpty)) {
      summary = join(summary, moreSummary);
    }
    text = join(text, more);
  }

  List<Flashcard> dueCards(DateTime now) => [
    for (final c in cards)
      if (c.isDue(now)) c,
  ];

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subject': subject,
    'text': text,
    'summary': summary,
    'cards': [for (final c in cards) c.toJson()],
    'quiz': [for (final q in quiz) q.toJson()],
    'results': [for (final r in results) r.toJson()],
    'updatedAt': updatedAt.toIso8601String(),
    'maps': [for (final m in maps) m.toJson()],
    'exam': ?exam?.toIso8601String(),
  };
}

/// Archivio locale: un file JSON per materiale o conversazione, scritto in modo atomico.
class Library extends ChangeNotifier {
  Library(this.root);

  final Directory root;
  final _docs = <String, StudyDoc>{};
  final _chats = <String, Chat>{};

  /// Eliminati in questa sessione: un salvataggio in ritardo non li fa tornare.
  final _deleted = <String>{};
  Future<void> _writing = Future.value();

  /// File che non è stato possibile leggere (restano su disco).
  int damaged = 0;

  Directory folder(String name) => Directory('${root.path}/$name');
  File _file(String id) => File('${folder('docs').path}/$id.json');
  File _chatFile(String id) => File('${folder('chats').path}/$id.json');

  List<StudyDoc> get docs =>
      _docs.values.toList()..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

  StudyDoc? operator [](String id) => _docs[id];

  List<Chat> get chats => _chats.values.toList()..sort((a, b) => b.date.compareTo(a.date));

  Future<void> load() async {
    await _load('docs', (j) {
      final doc = StudyDoc.fromJson(j);
      _docs[doc.id] = doc;
    });
    await _load('chats', (j) {
      final chat = Chat.fromJson(j);
      _chats[chat.id] = chat;
    });
    notifyListeners();
  }

  Future<void> _load(String name, void Function(Map<String, dynamic>) add) async {
    await folder(name).create(recursive: true);
    await for (final entry in folder(name).list()) {
      if (entry is! File || !entry.path.endsWith('.json')) continue;
      try {
        add(jsonDecode(await entry.readAsString()) as Map<String, dynamic>);
      } catch (_) {
        damaged++;
      }
    }
  }

  Future<void> save(StudyDoc doc, {bool touch = true}) {
    if (_deleted.contains(doc.id)) return Future.value();
    if (touch) doc.updatedAt = DateTime.now().toUtc();
    _docs[doc.id] = doc;
    notifyListeners();
    return _write(_file(doc.id), doc.toJson());
  }

  Future<void> saveChat(Chat chat) {
    _chats[chat.id] = chat;
    notifyListeners();
    return _write(_chatFile(chat.id), chat.toJson());
  }

  Future<void> deleteChat(String id) async {
    _chats.remove(id);
    notifyListeners();
    await _writing;
    if (await _chatFile(id).exists()) await _chatFile(id).delete();
  }

  /// Scritture una alla volta, tramite un file temporaneo.
  Future<void> _write(File file, Map<String, dynamic> content) {
    final json = jsonEncode(content);
    final write = _writing.then((_) async {
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(json, flush: true);
      await temp.rename(file.path);
    });
    _writing = write.catchError((_) {});
    return write;
  }

  Future<void> delete(String id) async {
    _deleted.add(id);
    _docs.remove(id);
    notifyListeners();
    await _writing;
    for (final entity in <FileSystemEntity>[
      _file(id),
      File('${folder('index').path}/$id.json'),
      folder('lectures/$id'),
      folder('tts/$id'),
    ]) {
      if (await entity.exists()) await entity.delete(recursive: true);
    }
  }

  String exportJson() => _backup(docs, chats);

  static String _backup(List<StudyDoc> docs, [List<Chat> chats = const []]) => jsonEncode({
    'app': 'ripasso',
    'version': 1,
    'docs': [for (final d in docs) d.toJson()],
    'chats': [for (final c in chats) c.toJson()],
  });

  /// Il file da dare a un compagno: mappe, flashcard, quiz e, con [withText],
  /// testo e riassunto. Mai voti, chat, esame o scadenze. Ha un id nuovo, così
  /// non sovrascrive nulla.
  static String shareJson(StudyDoc doc, {bool withText = false}) => _backup([
    StudyDoc(
      title: doc.title,
      subject: doc.subject,
      text: withText ? doc.text : '',
      summary: withText ? doc.summary : '',
      cards: [for (final c in doc.cards) Flashcard(c.front, c.back)],
      quiz: doc.quiz,
      maps: doc.maps,
    ),
  ]);

  /// Unisce un backup: a parità di id vince il più recente. Restituisce
  /// quanti materiali sono stati aggiunti o aggiornati. Le conversazioni si
  /// uniscono tenendo, a parità di id, la più lunga. Con [onlyNew] (file ricevuto
  /// da altri) si aggiungono solo materiali nuovi: nulla di proprio viene toccato.
  Future<int> importJson(String source, {bool onlyNew = false}) async {
    final List<StudyDoc> incoming;
    final List<Chat> talks;
    try {
      final json = jsonDecode(source) as Map<String, dynamic>;
      if (json['app'] != 'ripasso' || json['version'] != 1) throw const FormatException();
      incoming = [
        for (final d in json['docs'] as List) StudyDoc.fromJson(d as Map<String, dynamic>),
      ];
      // Assenti nei backup precedenti.
      talks = [
        for (final c in json['chats'] as List? ?? const [])
          Chat.fromJson(c as Map<String, dynamic>),
      ];
    } catch (_) {
      throw AppException(
        tr(
          'Il file non è un backup di Studiando valido.',
          'This file is not a valid Studiando backup.',
        ),
      );
    }
    var changed = 0;
    for (final doc in incoming) {
      final current = _docs[doc.id];
      if (current != null && (onlyNew || !doc.updatedAt.isAfter(current.updatedAt))) continue;
      _deleted.remove(doc.id);
      await save(doc, touch: false);
      changed++;
    }
    for (final chat in onlyNew ? const <Chat>[] : talks) {
      if (chat.turns.length > (_chats[chat.id]?.turns.length ?? -1)) await saveChat(chat);
    }
    return changed;
  }
}
