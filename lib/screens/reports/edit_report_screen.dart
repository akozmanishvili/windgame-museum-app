import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../reports/condition_report.dart';
import '../../reports/report_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/primary_button.dart';
import 'condition_report_screen.dart';

class EditReportScreen extends StatefulWidget {
  const EditReportScreen({
    super.key,
    required this.report,
    required this.reportRepository,
  });

  final ConditionReport report;
  final ReportRepository reportRepository;

  static const saveButtonKey = Key('edit_report_save');

  @override
  State<EditReportScreen> createState() => _EditReportScreenState();
}

class _EditReportScreenState extends State<EditReportScreen> {
  late final _objectNumberController = TextEditingController(
    text: widget.report.objectNumber?.toString() ?? '',
  );
  late final _artistController = TextEditingController(
    text: widget.report.artist,
  );
  late final _titleController = TextEditingController(
    text: widget.report.title,
  );
  late final _mediumController = TextEditingController(
    text: widget.report.medium,
  );
  late final _notesController = TextEditingController(
    text: widget.report.notes,
  );

  late String? _condition =
      ConditionReportScreen.conditions.contains(widget.report.condition)
      ? widget.report.condition
      : null;
  late final Set<String> _issues = {...widget.report.issues};
  bool _isSaving = false;

  @override
  void dispose() {
    _objectNumberController.dispose();
    _artistController.dispose();
    _titleController.dispose();
    _mediumController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final objectNumber = int.tryParse(_objectNumberController.text.trim());
      if (objectNumber == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Please enter the object number.')),
        );
        return;
      }
    final condition = _condition;
    if (condition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a general condition.')),
      );
      return;
    }

    final updated = widget.report.copyWith(
      objectNumber: objectNumber,
      artist: _artistController.text.trim(),
      title: _titleController.text.trim(),
      medium: _mediumController.text.trim(),
      condition: condition,
      issues: _issues.toList(),
      notes: _notesController.text.trim(),
    );

    setState(() => _isSaving = true);
    try {
      await widget.reportRepository.updateReport(updated);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Changes saved.')));
      Navigator.of(context).pop(updated);
    } on ReportException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Edit report')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Text(
              'Date: ${widget.report.dateLabel}',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _objectNumberController,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(12),
              ],
              decoration: const InputDecoration(
                labelText: 'Object number (required*)',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _artistController,
              decoration: const InputDecoration(labelText: 'Artist'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _titleController,
              decoration: const InputDecoration(labelText: 'Title'),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _mediumController,
              decoration: const InputDecoration(labelText: 'Medium'),
            ),
            const SizedBox(height: 28),
            Text(
              'General condition (required*)',
              style: textTheme.titleMedium?.copyWith(color: AppColors.orange),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final c in ConditionReportScreen.conditions)
                  ChoiceChip(
                    label: Text(c),
                    selected: _condition == c,
                    onSelected: (s) =>
                        setState(() => _condition = s ? c : null),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            Text(
              'Structure / surface (select all that apply)',
              style: textTheme.titleMedium?.copyWith(color: AppColors.orange),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final i in ConditionReportScreen.issueOptions)
                  FilterChip(
                    label: Text(i),
                    selected: _issues.contains(i),
                    onSelected: (s) =>
                        setState(() => s ? _issues.add(i) : _issues.remove(i)),
                  ),
              ],
            ),
            const SizedBox(height: 28),
            TextField(
              controller: _notesController,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Notes',
                alignLabelWithHint: true,
              ),
            ),
            const SizedBox(height: 28),
            PrimaryButton(
              key: EditReportScreen.saveButtonKey,
              label: 'SAVE CHANGES',
              isLoading: _isSaving,
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
