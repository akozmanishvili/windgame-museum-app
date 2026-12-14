import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../auth/app_user.dart';
import '../../reports/condition_report.dart';
import '../../reports/report_pdf.dart';
import '../../reports/report_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/primary_button.dart';
import 'edit_report_screen.dart';

typedef PdfExporter = Future<void> Function(
  ConditionReport report, {
  Uint8List? photo,
});

class ReportDetailsScreen extends StatefulWidget {
  const ReportDetailsScreen({
    super.key,
    required this.report,
    required this.reportRepository,
    required this.user,
    this.exportPdf = shareReportPdf,
  });

  final ConditionReport report;
  final ReportRepository reportRepository;
  final AppUser user;

  final PdfExporter exportPdf;

  static const exportButtonKey = Key('report_details_export');
  static const editButtonKey = Key('report_details_edit');
  static const deleteButtonKey = Key('report_details_delete');
  static const confirmDeleteButtonKey = Key('report_details_confirm_delete');

  @override
  State<ReportDetailsScreen> createState() => _ReportDetailsScreenState();
}

class _ReportDetailsScreenState extends State<ReportDetailsScreen> {
  late ConditionReport _report = widget.report;

  late final Future<List<Uint8List>> _photos = widget.report.hasPhoto
      ? widget.reportRepository.loadPhotos(widget.report.id)
      : Future.value([]);

  bool _isExporting = false;
  bool _isDeleting = false;

  bool get _isOwner => _report.createdByUid == widget.user.uid;

  Future<void> _export() async {
    setState(() => _isExporting = true);
    try {
      final photos = await _photos;

      Uint8List? photo;
      
      if (photos.isNotEmpty){
        photo = photos.first;
      }
      
      await widget.exportPdf(_report, photo: photo);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not create PDF: $e')));
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _edit() async {
    final updated = await Navigator.of(context).push<ConditionReport>(
      MaterialPageRoute<ConditionReport>(
        builder: (_) => EditReportScreen(
          report: _report,
          reportRepository: widget.reportRepository,
        ),
      ),
    );
    if (updated != null && mounted) {
      setState(() => _report = updated);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete report?'),
        content: Text(
          '"${_report.displayTitle}" will be deleted for everyone. '
          "This can't be undone.",
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            key: ReportDetailsScreen.confirmDeleteButtonKey,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await widget.reportRepository.deleteReport(_report);
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Report deleted.')));
      Navigator.of(context).pop();
    } on ReportException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final busy = _isExporting || _isDeleting;
    final textTheme = Theme.of(context).textTheme;
    final labelStyle = textTheme.titleMedium?.copyWith(color: AppColors.orange);

    Widget field(String label, String value) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: labelStyle),
            const SizedBox(height: 4),
            Text(value.isEmpty ? '-' : value, style: textTheme.bodyLarge),
          ],
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Condition report'),
        actions: [
          if (_isOwner) ...[
            IconButton(
              key: ReportDetailsScreen.editButtonKey,
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: busy ? null : _edit,
            ),
            IconButton(
              key: ReportDetailsScreen.deleteButtonKey,
              tooltip: 'Delete',
              icon: _isDeleting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.delete_outline),
              onPressed: busy ? null : _delete,
            ),
          ],
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(report.displayTitle, style: textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'by ${report.createdByName} (${report.createdByEmail}) '
              'on ${report.dateLabel}',
              style: textTheme.bodyMedium?.copyWith(color: AppColors.mutedText),
            ),
            const SizedBox(height: 24),
            if (report.hasPhoto) ...[
              _PhotoView(photos: _photos),
              const SizedBox(height: 24),
            ],
            field('General condition', report.condition),
            field('Artist', report.artist),
            field('Medium', report.medium),
            field(
              'Structure / surface issues',
              report.issues.isEmpty
                  ? 'None selected'
                  : report.issues.join(', '),
            ),
            field('Notes', report.notes),
            const SizedBox(height: 8),
            PrimaryButton(
              key: ReportDetailsScreen.exportButtonKey,
              label: 'EXPORT PDF',
              isLoading: _isExporting,
              onPressed: _isDeleting ? null : _export,
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoView extends StatelessWidget {
  const _PhotoView({required this.photos});

  final Future<List<Uint8List>> photos;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<List<Uint8List>>(
      future: photos,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const SizedBox(
            height: 250,
            child: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final images = snapshot.data ?? [];

        if (snapshot.hasError || images.isEmpty) {
          return const Text(
            "Couldn't load photos.",
            style: TextStyle(
              color: AppColors.mutedText,
            ),
          );
        }

        return Column(
          children: [
            for (final image in images) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.memory(
                  image,
                  height: 250,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }
}
