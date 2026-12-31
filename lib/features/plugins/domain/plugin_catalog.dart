import 'dart:convert';

import 'package:crypto/crypto.dart';

/// v0.8 is a local service only. These are read-only projection types for
/// an isolated preview, not a wire/authentication/activation contract.
enum PluginCatalogFailureKind { unavailable, malformed, mismatch, missing }

class PluginCatalogFailure implements Exception {
  const PluginCatalogFailure(this.kind);
  final PluginCatalogFailureKind kind;
  @override
  String toString() => 'PluginCatalogFailure(${kind.name})';
}

Never _bad() =>
    throw const PluginCatalogFailure(PluginCatalogFailureKind.malformed);
Never _mismatch() =>
    throw const PluginCatalogFailure(PluginCatalogFailureKind.mismatch);

final _id = RegExp(r'[a-z][a-z0-9_]{2,39}');
final _field = RegExp(r'[a-z][a-z0-9_]{0,39}');
final _version = RegExp(
  r'(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})\.(0|[1-9][0-9]{0,3})',
);
final _cap = RegExp(r'[a-z][a-z0-9_]{1,39}(?:\.[a-z][a-z0-9_]{0,39}){0,3}');
final _file = RegExp(r'instructions\.md|docs/[a-z][a-z0-9_-]{0,30}\.md');
final _hex = RegExp(r'[a-f0-9]{64}');
final _nonPrintable = RegExp(r'[\p{C}\p{Z}]', unicode: true);

// Fail closed on web rather than round a SQLite integer.
const maxPluginSafeInt = 9007199254740991;
const maxPluginTime = 253402300799;
const maxPluginBundleBytes = 32768;
const maxPluginPageSize = 50;

Map<String, dynamic> _map(Object? raw) =>
    raw is Map<String, dynamic> ? raw : _bad();
Map<String, dynamic> _exact(Object? raw, Set<String> keys) {
  final value = _map(raw);
  if (value.length != keys.length || !value.keys.every(keys.contains)) _bad();
  return value;
}

String _match(Object? value, RegExp regex) =>
    value is String && regex.stringMatch(value) == value ? value : _bad();
int _int(Object? value, int min, int max) =>
    value is int && value >= min && value <= max ? value : _bad();
String _text(Object? value, int max, {bool lines = false}) {
  if (value is! String || value.isEmpty || value.runes.length > max) _bad();
  // Dart's runes replace isolated UTF-16 surrogates; reject them explicitly
  // rather than accepting a character Python would reject as non-printable.
  final units = value.codeUnits;
  for (var i = 0; i < units.length; i++) {
    final unit = units[i];
    if (unit >= 0xD800 && unit <= 0xDBFF) {
      if (++i >= units.length || units[i] < 0xDC00 || units[i] > 0xDFFF) _bad();
    } else if (unit >= 0xDC00 && unit <= 0xDFFF) {
      _bad();
    }
  }
  for (final rune in value.runes) {
    if (rune == 32 || (lines && (rune == 10 || rune == 9))) continue;
    if (_nonPrintable.hasMatch(String.fromCharCode(rune))) _bad();
  }
  return value;
}

class PluginVersion {
  const PluginVersion._(this.pluginId, this.version, this.revision);
  factory PluginVersion.fromProjection(Object? raw) {
    final value = _exact(raw, {'plugin_id', 'version', 'revision'});
    return PluginVersion._(
      _match(value['plugin_id'], _id),
      _match(value['version'], _version),
      _int(value['revision'], 1, 100000),
    );
  }
  final String pluginId, version;
  final int revision;
  String get label => '$version · r$revision';
  String get key => '$pluginId@$version#$revision';
  @override
  bool operator ==(Object other) =>
      other is PluginVersion &&
      other.pluginId == pluginId &&
      other.version == version &&
      other.revision == revision;
  @override
  int get hashCode => Object.hash(pluginId, version, revision);
}

enum PluginDraftStatus { draft, reviewRequested }

