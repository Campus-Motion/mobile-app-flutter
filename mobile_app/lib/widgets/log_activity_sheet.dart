import 'package:flutter/material.dart';
import 'package:mobile_app/constants/activity_types.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/widgets/app_button.dart';
import 'package:mobile_app/widgets/labeled_text_field.dart';

/// Metadata returned when a single `.FIT` file is imported into
/// [LogActivitySheet].
class ImportedFitActivity {
  final int activityId;
  final String type;
  final String? title;
  final double? durationMinutes;
  final double? distanceKm;

  const ImportedFitActivity({
    required this.activityId,
    required this.type,
    this.title,
    this.durationMinutes,
    this.distanceKm,
  });
}

/// Validated form payload produced by [LogActivitySheet] on submission.
class LogActivitySubmission {
  final String title;
  final String type;
  final double durationMinutes;
  final double? distanceKm;
  final bool isPublic;
  final int? importedActivityId;

  const LogActivitySubmission({
    required this.title,
    required this.type,
    required this.durationMinutes,
    this.distanceKm,
    required this.isPublic,
    this.importedActivityId,
  });
}

/// Modal bottom-sheet form for manually logging an activity or importing `.FIT`
/// files/folders. Defaults [isPublic] to `false` (privacy by default).
class LogActivitySheet extends StatefulWidget {
  final Future<ImportedFitActivity?> Function() onImportFitFile;
  final Future<bool> Function(String fallbackType, bool isPublic)
  onImportFitFolder;
  final Future<bool> Function(LogActivitySubmission submission) onSubmit;

  const LogActivitySheet({
    super.key,
    required this.onImportFitFile,
    required this.onImportFitFolder,
    required this.onSubmit,
  });

  @override
  State<LogActivitySheet> createState() => _LogActivitySheetState();
}

