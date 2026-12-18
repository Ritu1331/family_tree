import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';

import '../models/member.dart';
import '../providers/family_provider.dart';
import '../repositories/family_repository.dart';
import '../utils/app_theme.dart';
import '../utils/date_formatter.dart';
import '../utils/relationship_validator.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_selector_sheet.dart';

/// Form screen for creating a new family member or editing an existing one.
class AddEditMemberScreen extends StatefulWidget {
  const AddEditMemberScreen({
    super.key,
    this.existingMember,
    this.initialFatherId,
    this.initialMotherId,
  });

  final Member? existingMember;
  final String? initialFatherId;
  final String? initialMotherId;

  bool get isEditing => existingMember != null;

  @override
  State<AddEditMemberScreen> createState() => _AddEditMemberScreenState();
}

class _AddEditMemberScreenState extends State<AddEditMemberScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final ImagePicker _imagePicker = ImagePicker();

  late final TextEditingController _nameController;
  late final TextEditingController _birthplaceController;
  late final TextEditingController _locationController;
  late final TextEditingController _biographyController;

  late Gender _gender;
  DateTime? _dateOfBirth;
  DateTime? _dateOfDeath;
  String? _fatherId;
  String? _motherId;
  late List<String> _spouseIds;
  late List<String> _childIds;

  File? _pendingPhotoFile;
  bool _removeExistingPhoto = false;
  bool _isSaving = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingMember;
    _nameController = TextEditingController(text: existing?.fullName ?? '');
    _birthplaceController =
        TextEditingController(text: existing?.birthplace ?? '');
    _locationController =
        TextEditingController(text: existing?.currentLocation ?? '');
    _biographyController =
        TextEditingController(text: existing?.biography ?? '');

    _gender = existing?.gender ?? Gender.unknown;
    _dateOfBirth = existing?.dateOfBirth;
    _dateOfDeath = existing?.dateOfDeath;
    _fatherId = existing?.fatherId ?? widget.initialFatherId;
    _motherId = existing?.motherId ?? widget.initialMotherId;
    _spouseIds = List<String>.from(existing?.spouseIds ?? const []);

    if (existing != null) {
      final allMembers = context.read<FamilyProvider>().members;
      _childIds = allMembers
          .where((m) => m.fatherId == existing.id || m.motherId == existing.id)
          .map((m) => m.id)
          .toList();
    } else {
      _childIds = <String>[];
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _birthplaceController.dispose();
    _locationController.dispose();
    _biographyController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allMembers = context.watch<FamilyProvider>().members;
    final existingId = widget.existingMember?.id;
    final candidateMembers =
        allMembers.where((m) => m.id != existingId).toList();
    final membersById = <String, Member>{
      for (final m in allMembers) m.id: m,
    };

    final previewMember = Member(
      id: existingId ?? 'preview',
      fullName: _nameController.text.trim().isEmpty
          ? 'New Member'
          : _nameController.text.trim(),
      gender: _gender,
      photoPath: widget.existingMember?.photoPath,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.isEditing ? 'Edit Member' : 'Add Family Member'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppTheme.spacingSm),
            child: TextButton(
              onPressed: _isSaving ? null : _saveMember,
              child: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text(
                      'Save',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 740),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.all(AppTheme.spacingMd),
              children: [
                if (_validationError != null) ...[
                  _ValidationErrorBanner(message: _validationError!),
                  const SizedBox(height: AppTheme.spacingMd),
                ],
                _buildPhotoSection(previewMember),
                const SizedBox(height: AppTheme.spacingMd),
                _buildBasicInfoCard(),
                const SizedBox(height: AppTheme.spacingMd),
                _buildDatesAndLocationsCard(),
                const SizedBox(height: AppTheme.spacingMd),
                _buildBiographyCard(),
                const SizedBox(height: AppTheme.spacingMd),
                _buildRelationshipsCard(candidateMembers, membersById),
                const SizedBox(height: AppTheme.spacingLg),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveMember,
                    icon: const Icon(Icons.check_rounded),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (widget.isEditing ? 'Save Changes' : 'Add Member'),
                    ),
                  ),
                ),
                const SizedBox(height: AppTheme.spacingLg),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPhotoSection(Member previewMember) {
    final hasDisplayedPhoto = _pendingPhotoFile != null ||
        (!_removeExistingPhoto && (widget.existingMember?.hasPhoto ?? false));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Row(
          children: [
            GestureDetector(
              onTap: _showPhotoSourceSheet,
              child: Stack(
                children: [
                  MemberAvatar(
                    member: previewMember,
                    radius: 38,
                    overrideFilePath: _pendingPhotoFile?.path,
                    forcePlaceholder: _removeExistingPhoto,
                  ),
                  Positioned(
                    right: 0,
                    bottom: 0,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: AppTheme.primaryGreen,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      child: const Icon(
                        Icons.camera_alt_rounded,
                        size: 14,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppTheme.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Profile Photo',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Stored privately in local device storage.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: AppTheme.spacingSm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _showPhotoSourceSheet,
                        icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                        label: Text(
                          hasDisplayedPhoto ? 'Change Photo' : 'Add Photo',
                        ),
                      ),
                      if (hasDisplayedPhoto)
                        TextButton.icon(
                          onPressed: () {
                            setState(() {
                              _pendingPhotoFile = null;
                              _removeExistingPhoto = true;
                            });
                          },
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: AppTheme.errorRed,
                          ),
                          label: const Text(
                            'Remove',
                            style: TextStyle(color: AppTheme.errorRed),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBasicInfoCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Identity',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingMd),
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Full Name *',
                hintText: 'e.g. Amina Rahman',
                prefixIcon: Icon(Icons.person_outline_rounded),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter the member\'s full name.';
                }
                return null;
              },
            ),
            const SizedBox(height: AppTheme.spacingMd),
            Text(
              'Gender',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: AppTheme.spacingXs),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: Gender.values.map((genderOption) {
                final selected = _gender == genderOption;
                return ChoiceChip(
                  label: Text(genderOption.label),
                  selected: selected,
                  selectedColor: AppTheme.softGreenTint,
                  labelStyle: TextStyle(
                    color: selected
                        ? AppTheme.primaryGreen
                        : AppTheme.textPrimary,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                  onSelected: (_) {
                    setState(() => _gender = genderOption);
                  },
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDatesAndLocationsCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Dates & Places',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            _DatePickerRow(
              label: 'Date of Birth',
              date: _dateOfBirth,
              icon: Icons.cake_outlined,
              onPick: () => _pickDate(
                initialDate: _dateOfBirth ?? DateTime(1985, 1, 1),
                onSelected: (picked) => setState(() => _dateOfBirth = picked),
              ),
              onClear: _dateOfBirth == null
                  ? null
                  : () => setState(() => _dateOfBirth = null),
            ),
            const Divider(height: 16),
            _DatePickerRow(
              label: 'Date of Death (Optional)',
              date: _dateOfDeath,
              icon: Icons.event_note_outlined,
              onPick: () => _pickDate(
                initialDate: _dateOfDeath ?? DateTime.now(),
                onSelected: (picked) => setState(() => _dateOfDeath = picked),
              ),
              onClear: _dateOfDeath == null
                  ? null
                  : () => setState(() => _dateOfDeath = null),
            ),
            const SizedBox(height: AppTheme.spacingMd),
            TextFormField(
              controller: _birthplaceController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Birthplace',
                hintText: 'City, region, or country',
                prefixIcon: Icon(Icons.location_city_outlined),
              ),
            ),
            const SizedBox(height: AppTheme.spacingMd),
            TextFormField(
              controller: _locationController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Current Location',
                hintText: 'Current city or residence',
                prefixIcon: Icon(Icons.place_outlined),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBiographyCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Biography & Notes',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            TextFormField(
              controller: _biographyController,
              maxLines: 4,
              minLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText:
                    'Life story, profession, milestones, or family memories...',
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRelationshipsCard(
    List<Member> candidates,
    Map<String, Member> membersById,
  ) {
    final father = _fatherId != null ? membersById[_fatherId] : null;
    final mother = _motherId != null ? membersById[_motherId] : null;
    final spouses = _spouseIds
        .map((id) => membersById[id])
        .whereType<Member>()
        .toList();
    final children = _childIds
        .map((id) => membersById[id])
        .whereType<Member>()
        .toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Family Relationships',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Leave unknown relationships empty — you can link them anytime.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppTheme.spacingSm),
            _RelationshipPickerTile(
              label: 'Father',
              valueText: father?.fullName ?? 'Unknown / Not set',
              icon: Icons.man_outlined,
              hasValue: father != null,
              onTap: () async {
                final picked = await MemberSelectorSheet.pickSingle(
                  context: context,
                  title: 'Select Father',
                  candidates: candidates,
                  currentId: _fatherId,
                );
                if (mounted) {
                  setState(() => _fatherId = picked);
                }
              },
              onClear: father == null
                  ? null
                  : () => setState(() => _fatherId = null),
            ),
            const Divider(),
            _RelationshipPickerTile(
              label: 'Mother',
              valueText: mother?.fullName ?? 'Unknown / Not set',
              icon: Icons.woman_outlined,
              hasValue: mother != null,
              onTap: () async {
                final picked = await MemberSelectorSheet.pickSingle(
                  context: context,
                  title: 'Select Mother',
                  candidates: candidates,
                  currentId: _motherId,
                );
                if (mounted) {
                  setState(() => _motherId = picked);
                }
              },
              onClear: mother == null
                  ? null
                  : () => setState(() => _motherId = null),
            ),
            const Divider(),
            _RelationshipPickerTile(
              label: 'Spouse(s)',
              valueText: spouses.isEmpty
                  ? 'None selected'
                  : spouses.map((m) => m.fullName).join(', '),
              icon: Icons.favorite_border_rounded,
              hasValue: spouses.isNotEmpty,
              onTap: () async {
                final picked = await MemberSelectorSheet.pickMultiple(
                  context: context,
                  title: 'Select Spouse(s)',
                  candidates: candidates,
                  currentIds: _spouseIds,
                );
                if (picked != null && mounted) {
                  setState(() => _spouseIds = picked);
                }
              },
              onClear: spouses.isEmpty
                  ? null
                  : () => setState(() => _spouseIds = []),
            ),
            const Divider(),
            _RelationshipPickerTile(
              label: 'Children',
              valueText: children.isEmpty
                  ? 'None selected'
                  : children.map((m) => m.fullName).join(', '),
              icon: Icons.child_care_outlined,
              hasValue: children.isNotEmpty,
              onTap: () async {
                final picked = await MemberSelectorSheet.pickMultiple(
                  context: context,
                  title: 'Select Children',
                  candidates: candidates,
                  currentIds: _childIds,
                );
                if (picked != null && mounted) {
                  setState(() => _childIds = picked);
                }
              },
              onClear: children.isEmpty
                  ? null
                  : () => setState(() => _childIds = []),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showPhotoSourceSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppTheme.creamBackground,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppTheme.spacingSm),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.photo_library_outlined,
                    color: AppTheme.primaryGreen,
                  ),
                  title: const Text('Choose from Gallery'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickPhoto(ImageSource.gallery);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.camera_alt_outlined,
                    color: AppTheme.primaryGreen,
                  ),
                  title: const Text('Take a Photo'),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _pickPhoto(ImageSource.camera);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final picked = await _imagePicker.pickImage(
        source: source,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 85,
      );
      if (picked != null && mounted) {
        setState(() {
          _pendingPhotoFile = File(picked.path);
          _removeExistingPhoto = false;
        });
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error.message ?? 'Unable to access photo source on this device.',
            ),
          ),
        );
      }
    }
  }

  Future<void> _pickDate({
    required DateTime initialDate,
    required ValueChanged<DateTime> onSelected,
  }) async {
    final now = DateTime.now();
    final safeInitial = initialDate.isAfter(now) ? now : initialDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: safeInitial,
      firstDate: DateTime(1700, 1, 1),
      lastDate: now,
    );
    if (picked != null && mounted) {
      onSelected(picked);
    }
  }

  Future<void> _saveMember() async {
    FocusScope.of(context).unfocus();
    setState(() => _validationError = null);

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final provider = context.read<FamilyProvider>();
    final now = DateTime.now().toUtc();
    final existing = widget.existingMember;
    final memberId = existing?.id ?? const Uuid().v4();

    // Validate candidate record & relationships before writing photo files.
    final draftMember = Member(
      id: memberId,
      fullName: _nameController.text.trim(),
      gender: _gender,
      dateOfBirth: _dateOfBirth,
      dateOfDeath: _dateOfDeath,
      birthplace: _birthplaceController.text.trim().isEmpty
          ? null
          : _birthplaceController.text.trim(),
      currentLocation: _locationController.text.trim().isEmpty
          ? null
          : _locationController.text.trim(),
      biography: _biographyController.text.trim().isEmpty
          ? null
          : _biographyController.text.trim(),
      photoPath: _removeExistingPhoto ? null : existing?.photoPath,
      fatherId: _fatherId,
      motherId: _motherId,
      spouseIds: List<String>.unmodifiable(_spouseIds),
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final preCheck = RelationshipValidator.validateMember(
      member: draftMember,
      existingMembers: provider.members,
      childIds: _childIds,
    );
    if (!preCheck.isValid) {
      setState(() => _validationError = preCheck.errors.join('\n'));
      return;
    }

    setState(() => _isSaving = true);

    try {
      String? resolvedPhotoPath =
          _removeExistingPhoto ? null : existing?.photoPath;
      final oldPhotoToDelete =
          (_removeExistingPhoto || _pendingPhotoFile != null)
              ? existing?.photoPath
              : null;

      if (_pendingPhotoFile != null) {
        resolvedPhotoPath = await provider.saveMemberPhoto(
          memberId: memberId,
          sourceFile: _pendingPhotoFile!,
        );
      }

      final memberToSave = draftMember.copyWith(
        photoPath: resolvedPhotoPath,
        clearPhotoPath: resolvedPhotoPath == null,
      );

      await provider.saveMember(memberToSave, childIds: _childIds);

      if (oldPhotoToDelete != null && oldPhotoToDelete != resolvedPhotoPath) {
        await provider.deletePhotoAtPath(oldPhotoToDelete);
      }

      if (mounted) {
        Navigator.of(context).pop(memberToSave);
      }
    } on FamilyValidationException catch (error) {
      if (mounted) {
        setState(() {
          _validationError = error.message;
          _isSaving = false;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _validationError = 'Could not save member: $error';
          _isSaving = false;
        });
      }
    }
  }
}

class _DatePickerRow extends StatelessWidget {
  const _DatePickerRow({
    required this.label,
    required this.date,
    required this.icon,
    required this.onPick,
    this.onClear,
  });

  final String label;
  final DateTime? date;
  final IconData icon;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppTheme.primaryGreen),
      title: Text(label),
      subtitle: Text(
        DateFormatter.formatDate(date, fallback: 'Not recorded'),
        style: TextStyle(
          color: date != null ? AppTheme.textPrimary : AppTheme.textMuted,
          fontWeight: date != null ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onClear != null)
            IconButton(
              tooltip: 'Clear date',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          const Icon(Icons.calendar_today_outlined, size: 18),
        ],
      ),
      onTap: onPick,
    );
  }
}

class _RelationshipPickerTile extends StatelessWidget {
  const _RelationshipPickerTile({
    required this.label,
    required this.valueText,
    required this.icon,
    required this.hasValue,
    required this.onTap,
    this.onClear,
  });

  final String label;
  final String valueText;
  final IconData icon;
  final bool hasValue;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppTheme.primaryGreen),
      title: Text(label),
      subtitle: Text(
        valueText,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: hasValue ? AppTheme.textPrimary : AppTheme.textMuted,
          fontWeight: hasValue ? FontWeight.w600 : FontWeight.w400,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (onClear != null)
            IconButton(
              tooltip: 'Clear selection',
              onPressed: onClear,
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
        ],
      ),
      onTap: onTap,
    );
  }
}

class _ValidationErrorBanner extends StatelessWidget {
  const _ValidationErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppTheme.spacingMd),
      decoration: BoxDecoration(
        color: AppTheme.errorTint,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.errorRed.withAlpha(89)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppTheme.errorRed),
          const SizedBox(width: AppTheme.spacingSm),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(color: AppTheme.errorRed, fontSize: 13.5),
            ),
          ),
        ],
      ),
    );
  }
}
