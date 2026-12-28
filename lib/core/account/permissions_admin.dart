import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'own_account.dart';

/// The levels of a module, of a widget and of a further right.
const moduleLevels = ['none', 'read', 'write'];
const switchLevels = ['none', 'allow'];

/// A module of the web app as the catalog names it.
class PermissionModule {
  const PermissionModule({required this.key, this.label});

  final String key;

  /// The catalog's own name, for a module the app does not know.
  final String? label;
}

/// A widget of the overview; [module] is `null` for one of its own.
class PermissionWidget {
  const PermissionWidget({required this.id, this.module, this.label});

  final String id;
  final String? module;
  final String? label;
}

/// A further right inside a module, with the level it has by default.
class PermissionCapability {
  const PermissionCapability({
    required this.key,
    required this.module,
    required this.fallback,
  });

  final String key;
  final String module;

  /// `allow` or `none` where neither role nor member says otherwise.
  final String fallback;
}

/// A member as the catalog lists it.
class PermissionMember {
  const PermissionMember({
    required this.id,
    required this.name,
    required this.familyRole,
    required this.admin,
  });

  final int id;
  final String name;
  final String familyRole;
  final bool admin;
}

/// What a set of rights holds: only what differs, by module, widget and
/// further right.
class Rights {
  const Rights({
    this.modules = const {},
    this.widgets = const {},
    this.capabilities = const {},
  });

  static Rights of(Object? data) {
    Map<String, String> map(Object? value) => {
      if (value is Map)
        for (final entry in value.entries)
          if (entry.value is String) '${entry.key}': entry.value as String,
    };
    final body = data is Map ? data : const {};
    return Rights(
      modules: map(body['modules']),
      widgets: map(body['widgets']),
      capabilities: map(body['capabilities']),
    );
  }

  final Map<String, String> modules;
  final Map<String, String> widgets;
  final Map<String, String> capabilities;

  bool get isEmpty =>
      modules.isEmpty && widgets.isEmpty && capabilities.isEmpty;

  /// The rights with [key] of [kind] set to [level]; `null` takes it away.
  Rights changed(RightKind kind, String key, String? level) {
    Map<String, String> next(Map<String, String> before) {
      final after = {...before};
      if (level == null) {
        after.remove(key);
      } else {
        after[key] = level;
      }
      return after;
    }

    return switch (kind) {
      RightKind.module => Rights(
        modules: next(modules),
        widgets: widgets,
        capabilities: capabilities,
      ),
      RightKind.widget => Rights(
        modules: modules,
        widgets: next(widgets),
        capabilities: capabilities,
      ),
      RightKind.capability => Rights(
        modules: modules,
        widgets: widgets,
        capabilities: next(capabilities),
      ),
    };
  }

  String? levelAt(RightKind kind, String key) => switch (kind) {
    RightKind.module => modules[key],
    RightKind.widget => widgets[key],
    RightKind.capability => capabilities[key],
  };

  /// All three fields: the server keeps the further rights where the field
  /// is missing.
  Map<String, Object?> get body => {
    'modules': modules,
    'widgets': widgets,
    'capabilities': capabilities,
  };
}

enum RightKind { module, widget, capability }

/// What `GET /permissions/catalog` names.
class PermissionCatalog {
  const PermissionCatalog({
    required this.modules,
    required this.widgets,
    required this.capabilities,
    required this.roles,
    required this.members,
    required this.childStart,
  });

  static PermissionCatalog of(Object? answer) {
    final data = answer is Map && answer['data'] is Map
        ? answer['data'] as Map
        : const {};
    List<Map> rows(String key) => [
      if (data[key] case final List list)
        for (final row in list)
          if (row is Map) row,
    ];
    String? text(Object? value) =>
        value is String && value.trim().isNotEmpty ? value : null;
    return PermissionCatalog(
      modules: [
        for (final row in rows('modules'))
          if (text(row['key']) case final key?)
            PermissionModule(key: key, label: text(row['label'])),
      ],
      widgets: [
        for (final row in rows('widgets'))
          if (text(row['id']) case final id?)
            PermissionWidget(
              id: id,
              module: text(row['module']),
              label: text(row['label']),
            ),
      ],
      capabilities: [
        for (final row in rows('capabilities'))
          if ((text(row['key']), text(row['module'])) case (
            final key?,
            final module?,
          ))
            PermissionCapability(
              key: key,
              module: module,
              fallback: row['default'] == 'allow' ? 'allow' : 'none',
            ),
      ],
      roles: [
        if (data['roles'] case final List roles)
          for (final role in roles)
            if (role is String) role,
      ],
      members: [
        for (final row in rows('members'))
          if (row['id'] case final int id)
            PermissionMember(
              id: id,
              name: text(row['display_name']) ?? '${row['username'] ?? id}',
              familyRole: text(row['family_role']) ?? 'other',
              admin: row['role'] == 'admin',
            ),
      ],
      childStart: Rights.of(data['childStart']),
    );
  }