enum PluginSubmitter { ownerLocal, assistessaDraft }

enum PluginValueType { string, integer, boolean }

class PluginSummary {
  const PluginSummary._({
    required this.rowId,
    required this.ref,
    required this.name,
    required this.authorClaim,
    required this.submitter,
    required this.status,
    required this.capabilities,
    required this.contentDigest,
    required this.createdAt,
    this.reviewRequestedAt,
  });
  factory PluginSummary.fromProjection(Object? raw) {
    final value = _exact(raw, {
      'row_id',
      'ref',
      'name',
      'author_claim',
      'submitted_by',
      'status',
      'capabilities',
      'content_digest',
      'created_at',
      'review_requested_at',
      'executable',
    });
    if (value['executable'] != false) _bad();
    final status = switch (value['status']) {
      'draft' => PluginDraftStatus.draft,
      'review_requested' => PluginDraftStatus.reviewRequested,
      _ => _bad(),
    };
    final submitter = switch (value['submitted_by']) {
      'owner-local' => PluginSubmitter.ownerLocal,
      'assistessa-draft' => PluginSubmitter.assistessaDraft,
      _ => _bad(),
    };
    final created = _int(value['created_at'], 0, maxPluginTime);
    final review = value['review_requested_at'] == null
        ? null
        : _int(value['review_requested_at'], 0, maxPluginTime);
    if ((status == PluginDraftStatus.draft) != (review == null)) _bad();
    final caps = value['capabilities'];
    if (caps is! List || caps.isEmpty || caps.length > 8) _bad();
    final names = caps.map((v) => _match(v, _cap)).toList();
    for (var i = 1; i < names.length; i++) {
      if (names[i - 1].compareTo(names[i]) >= 0) _bad();
    }
    return PluginSummary._(
      rowId: _int(value['row_id'], 1, maxPluginSafeInt),
      ref: PluginVersion.fromProjection(value['ref']),
      name: _text(value['name'], 80),
      authorClaim: _text(value['author_claim'], 60),
      submitter: submitter,
      status: status,
      capabilities: List.unmodifiable(names),
      contentDigest: _match(value['content_digest'], _hex),
      createdAt: DateTime.fromMillisecondsSinceEpoch(
        created * 1000,
        isUtc: true,
      ),
      reviewRequestedAt: review == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(review * 1000, isUtc: true),
    );
  }
  final int rowId;
  final PluginVersion ref;
  final String name, authorClaim, contentDigest;
  final PluginSubmitter submitter;
  final PluginDraftStatus status;
  final List<String> capabilities;
  final DateTime createdAt;
  final DateTime? reviewRequestedAt;

  /// v0.8 can never be executable. No activation API exists.
  bool get executable => false;
  bool matches(PluginSummary other) =>
      rowId == other.rowId &&
      ref == other.ref &&
      name == other.name &&
      authorClaim == other.authorClaim &&
      contentDigest == other.contentDigest &&
      submitter == other.submitter &&
      status == other.status &&
      createdAt == other.createdAt &&
      reviewRequestedAt == other.reviewRequestedAt &&
      _same(capabilities, other.capabilities);
}

bool _same(List<String> a, List<String> b) =>
    a.length == b.length &&
    List.generate(a.length, (i) => a[i] == b[i]).every((v) => v);

class PluginPage {
  const PluginPage._(this.items, this.nextAfter);
  factory PluginPage.fromProjection(
    Object? raw, {
    required int after,
    required int limit,
  }) {
    _int(after, 0, maxPluginSafeInt);
    _int(limit, 1, maxPluginPageSize);
    final value = _exact(raw, {'items', 'next_after'});
    final rows = value['items'];
    if (rows is! List || rows.length > limit) _bad();
    final items = rows.map(PluginSummary.fromProjection).toList();
    final refs = <PluginVersion>{};
    var last = after;
    for (final item in items) {
      if (item.rowId <= last || !refs.add(item.ref)) _bad();
      last = item.rowId;
    }
    final next = value['next_after'] == null
        ? null
        : _int(value['next_after'], 1, maxPluginSafeInt);
    if (next != null && (items.length != limit || next != last)) _bad();
    return PluginPage._(List.unmodifiable(items), next);
  }

