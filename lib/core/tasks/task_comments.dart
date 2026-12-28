import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/api_client.dart';
import '../api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../db/database.dart';
import '../providers.dart';

/// A comment on a task, as the server keeps it.
class TaskComment {
  const TaskComment({
    required this.id,
    required this.userId,
    required this.text,
    required this.createdAt,
    this.updatedAt,
    this.authorName,
  });

  factory TaskComment.fromJson(Map<String, dynamic> json) => TaskComment(
    id: json['id'] as int,
    userId: json['user_id'] as int?,
    text: json['comment'] as String? ?? '',
    createdAt: _moment(json['created_at']) ?? DateTime.now(),
    updatedAt: _moment(json['updated_at']),
    authorName: json['author_name'] as String?,
  );

  final int id;

  /// `null` where the account is gone.
  final int? userId;
  final String text;
  final DateTime createdAt;

  /// Set once somebody changed the text.
  final DateTime? updatedAt;
  final String? authorName;
}

DateTime? _moment(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toLocal() : null;

enum TaskCommentFailure {
  /// No answer from the server.
  offline,

  /// The task is gone or no longer visible to the person.
  taskGone,

  /// The comment is gone.
  commentGone,

  /// Not the person's own comment.
  notAllowed,

  /// The device is signed out.
  ended,

  /// Refused for another reason; the server's text is the detail.
  refused,
}

class TaskCommentException implements Exception {
  const TaskCommentException(this.failure, [this.detail]);

  final TaskCommentFailure failure;
  final String? detail;

  @override
  String toString() => 'TaskCommentException(${failure.name}, $detail)';
}

/// The comments of a task on the server. Only with a connection: they are
/// neither kept on the device nor queued.
class TaskComments {
  TaskComments(this._ref);

  final Ref _ref;

  /// The comments of the task with [taskId] on the server, oldest first.
  Future<List<TaskComment>> list(int taskId) async {
    final answer = await _call((api) => api.get('/tasks/$taskId/comments'));
    final data = answer is Map<String, dynamic> ? answer['data'] : null;
    return [
      if (data is List)
        for (final item in data.whereType<Map<String, dynamic>>())
          TaskComment.fromJson(item),
    ];
  }

  /// Writes [text]; the same [key] with the same text is carried out once.
  Future<void> add(int taskId, String text, {String? key}) => _call(
    (api) => api.post(
      '/tasks/$taskId/comments',
      body: {'comment': text.trim()},
      idempotencyKey: key,
    ),
  );

  Future<void> edit(int taskId, int commentId, String text) => _call(
    (api) => api.patch(
      '/tasks/$taskId/comments/$commentId',
      body: {'comment': text.trim()},
    ),
  );

  /// A comment that is already gone counts as removed.
  Future<void> remove(int taskId, int commentId) async {
    try {
      await _call((api) => api.delete('/tasks/$taskId/comments/$commentId'));
    } on TaskCommentException catch (e) {
      if (e.failure != TaskCommentFailure.commentGone) rethrow;
    }
  }

  Future<dynamic> _call(Future<dynamic> Function(ApiClient api) send) async {
    final api = _ref.read(apiClientProvider);
    if (api == null) throw const TaskCommentException(TaskCommentFailure.ended);
    try {
      return await send(api);
    } on ApiException catch (e) {
      if (e.kind == ApiErrorKind.unauthorized) {
        // The server no longer knows this device: back to the sign-in.
        await _ref.read(authProvider.notifier).sessionEnded();
        throw const TaskCommentException(TaskCommentFailure.ended);
      }
      if (e.isTransient) {
        throw const TaskCommentException(TaskCommentFailure.offline);
      }
      throw switch (e.reason) {
        'tasks_task_not_found' => const TaskCommentException(
          TaskCommentFailure.taskGone,
        ),
        'tasks_comment_not_found' => const TaskCommentException(
          TaskCommentFailure.commentGone,
        ),
        _ when e.kind == ApiErrorKind.forbidden => const TaskCommentException(
          TaskCommentFailure.notAllowed,
        ),
        _ when e.kind == ApiErrorKind.notFound => const TaskCommentException(
          TaskCommentFailure.taskGone,
        ),
        _ => TaskCommentException(TaskCommentFailure.refused, e.message),
      };
    }
  }
}

final taskCommentsProvider = Provider<TaskComments>(TaskComments.new);

/// A piece of a comment: plain text, or the mention of [member].
typedef MentionPart = ({String text, MemberRow? member});

final _wordChar = RegExp(r'[\p{L}\p{N}_]', unicode: true);

/// Splits [text] into plain text and mentions of [members], as the web app
/// reads them (`splitMentions` in `public/utils/mentions.js`): `@` with no
/// word character before it, the longest name that follows, whatever the
/// case, and no word character after it.
List<MentionPart> splitMentions(String text, List<MemberRow> members) {
  final names = [...members.where((m) => m.displayName.isNotEmpty)]
    ..sort((a, b) => b.displayName.length.compareTo(a.displayName.length));
  final parts = <MentionPart>[];
  final plain = StringBuffer();
  var i = 0;
  while (i < text.length) {
    final atStart = i == 0 || !_wordChar.hasMatch(text[i - 1]);
    final member = text[i] == '@' && atStart
        ? names.where((m) => _namedAt(text, i + 1, m.displayName)).firstOrNull
        : null;
    if (member == null) {
      plain.write(text[i]);
      i += 1;
      continue;
    }
    if (plain.isNotEmpty) {
      parts.add((text: plain.toString(), member: null));
      plain.clear();
    }
    final end = i + 1 + member.displayName.length;
    parts.add((text: text.substring(i, end), member: member));
    i = end;
  }
  if (plain.isNotEmpty) parts.add((text: plain.toString(), member: null));
  return parts;
}

bool _namedAt(String text, int at, String name) {
  if (text.length < at + name.length) return false;
  if (text.substring(at, at + name.length).toLowerCase() !=
      name.toLowerCase()) {
    return false;
  }
  final after = at + name.length;
  return after == text.length || !_wordChar.hasMatch(text[after]);
}

/// The mention being typed where the cursor is at [cursor]: where its `@`
/// stands and what follows it so far. `null` where none is being typed.
({int at, String typed})? mentionAt(String text, int cursor) {
  if (cursor < 0 || cursor > text.length) return null;
  final before = text.substring(0, cursor);
  final at = before.lastIndexOf('@');
  if (at < 0) return null;
  if (at > 0 && _wordChar.hasMatch(text[at - 1])) return null;
  final typed = before.substring(at + 1);
  // A name may hold a space, a line break ends the search.
  if (typed.contains('\n') || typed.length > 40) return null;
  return (at: at, typed: typed);
}

/// The members whose name starts with what is [typed] after an `@`.
List<MemberRow> mentionChoices(String typed, List<MemberRow> members) => [
  for (final m in members)
    if (m.displayName.toLowerCase().startsWith(typed.toLowerCase())) m,
];

/// [text] with the mention typed at [at] up to [cursor] replaced by
/// [member]'s name and a space after it, unless a space or a sign already
/// follows. Returns the text and where the cursor goes.
({String text, int cursor}) insertMention(
  String text,
  int at,
  int cursor,
  MemberRow member,
) {
  // What still belongs to the started name right of the cursor goes too.
  var end = cursor;
  while (end < text.length && _wordChar.hasMatch(text[end])) {
    end += 1;
  }
  final name = '@${member.displayName}';
  final follows = end < text.length ? text[end] : '';
  final space = follows.isEmpty || _wordChar.hasMatch(follows) ? ' ' : '';
  final result = text.substring(0, at) + name + space + text.substring(end);
  return (text: result, cursor: at + name.length + space.length);
}