  final List<PermissionModule> modules;
  final List<PermissionWidget> widgets;
  final List<PermissionCapability> capabilities;
  final List<String> roles;
  final List<PermissionMember> members;

  /// What a new child's account gets on top of its role.
  final Rights childStart;

  List<PermissionWidget> widgetsOf(String module) => [
    for (final widget in widgets)
      if (widget.module == module) widget,
  ];

  List<PermissionCapability> capabilitiesOf(String module) => [
    for (final capability in capabilities)
      if (capability.module == module) capability,
  ];

  List<PermissionWidget> get generalWidgets => [
    for (final widget in widgets)
      if (widget.module == null) widget,
  ];
}

/// Whose rights the page shows: a family role or a member.
class RightsSubject {
  const RightsSubject.role(String this.role) : member = null;
  const RightsSubject.member(PermissionMember this.member) : role = null;

  final String? role;
  final PermissionMember? member;

  String get path => member == null
      ? '/permissions/role/${Uri.encodeComponent(role!)}'
      : '/permissions/user/${member!.id}';

  @override
  bool operator ==(Object other) =>
      other is RightsSubject && other.role == role && other.member == member;

  @override
  int get hashCode => Object.hash(role, member);
}

/// The rights of a subject, and for a member those it takes from its role.
class SubjectRights {
  const SubjectRights({required this.own, this.inherited = const Rights()});

  final Rights own;
  final Rights inherited;
}

/// What applies to [subject] for one module, widget or further right: its
/// own level, else (for a member) the role's, else the default.
String levelOf(
  PermissionCatalog catalog,
  RightsSubject subject,
  SubjectRights rights,
  RightKind kind,
  String key,
) {
  final own = rights.own.levelAt(kind, key);
  if (own != null) return own;
  if (subject.member != null) {
    final inherited = rights.inherited.levelAt(kind, key);
    if (inherited != null) return inherited;
  }
  return fallbackOf(catalog, kind, key);
}

/// The level where neither role nor member says otherwise.
String fallbackOf(PermissionCatalog catalog, RightKind kind, String key) =>
    switch (kind) {
      RightKind.module => 'write',
      RightKind.widget => 'allow',
      RightKind.capability =>
        catalog.capabilities.where((c) => c.key == key).firstOrNull?.fallback ??
            'none',
    };

/// Reads and writes the rights of roles and members, with the
/// administration: the server shows them to no device (measured: 403
/// `device_credential`).
class PermissionsAdmin {
  PermissionsAdmin(this._ref);

  final Ref _ref;

  OwnAccount get _account => _ref.read(ownAccountProvider);

  Future<PermissionCatalog> catalog() async => PermissionCatalog.of(
    await _account.administered((api) => api.get('/permissions/catalog')),
  );

  Future<SubjectRights> read(RightsSubject subject) =>
      _account.administered((api) async {
        Rights rightsOf(Object? answer) =>
            Rights.of(answer is Map ? answer['data'] : null);
        final own = rightsOf(await api.get(subject.path));
        final member = subject.member;
        if (member == null || member.admin) return SubjectRights(own: own);
        final role = rightsOf(
          await api.get(
            '/permissions/role/${Uri.encodeComponent(member.familyRole)}',
          ),
        );
        return SubjectRights(own: own, inherited: role);
      });

  /// Writes [rights] as the whole of [subject]'s; answers what the server
  /// holds afterwards.
  Future<Rights> save(RightsSubject subject, Rights rights) async {
    final answer = await _account.administered(
      (api) => api.put(subject.path, body: rights.body),
    );
    return Rights.of(answer is Map ? answer['data'] : null);
  }
}

final permissionsAdminProvider = Provider<PermissionsAdmin>(
  PermissionsAdmin.new,
);