  /// Used to page the already validated, immutable offline projection only.
  factory PluginPage.slice(
    List<PluginSummary> all, {
    required int after,
    required int limit,
  }) {
    _int(after, 0, maxPluginSafeInt);
    _int(limit, 1, maxPluginPageSize);
    final rows = all.where((v) => v.rowId > after).take(limit + 1).toList();
    final visible = rows.take(limit).toList();
    return PluginPage._(
      List.unmodifiable(visible),
      rows.length > limit ? visible.last.rowId : null,
    );
  }
  final List<PluginSummary> items;
  final int? nextAfter;
}

PluginValueType _valueType(Object? value) => switch (value) {
  'string' => PluginValueType.string,
  'integer' => PluginValueType.integer,
  'boolean' => PluginValueType.boolean,
  _ => _bad(),
};

class PluginArgument {
  const PluginArgument._(
    this.type, {
    this.maxLength,
    this.minimum,
    this.maximum,
  });
  factory PluginArgument._parse(Object? value) {
    final raw = _map(value);
    final type = _valueType(raw['type']);
    return switch (type) {
      PluginValueType.string => PluginArgument._(
        type,
        maxLength: _int(
          _exact(raw, {'type', 'maxLength'})['maxLength'],
          1,
          4000,
        ),
      ),
      PluginValueType.integer => _integerArgument(raw),
      PluginValueType.boolean =>
        _exact(raw, {'type'}).length == 1 ? PluginArgument._(type) : _bad(),
    };
  }
  static PluginArgument _integerArgument(Map<String, dynamic> raw) {
    _exact(raw, {'type', 'minimum', 'maximum'});
    final min = _int(raw['minimum'], -1000000000, 1000000000);
    final max = _int(raw['maximum'], min, 1000000000);
    return PluginArgument._(
      PluginValueType.integer,
      minimum: min,
      maximum: max,
    );
  }

  final PluginValueType type;
  final int? maxLength, minimum, maximum;
}

class PluginAction {
  const PluginAction._(
    this.name,
    this.capability,
    this.arguments,
    this.results,
  );
  factory PluginAction._parse(String name, Object? value) {
    _match(name, _id);
    final raw = _exact(value, {'capability', 'arguments', 'result'});
    final args = _map(raw['arguments']), results = _map(raw['result']);
    if (args.length > 12 || results.isEmpty || results.length > 12) _bad();
    return PluginAction._(
      name,
      _match(raw['capability'], _cap),
      Map.unmodifiable({
        for (final e in args.entries)
          _match(e.key, _field): PluginArgument._parse(e.value),
      }),
      Map.unmodifiable({
        for (final e in results.entries)
          _match(e.key, _field): _valueType(e.value),
      }),
    );
  }
  final String name, capability;
  final Map<String, PluginArgument> arguments;
  final Map<String, PluginValueType> results;
}

/// Canonical nested JSON for *equality with the exact offline Core bytes*.
/// Re-encoding checks reject duplicate keys / noncanonical encodings. SHA256 is
/// content integrity, not a signature or proof of author/owner authority.
String _quote(String input) {
  final out = StringBuffer('"');
  for (final unit in input.codeUnits) {
    switch (unit) {
      case 34:
        out.write(r'\"');
      case 92:
        out.write(r'\\');
      case 8:
        out.write(r'\b');
      case 9:
        out.write(r'\t');
      case 10:
        out.write(r'\n');
      case 12:
        out.write(r'\f');
      case 13:
        out.write(r'\r');
      default:
        if (unit < 32 || unit >= 127) {
          out.write(r'\u');
          out.write(unit.toRadixString(16).padLeft(4, '0'));
        } else {
          out.writeCharCode(unit);
        }
    }
  }
  out.write('"');
  return out.toString();
}

