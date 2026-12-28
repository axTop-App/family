import 'package:flutter_test/flutter_test.dart';
import 'package:yuvomi_mobile/core/documents/document_draft.dart';
import 'package:yuvomi_mobile/core/documents/documents.dart';

/// What the form of a document sends, and what the app checks before.
void main() {
  final police = HouseholdDocument.fromRow({
    'id': 1,
    'name': 'Haftpflicht Police',
    'original_name': 'police.pdf',
    'description': 'Nummer HV-99',
    'category': 'insurance',
    'visibility': 'restricted',
    'allowed_member_ids': [4, 3],
    'folder_id': 2,
    'expires_at': '2027-03-01',
    'expiry_reminder_days': 14,
    'subject_user_id': 4,
    'created_by': 1,
    'status': 'active',
  })!;

  DocumentDraft change(
    DocumentDraft d, {
    String? name,
    String? description,
    String? category,
    int? Function()? folderId,
    int? Function()? subjectId,
    String? visibility,
    List<int>? memberIds,
    DateTime? Function()? expiresAt,
    int? Function()? reminderDays,
  }) => DocumentDraft(
    name: name ?? d.name,
    description: description ?? d.description,
    category: category ?? d.category,
    folderId: folderId == null ? d.folderId : folderId(),
    subjectId: subjectId == null ? d.subjectId : subjectId(),
    visibility: visibility ?? d.visibility,
    memberIds: memberIds ?? d.memberIds,
    expiresAt: expiresAt == null ? d.expiresAt : expiresAt(),
    reminderDays: reminderDays == null ? d.reminderDays : reminderDays(),
  );

  group('uploading', () {
    test('sends what is set and leaves out what is not', () {
      expect(documentUploadFields(const DocumentDraft(name: 'Scan')), {
        'category': 'other',
        'visibility': 'family',
      });
      expect(
        documentUploadFields(
          DocumentDraft(
            name: 'Police',
            description: ' Nummer HV-99 ',
            category: 'insurance',
            folderId: 2,
            subjectId: 4,
            visibility: 'restricted',
            memberIds: const [4, 3, 4],
            expiresAt: DateTime.utc(2027, 3, 1),
            reminderDays: 14,
          ),
        ),
        {
          'description': 'Nummer HV-99',
          'category': 'insurance',
          'visibility': 'restricted',
          'allowed_member_ids': [3, 4],
          'folder_id': 2,
          'subject_user_id': 4,
          'expires_at': '2027-03-01',
          'expiry_reminder_days': 14,
        },
      );
    });

    test('days without a day to run out are not sent, and members only '
        'for a restricted document', () {
      final fields = documentUploadFields(
        const DocumentDraft(name: 'Scan', memberIds: [4], reminderDays: 7),
      );

      expect(fields.containsKey('expiry_reminder_days'), isFalse);
      expect(fields.containsKey('allowed_member_ids'), isFalse);
    });
  });

  group('changing', () {
    final draft = DocumentDraft.of(police);

    test('sends nothing where nothing changed', () {
      expect(documentChanges(draft, police), isEmpty);
    });

    test('a new name goes alone, with the members the server asks for', () {
      expect(documentChanges(change(draft, name: ' Mietvertrag '), police), {
        'name': 'Mietvertrag',
        'allowed_member_ids': [3, 4],
      });
    });

    test('what is emptied goes as nothing', () {
      expect(
        documentChanges(
          change(
            draft,
            description: '  ',
            folderId: () => null,
            subjectId: () => null,
          ),
          police,
        ),
        {
          'description': null,
          'folder_id': null,
          'subject_user_id': null,
          'allowed_member_ids': [3, 4],
        },
      );
    });

    test('without the day it runs out the days before go too', () {
      expect(documentChanges(change(draft, expiresAt: () => null), police), {
        'expires_at': null,
        'expiry_reminder_days': null,
        'allowed_member_ids': [3, 4],
      });
    });

    test('for the household the members are let go of', () {
      expect(documentChanges(change(draft, visibility: 'family'), police), {
        'visibility': 'family',
        'allowed_member_ids': <int>[],
      });
    });

    test('other members alone are a change', () {
      expect(documentChanges(change(draft, memberIds: [3]), police), {
        'allowed_member_ids': [3],
      });
    });

    test('days the server kept without a day to run out are let go of '
        'when one is set and the form shows none', () {
      final odd = HouseholdDocument.fromRow({
        'id': 2,
        'name': 'Scan',
        'original_name': 'scan.pdf',
        'expiry_reminder_days': 14,
      })!;
      final draft = DocumentDraft.of(odd);

      expect(
        documentChanges(
          DocumentDraft(name: draft.name, expiresAt: DateTime.utc(2027, 3, 1)),
          odd,
        ),
        {
          'expires_at': '2027-03-01',
          'expiry_reminder_days': null,
          'allowed_member_ids': <int>[],
        },
      );
    });

    test('days the server keeps without a day to run out are left '
        'alone', () {
      final odd = HouseholdDocument.fromRow({
        'id': 2,
        'name': 'Scan',
        'original_name': 'scan.pdf',
        'expiry_reminder_days': 7,
      })!;

      expect(documentChanges(DocumentDraft.of(odd), odd), isEmpty);
    });
  });

  group('before sending', () {
    test('names what the server would refuse', () {
      expect(
        const DocumentDraft(name: ' ').fault,
        DocumentDraftFault.nameMissing,
      );
      expect(
        DocumentDraft(name: 'x' * 201).fault,
        DocumentDraftFault.nameTooLong,
      );
      expect(
        DocumentDraft(name: 'x', description: 'd' * 5001).fault,
        DocumentDraftFault.descriptionTooLong,
      );
      expect(
        const DocumentDraft(name: 'x', visibility: 'restricted').fault,
        DocumentDraftFault.nobodyChosen,
      );
      expect(
        const DocumentDraft(
          name: 'x',
          visibility: 'restricted',
          memberIds: [4],
        ).fault,
        isNull,
      );
    });
  });

  group('who may manage a document', () {
    test('who uploaded it, with the right to write', () {
      expect(mayManageDocument(police, userId: 1, access: 'write'), isTrue);
      expect(mayManageDocument(police, userId: 4, access: 'write'), isFalse);
      expect(mayManageDocument(police, userId: 1, access: 'read'), isFalse);
      expect(mayManageDocument(police, userId: null, access: 'write'), isFalse);
    });
  });
}
