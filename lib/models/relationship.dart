import 'member.dart';

/// Relationship roles supported in the family graph.
enum RelationshipType {
  father,
  mother,
  spouse,
  child,
}

/// Persisted symmetric spouse association row in SQLite `spouse_links`.
class SpouseLink {
  const SpouseLink({
    required this.memberId,
    required this.spouseId,
    required this.createdAt,
  });

  final String memberId;
  final String spouseId;
  final DateTime createdAt;

  Map<String, Object?> toDbMap() {
    return {
      'member_id': memberId,
      'spouse_id': spouseId,
      'created_at': createdAt.toUtc().toIso8601String(),
    };
  }

  factory SpouseLink.fromDbMap(Map<String, Object?> map) {
    return SpouseLink(
      memberId: map['member_id'] as String,
      spouseId: map['spouse_id'] as String,
      createdAt: DateTime.tryParse((map['created_at'] as String?) ?? '')
              ?.toUtc() ??
          DateTime.now().toUtc(),
    );
  }
}

/// Resolved immediate family connections for a given [Member].
class MemberRelationships {
  const MemberRelationships({
    this.father,
    this.mother,
    this.spouses = const [],
    this.children = const [],
    this.siblings = const [],
  });

  final Member? father;
  final Member? mother;
  final List<Member> spouses;
  final List<Member> children;
  final List<Member> siblings;

  bool get isEmpty =>
      father == null &&
      mother == null &&
      spouses.isEmpty &&
      children.isEmpty &&
      siblings.isEmpty;
}
