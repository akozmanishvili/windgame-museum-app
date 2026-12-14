import 'dart:typed_data';

import 'condition_report.dart';

abstract class ReportRepository {
  Stream<List<ConditionReport>> watchReports();

  Future<String> saveReport(ConditionReport report, {List<Uint8List>? photos});

  Future<List<Uint8List>> loadPhotos(String reportId);

  Future<void> updateReport(ConditionReport report);

  Future<void> deleteReport(ConditionReport report);
}

class ReportException implements Exception {
  const ReportException(this.message);

  final String message;

  @override
  String toString() => message;
}
