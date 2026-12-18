import 'dart:collection';

import '../models/member.dart';

/// Result of validating a member and its family relationships.
class ValidationResult {
  const ValidationResult._(this.errors);

  const ValidationResult.valid() : errors = const [];

  factory ValidationResult.invalid(List<String> errors) =>
      ValidationResult._(List<String>.unmodifiable(errors));

  final List<String> errors;

  bool get isValid => errors.isEmpty;

  String? get firstError => errors.isEmpty ? null : errors.first;
}

/// Validates member fields and guards against invalid references and circular
/// family graphs before persisting to SQLite.
class RelationshipValidator {
  RelationshipValidator._();

  /// Validates a candidate [member] and optional [childIds] against the
  /// complete set of [existingMembers].
  static ValidationResult validateMember({
    required Member member,
    required List<Member> existingMembers,
    List<String> childIds = const [],
  }) {
    final errors = <String>[];

    if (member.fullName.trim().isEmpty) {
      errors.add('Full name is required.');
    }

    if (member.dateOfBirth != null &&
        member.dateOfDeath != null &&
        member.dateOfDeath!.isBefore(member.dateOfBirth!)) {
      errors.add('Date of death cannot be earlier than date of birth.');
    }

    final byId = <String, Member>{
      for (final existing in existingMembers) existing.id: existing,
    };

    // Build children adjacency map using existing state plus candidate edits.
    final childrenByParent = <String, Set<String>>{};
    for (final item in existingMembers) {
      if (item.id == member.id) continue;
      if (item.fatherId != null) {
        childrenByParent
            .putIfAbsent(item.fatherId!, () => <String>{})
            .add(item.id);
      }
      if (item.motherId != null) {
        childrenByParent
            .putIfAbsent(item.motherId!, () => <String>{})
            .add(item.id);
      }
    }

    // Validate fatherId & motherId.
    if (member.fatherId != null) {
      if (member.fatherId == member.id) {
        errors.add('A member cannot be their own father.');
      } else if (!byId.containsKey(member.fatherId)) {
        errors.add('Selected father does not exist.');
      }
    }

    if (member.motherId != null) {
      if (member.motherId == member.id) {
        errors.add('A member cannot be their own mother.');
      } else if (!byId.containsKey(member.motherId)) {
        errors.add('Selected mother does not exist.');
      }
    }

    if (member.fatherId != null &&
        member.motherId != null &&
        member.fatherId == member.motherId) {
      errors.add('Father and mother cannot be the same person.');
    }

    // Validate spouseIds.
    for (final spouseId in member.spouseIds) {
      if (spouseId == member.id) {
        errors.add('A member cannot be married to themselves.');
      } else if (!byId.containsKey(spouseId)) {
        errors.add('Selected spouse does not exist.');
      } else if (spouseId == member.fatherId || spouseId == member.motherId) {
        errors.add('A parent cannot also be linked as a spouse.');
      }
    }

    // Validate childIds.
    for (final childId in childIds) {
      if (childId == member.id) {
        errors.add('A member cannot be their own child.');
      } else if (!byId.containsKey(childId)) {
        errors.add('Selected child does not exist.');
      } else if (childId == member.fatherId || childId == member.motherId) {
        errors.add('A parent cannot also be selected as a child.');
      } else if (member.spouseIds.contains(childId)) {
        errors.add('A spouse cannot also be selected as a child.');
      }
    }

    if (errors.isNotEmpty) {
      return ValidationResult.invalid(errors);
    }

    // Apply candidate parent/child edges to check for ancestry cycles.
    if (member.fatherId != null) {
      childrenByParent
          .putIfAbsent(member.fatherId!, () => <String>{})
          .add(member.id);
    }
    if (member.motherId != null) {
      childrenByParent
          .putIfAbsent(member.motherId!, () => <String>{})
          .add(member.id);
    }
    for (final childId in childIds) {
      childrenByParent.putIfAbsent(member.id, () => <String>{}).add(childId);
    }

    final descendants = _collectDescendants(member.id, childrenByParent);
    if (member.fatherId != null && descendants.contains(member.fatherId)) {
      errors.add(
        'Circular relationship detected: selected father is a descendant.',
      );
    }
    if (member.motherId != null && descendants.contains(member.motherId)) {
      errors.add(
        'Circular relationship detected: selected mother is a descendant.',
      );
    }

    // Also ensure none of the selected children are ancestors of [member].
    final ancestors = _collectAncestors(
      member: member,
      byId: byId,
    );
    for (final childId in childIds) {
      if (ancestors.contains(childId)) {
        errors.add(
          'Circular relationship detected: selected child is an ancestor.',
        );
        break;
      }
    }

    // Prevent spouse links with direct ancestors or descendants.
    for (final spouseId in member.spouseIds) {
      if (ancestors.contains(spouseId) || descendants.contains(spouseId)) {
        errors.add(
          'A direct ancestor or descendant cannot be linked as a spouse.',
        );
        break;
      }
    }

    return errors.isEmpty
        ? const ValidationResult.valid()
        : ValidationResult.invalid(errors);
  }

  static Set<String> _collectDescendants(
    String startId,
    Map<String, Set<String>> childrenByParent,
  ) {
    final visited = <String>{};
    final queue = Queue<String>()..addAll(childrenByParent[startId] ?? const {});

    while (queue.isNotEmpty) {
      final current = queue.removeFirst();
      if (!visited.add(current)) continue;
      final children = childrenByParent[current];
      if (children != null) {
        for (final child in children) {
          if (!visited.contains(child)) {
            queue.add(child);
          }
        }
      }
    }
    return visited;
  }

  static Set<String> _collectAncestors({
    required Member member,
    required Map<String, Member> byId,
  }) {
    final visited = <String>{};
    final queue = Queue<String>();
    if (member.fatherId != null) queue.add(member.fatherId!);
    if (member.motherId != null) queue.add(member.motherId!);

    while (queue.isNotEmpty) {
      final currentId = queue.removeFirst();
      if (!visited.add(currentId)) continue;
      final current = byId[currentId];
      if (current == null) continue;
      if (current.fatherId != null && !visited.contains(current.fatherId)) {
        queue.add(current.fatherId!);
      }
      if (current.motherId != null && !visited.contains(current.motherId)) {
        queue.add(current.motherId!);
      }
    }
    return visited;
  }
}