String _canonical(Object? value, [int depth = 0]) {
  if (depth > 8) _bad();
  if (value is String) return _quote(value);
  if (value is int) return value.toString();
  if (value is List) {
    return '[${value.map((v) => _canonical(v, depth + 1)).join(',')}]';
  }
  if (value is Map<String, dynamic>) {
    final keys = value.keys.toList()..sort();
    return '{${keys.map((k) => '${_quote(k)}:${_canonical(value[k], depth + 1)}').join(',')}}';
  }
  return _bad();
}

class PluginDetail {
  const PluginDetail._(
    this.summary,
    this.provenanceClaim,
    this.changelog,
    this.actions,
    this.files,
  );
  factory PluginDetail.fromProjection(
    Object? raw, {
    required PluginSummary expected,
  }) {
    final projection = _exact(raw, {'summary', 'canonical_content', 'digest'});
    final summary = PluginSummary.fromProjection(projection['summary']);
    if (!summary.matches(expected)) _mismatch();
    final rawContent = projection['canonical_content'];
    if (rawContent is! String ||
        rawContent.isEmpty ||
        rawContent.length > maxPluginBundleBytes ||
        rawContent.codeUnits.any((v) => v >= 127)) {
      _bad();
    }
    final digest = _match(projection['digest'], _hex);
    if (digest != summary.contentDigest ||
        sha256.convert(ascii.encode(rawContent)).toString() != digest) {
      _mismatch();
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(rawContent);
    } catch (_) {
      _bad();
    }
    if (_canonical(decoded) != rawContent) _bad();
    final doc = _exact(decoded, {'manifest', 'files'});
    final m = _exact(doc['manifest'], {
      'id',
      'name',
      'author',
      'provenance',
      'changelog',
      'version',
      'revision',
      'actions',
      'dependencies',
    });
    final ref = PluginVersion.fromProjection({
      'plugin_id': m['id'],
      'version': m['version'],
      'revision': m['revision'],
    });
    if (ref != summary.ref ||
        _text(m['name'], 80) != summary.name ||
        _text(m['author'], 60) != summary.authorClaim) {
      _mismatch();
    }
    final deps = m['dependencies'];
    if (deps is! List || deps.isNotEmpty) _bad();
    final actionMap = _map(m['actions']);
    if (actionMap.isEmpty || actionMap.length > 8) _bad();
    final actions = actionMap.entries
        .map((e) => PluginAction._parse(e.key, e.value))
        .toList();
    final caps = actions.map((a) => a.capability).toSet().toList()..sort();
    if (!_same(caps, summary.capabilities)) _mismatch();
    final files = _map(doc['files']);
    if (files.isEmpty ||
        files.length > 8 ||
        !files.containsKey('instructions.md')) {
      _bad();
    }
    return PluginDetail._(
      summary,
      _text(m['provenance'], 160),
      _text(m['changelog'], 1000, lines: true),
      List.unmodifiable(actions),
      Map.unmodifiable({
        for (final e in files.entries)
          _match(e.key, _file): _text(e.value, 4000, lines: true),
      }),
    );
  }
  final PluginSummary summary;
  final String provenanceClaim, changelog;
  final List<PluginAction> actions;
  final Map<String, String> files;
}

abstract interface class PluginCatalogRepository {
  Future<PluginPage> page({required int after, required int limit});
  Future<PluginDetail?> detail(PluginSummary expected);
}

/// No mobile catalog authority or HTTP contract exists. Never silently fall
/// back to a global capability endpoint, chat grant or synthetic sample.
class UnavailablePluginCatalogRepository implements PluginCatalogRepository {
  const UnavailablePluginCatalogRepository();
  @override
  Future<PluginPage> page({required int after, required int limit}) async =>
      throw const PluginCatalogFailure(PluginCatalogFailureKind.unavailable);
  @override
  Future<PluginDetail?> detail(PluginSummary expected) async =>
      throw const PluginCatalogFailure(PluginCatalogFailureKind.unavailable);
}