class _LogActivitySheetState extends State<LogActivitySheet> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _durationController = TextEditingController();
  final _distanceController = TextEditingController();

  String _selectedType = ActivityType.run.key;
  bool _isPublic = false;
  int? _importedActivityId;
  double? _importedExactDuration;
  double? _importedExactDistanceKm;
  String? _importedDurationText;
  String? _importedDistanceText;
  bool _showSportWarning = false;
  bool _isImportingFit = false;
  bool _isImportingFitFolder = false;
  bool _isSaving = false;

  bool get _isBusy => _isImportingFit || _isImportingFitFolder || _isSaving;

  @override
  void initState() {
    super.initState();
    _titleController.text = ActivityType.fromKey(_selectedType).defaultTitle();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _durationController.dispose();
    _distanceController.dispose();
    super.dispose();
  }

  Future<void> _handleImportFitFile() async {
    setState(() => _isImportingFit = true);
    try {
      final imported = await widget.onImportFitFile();
      if (!mounted) return;
      if (imported == null) {
        setState(() => _isImportingFit = false);
        return;
      }

      final resolvedType = ActivityType.fromKey(imported.type);
      setState(() {
        _isImportingFit = false;
        _importedActivityId = imported.activityId;
        _selectedType = resolvedType.key;

        if (imported.title != null &&
            imported.title!.isNotEmpty &&
            imported.title != 'Imported FIT activity') {
          _titleController.text = imported.title!;
        } else {
          _titleController.text = resolvedType.defaultTitle();
        }

        final dur = imported.durationMinutes;
        if (dur != null && dur > 0) {
          _importedExactDuration = dur;
          _importedDurationText = dur.round().toString();
          _durationController.text = _importedDurationText!;
        }

        final dist = imported.distanceKm;
        if (dist != null && dist > 0) {
          _importedExactDistanceKm = dist;
          _importedDistanceText = dist % 1 == 0
              ? dist.toInt().toString()
              : dist.toStringAsFixed(1);
          _distanceController.text = _importedDistanceText!;
        }

        _showSportWarning = resolvedType == ActivityType.other;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isImportingFit = false);
      }
    }
  }

  Future<void> _handleImportFitFolder() async {
    setState(() => _isImportingFitFolder = true);
    try {
      final importedAny = await widget.onImportFitFolder(
        _selectedType,
        _isPublic,
      );
      if (!mounted) return;
      if (importedAny) {
        Navigator.of(context).pop();
      } else {
        setState(() => _isImportingFitFolder = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isImportingFitFolder = false);
      }
    }
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final durText = _durationController.text.trim();
    final parsedDur = double.parse(durText.replaceAll(',', '.'));
    final distText = _distanceController.text.trim();
    final parsedDist = distText.isNotEmpty
        ? double.tryParse(distText.replaceAll(',', '.'))
        : null;

    final effectiveDuration =
        (_importedActivityId != null &&
            _importedExactDuration != null &&
            durText == _importedDurationText)
        ? _importedExactDuration!
        : parsedDur;
    final effectiveDistanceKm =
        (_importedActivityId != null &&
            _importedExactDistanceKm != null &&
            distText == _importedDistanceText)
        ? _importedExactDistanceKm
        : parsedDist;

    setState(() => _isSaving = true);
    try {
      final saved = await widget.onSubmit(
        LogActivitySubmission(
          title: _titleController.text,
          type: _selectedType,
          durationMinutes: effectiveDuration,
          distanceKm: effectiveDistanceKm,
          isPublic: _isPublic,
          importedActivityId: _importedActivityId,
        ),
      );
      if (!mounted) return;
      if (saved) {
        Navigator.of(context).pop();
      } else {
        setState(() => _isSaving = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Widget _buildFitImportButton({
    required IconData icon,
    required String label,
    required bool isLoading,
    required VoidCallback onPressed,
  }) {
    return Expanded(
      child: OutlinedButton.icon(
        icon: isLoading
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AppColors.primaryDark,
                ),
              )
            : Icon(icon, color: AppColors.primaryDark, size: 18),
        label: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: const TextStyle(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: AppColors.primaryDark),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        ),
        onPressed: _isBusy ? null : onPressed,
      ),
    );
  }

  OutlineInputBorder _dropdownBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 24,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Log Activity',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _buildFitImportButton(
                    icon: Icons.file_upload_outlined,
                    label: _importedActivityId != null
                        ? 'FIT file imported'
                        : 'Import a .FIT file',
                    isLoading: _isImportingFit,
                    onPressed: _handleImportFitFile,
                  ),
                  const SizedBox(width: 10),
                  _buildFitImportButton(
                    icon: Icons.folder_open_outlined,
                    label: 'Import a .FIT folder',
                    isLoading: _isImportingFitFolder,
                    onPressed: _handleImportFitFolder,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (_showSportWarning)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.warning),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: AppColors.warning,
                        size: 20,
                      ),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Warning: please specify your sport below. Without a specific discipline, the activity will remain classified as "Other" and will be excluded from all heatmaps.',
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              LabeledTextField(
                label: 'Activity Name',
                controller: _titleController,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter a name';
                  }
                  return null;
                },
              ),
              DropdownButtonFormField<String>(
                initialValue: _selectedType,
                decoration: InputDecoration(
                  labelText: 'Activity Type',
                  labelStyle: const TextStyle(color: AppColors.textSecondary),
                  border: _dropdownBorder(AppColors.divider),
                  enabledBorder: _dropdownBorder(AppColors.divider),
                  focusedBorder: _dropdownBorder(AppColors.primary),
                  filled: true,
                  fillColor: AppColors.cardBackground,
                ),
                items: buildActivityTypeDropdownItems(),
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _selectedType = val;
                    if (ActivityType.fromKey(val) != ActivityType.other) {
                      _showSportWarning = false;
                    }
                    if (_importedActivityId == null) {
                      _titleController.text = ActivityType.fromKey(
                        val,
                      ).defaultTitle();
                    }
                  });
                },
              ),
              const SizedBox(height: 16),
              LabeledTextField(
                label: 'Duration (minutes)',
                controller: _durationController,
                keyboardType: TextInputType.number,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Please enter duration';
                  }
                  if (int.tryParse(value.trim()) == null) {
                    return 'Please enter a valid number';
                  }
                  return null;
                },
              ),
              LabeledTextField(
                label: 'Distance (km)',
                controller: _distanceController,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                validator: (value) {
                  if (value != null && value.trim().isNotEmpty) {
                    final parsed = double.tryParse(
                      value.trim().replaceAll(',', '.'),
                    );
                    if (parsed == null || parsed < 0) {
                      return 'Please enter a valid distance';
                    }
                  }
                  return null;
                },
              ),
              SwitchListTile(
                title: const Text('Make Activity Public'),
                subtitle: const Text(
                  'Visible to other campus users in their social feeds',
                ),
                value: _isPublic,
                activeThumbColor: AppColors.primary,
                onChanged: (val) {
                  setState(() => _isPublic = val);
                },
              ),
              const SizedBox(height: 16),
              AppButton(
                text: 'Save Activity',
                height: 54,
                isLoading: _isSaving,
                onPressed: _isBusy ? null : _handleSubmit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
