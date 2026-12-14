import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';

import 'condition_report.dart';
import 'report_repository.dart';

class FirestoreReportRepository implements ReportRepository {
  FirestoreReportRepository({FirebaseFirestore? firestore})
    : _db = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  static const int maxPhotoBytes = 900 * 1024;

  CollectionReference<Map<String, dynamic>> get _reports =>
      _db.collection('conditionReports');

  CollectionReference<Map<String, dynamic>> get _photos =>
      _db.collection('conditionReportPhotos');

  @override
  Stream<List<ConditionReport>> watchReports() {
    return _reports
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs.map(_fromDoc).toList());
  }

  ConditionReport _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final createdAt = data['createdAt'];
    return ConditionReport.fromMap(doc.id, {
      ...data,
      'createdAt': createdAt is Timestamp ? createdAt.toDate() : null,
    });
  }

  @override
  Future<String> saveReport(ConditionReport report, {List<Uint8List>? photos}) async {
    if (photos != null) {  
      for (final photo in photos){  
        if (photo != null && photo.length > maxPhotoBytes) {
          throw const ReportException(
            'The photo is too large to save. Please take it again.',
          );
        }
      }
    }

    final reportDoc = _reports.doc();
    final data = report.toMap();
    data['hasPhoto'] = photos != null;
    final batch = _db.batch();
    batch.set(reportDoc, data);
    if (photos != null) {
      for (int i = 0; i < photos.length; i++){
        batch.set(
          _photos.doc('${reportDoc.id}_$i'),
          {
            'photo' : Blob(photos[i]),
            'reportID': reportDoc.id,
            'index': i,
            'createdByUid': report.createdByUid,
          },
        );
      }  
    }

    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw ReportException(_messageFor(e.code));
    }
    return reportDoc.id;
  }

  @override
  Future<List<Uint8List>> loadPhotos(String reportId) async {
    try {
      final snapshot = await _photos.get();
      final photos = <Uint8List>[];

      for (final doc in snapshot.docs){
        final data = doc.data();

        if (data['reportID'] == reportId){
          final photo = data['photo'];

          if (photo is Blob){
            photos.add(photo.bytes);
          }
        }
      }

      return photos;
    } on FirebaseException catch (e) {
      throw ReportException(_messageFor(e.code));
    }
  }

  @override
  Future<void> updateReport(ConditionReport report) async {
    try {
      await _reports.doc(report.id).update({
        'objectNumber': report.objectNumber,
        'artist': report.artist,
        'title': report.title,
        'medium': report.medium,
        'condition': report.condition,
        'issues': report.issues,
        'notes': report.notes,
      });
    } on FirebaseException catch (e) {
      throw ReportException(_messageFor(e.code));
    }
  }

  @override
  Future<void> deleteReport(ConditionReport report) async {
    final batch = _db.batch();

    // Delete the report document
    batch.delete(_reports.doc(report.id));

    if (report.hasPhoto) {
      final snapshot = await _photos
          .where('reportID', isEqualTo: report.id)
          .get();

      for (final doc in snapshot.docs) {
        batch.delete(doc.reference);
      }
    }
    try {
      await batch.commit();
    } on FirebaseException catch (e) {
      throw ReportException(_messageFor(e.code));
    }
  }

  static String _messageFor(String code) {
    switch (code) {
      case 'permission-denied':
        return "You don't have permission to do that. "
            '(Are the Firestore rules published?)';
      case 'not-found':
        return 'This report no longer exists.';
      case 'unavailable':
        return 'No internet connection. Check your connection and try again.';
      default:
        return 'Something went wrong ($code). Please try again.';
    }
  }
}
