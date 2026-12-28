// What the form of a document holds, what the app checks before it sends
// it, and what the server gets.

import '../areas/day_keys.dart';
import 'documents.dart';

/// The limits of the server.
const documentNameMax = 200;
const documentDescriptionMax = 5000;

/// The categories the server knows.
const documentCategories = [
  'medical',
  'school',
  'identity',
  'insurance',
  'finance',
  'home',
  'vehicle',
  'legal',
  'travel',
  'pets',
  'warranty',
  'taxes',
  'work',
  'other',
];

/// How many days before a document runs out the app offers to be reminded.
const documentReminderChoices = [0, 7, 14, 30, 60, 90];

/// Why the app does not send a draft.
enum DocumentDraftFault {
  nameMissing,
  nameTooLong,
  descriptionTooLong,

  /// For chosen members only, and nobody is chosen.
  nobodyChosen,
}

class DocumentDraft {
  const DocumentDraft({
    this.name = '',
    this.description = '',
    this.category = 'other',
    this.folderId,
    this.subjectId,
    this.visibility = 'family',
    this.memberIds = const [],
    this.expiresAt,
    this.reminderDays,
  });

  /// What the form shows of [document].
  factory DocumentDraft.of(HouseholdDocument document) => DocumentDraft(
    name: document.name,
    description: document.description ?? '',
    category: document.category,
    folderId: document.folderId,
    subjectId: document.subjectId,
    visibility: document.visibility,
    memberIds: document.allowedMemberIds,
    expiresAt: document.expiresAt,
    reminderDays: document.reminderDays,
  );

  /// The same in the folder [folderId], or in none.
  DocumentDraft inFolder(int? folderId) => DocumentDraft(
    name: name,
    description: description,
    category: category,
    folderId: folderId,
    subjectId: subjectId,
    visibility: visibility,
    memberIds: memberIds,
    expiresAt: expiresAt,
    reminderDays: reminderDays,
  );

  final String name;
  final String description;
  final String category;
  final int? folderId;

  /// Whom the document is about.
  final int? subjectId;

  /// `family`, `restricted` or `private`.
  final String visibility;

  /// Who sees it besides the person who uploads it, where [visibility] is
  /// `restricted`.
  final List<int> memberIds;

  /// UTC midnight.
  final DateTime? expiresAt;

  /// Days before [expiresAt] on which the server reminds; `null` for not
  /// at all.
  final int? reminderDays;

  /// The members as they are sent: only where they count, in one order.
  List<int> get sentMembers =>
      visibility == 'restricted' ? ([...memberIds.toSet()]..sort()) : const [];

  /// The days as they are sent: without a day to run out there are none.
  int? get sentReminder => expiresAt == null ? null : reminderDays;

  String? get sentExpiry => switch (expiresAt) {
    null => null,
    final day => dayKey(day),
  };

  /// The first thing the server would not take, or `null`.
  DocumentDraftFault? get fault {
    final name = this.name.trim();
    if (name.isEmpty) return DocumentDraftFault.nameMissing;
    if (name.length > documentNameMax) return DocumentDraftFault.nameTooLong;
    return sharedFault;
  }

  /// The first thing the server would not take of what several files
  /// share: everything but the name, which each has of its own.
  DocumentDraftFault? get sharedFault {
    if (description.trim().length > documentDescriptionMax) {
      return DocumentDraftFault.descriptionTooLong;
    }
    if (visibility == 'restricted' && sentMembers.isEmpty) {
      return DocumentDraftFault.nobodyChosen;
    }
    return null;
  }

  /// Tells two drafts apart that would be sent differently.
  String get print => [
    name.trim(),
    description.trim(),
    category,
    folderId ?? '',
    subjectId ?? '',
    visibility,
    sentMembers.join(','),
    sentExpiry ?? '',
    sentReminder ?? '',
  ].join('\u0000');
}

String? _orNull(String text) => text.trim().isEmpty ? null : text.trim();

/// What goes along with a new file besides its name: what [draft] sets.
Map<String, dynamic> documentUploadFields(DocumentDraft draft) => {
  'description': ?_orNull(draft.description),
  'category': draft.category,
  'visibility': draft.visibility,
  if (draft.visibility == 'restricted') 'allowed_member_ids': draft.sentMembers,
  'folder_id': ?draft.folderId,
  'subject_user_id': ?draft.subjectId,
  'expires_at': ?draft.sentExpiry,
  'expiry_reminder_days': ?draft.sentReminder,
};

/// What the server gets to write [draft] over [over]: what the person
/// changed, emptied fields as `null`. Empty where nothing changed.
///
/// The server asks for the members of a restricted document with every
/// change and replaces them, so they always go along with one.
Map<String, dynamic> documentChanges(
  DocumentDraft draft,
  HouseholdDocument over,
) {
  final before = DocumentDraft.of(over);
  final body = <String, dynamic>{
    if (draft.name.trim() != before.name.trim()) 'name': draft.name.trim(),
    if (draft.description.trim() != before.description.trim())
      'description': _orNull(draft.description),
    if (draft.category != before.category) 'category': draft.category,
    if (draft.folderId != before.folderId) 'folder_id': draft.folderId,
    if (draft.subjectId != before.subjectId) 'subject_user_id': draft.subjectId,
    if (draft.visibility != before.visibility) 'visibility': draft.visibility,
    if (draft.sentExpiry != before.sentExpiry) 'expires_at': draft.sentExpiry,
    // With a day to run out, the days the server holds count, also those
    // it kept from a time without one; the form shows none of those.
    if (draft.sentReminder !=
        (draft.expiresAt == null ? before.sentReminder : over.reminderDays))
      'expiry_reminder_days': draft.sentReminder,
  };
  final members = draft.sentMembers;
  if (body.isEmpty && members.join(',') == before.sentMembers.join(',')) {
    return const {};
  }
  return {...body, 'allowed_member_ids': members};
}
