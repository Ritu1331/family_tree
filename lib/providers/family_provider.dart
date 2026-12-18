import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/family_stats.dart';
import '../models/member.dart';
import '../models/relationship.dart';
import '../repositories/family_repository.dart';

/// Application state provider backed by local SQLite via [FamilyRepository].
class FamilyProvider extends ChangeNotifier {
  FamilyProvider({FamilyRepository? repository})
      : _repository = repository ?? FamilyRepository();

  final FamilyRepository _repository;

  List<Member> _members = const [];
  FamilyStats _stats = const FamilyStats.empty();
  bool _isLoading = false;
  bool _hasLoaded = false;
  String? _errorMessage;

  List<Member> get members => _members;
  FamilyStats get stats => _stats;
  bool get isLoading => _isLoading;
  bool get hasLoaded => _hasLoaded;
  String? get errorMessage => _errorMessage;

  Future<void> loadFamilyData() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final loadedMembers = await _repository.getAllMembers();
      final loadedStats = await _repository.getFamilyStats();
      _members = List<Member>.unmodifiable(loadedMembers);
      _stats = loadedStats;
      _hasLoaded = true;
    } catch (error) {
      _errorMessage = 'Failed to load local family data: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<Member?> getMemberById(String id) async {
    return _repository.getMemberById(id);
  }

  Future<MemberRelationships> getRelationshipsFor(String memberId) async {
    return _repository.getRelationshipsFor(memberId);
  }

  Future<void> saveMember(
    Member member, {
    List<String>? childIds,
  }) async {
    _errorMessage = null;
    try {
      await _repository.saveMember(member, childIds: childIds);
      await loadFamilyData();
    } on FamilyValidationException catch (e) {
      _errorMessage = e.message;
      notifyListeners();
      rethrow;
    } catch (error) {
      _errorMessage = 'Failed to save member: $error';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> deleteMember(String memberId) async {
    _errorMessage = null;
    try {
      await _repository.deleteMember(memberId);
      await loadFamilyData();
    } catch (error) {
      _errorMessage = 'Failed to delete member: $error';
      notifyListeners();
      rethrow;
    }
  }

  Future<void> clearAllData() async {
    _errorMessage = null;
    try {
      await _repository.clearAllData();
      await loadFamilyData();
    } catch (error) {
      _errorMessage = 'Failed to clear family data: $error';
      notifyListeners();
      rethrow;
    }
  }

  Future<String> saveMemberPhoto({
    required String memberId,
    required File sourceFile,
  }) {
    return _repository.saveMemberPhoto(
      memberId: memberId,
      sourceFile: sourceFile,
    );
  }

  Future<void> deletePhotoAtPath(String? photoPath) {
    return _repository.deletePhotoAtPath(photoPath);
  }
}
