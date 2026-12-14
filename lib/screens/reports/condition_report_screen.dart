import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:flutter/services.dart';

import '../../auth/app_user.dart';
import '../../reports/condition_report.dart';
import '../../reports/report_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/primary_button.dart';
import 'dart:ui' as ui;

class ConditionReportScreen extends StatefulWidget {
  const ConditionReportScreen({
    super.key,
    required this.user,
    required this.reportRepository,
    this.artist = '',
    this.title = '',
  });

  final AppUser user;
  final ReportRepository reportRepository;
  final String artist;
  final String title;

  static const saveButtonKey = Key('condition_report_save');

  static const conditions = [
    'Excellent',
    'Very Good',
    'Good',
    'Fair',
    'Poor',
    'Stable',
    'Unstable',
  ];

  static const issueOptions = [
    'Abrasions',
    'Broken',
    'Chipped',
    'Cracked',
    'Dirty',
    'Faded',
    'Holes/tears',
    'Missing pieces',
    'Mold/mildew',
    'Paint loss',
    'Scratches',
    'Stained',
    'Warped',
    'Water damage',
    'Other',
  ];

  @override
  State<ConditionReportScreen> createState() => _ConditionReportScreenState();
}

class _RawPhoto {
  const _RawPhoto(this.rgba, this.width, this.height);

  final Uint8List rgba;
  final int width;
  final int height;
}

Uint8List _encodeJpeg(_RawPhoto photo) {
  final image = img.Image.fromBytes(
    width: photo.width,
    height: photo.height,
    bytes: photo.rgba.buffer,
    bytesOffset: photo.rgba.offsetInBytes,
    numChannels: 4,
  );
  return img.encodeJpg(image, quality: 70);
}

class DrawingLine{
  final List<Offset> points;
  final Color color;

  DrawingLine({
    required this.points,
    required this.color,
  });
}

class _ConditionReportScreenState extends State<ConditionReportScreen> {
  late final _artistController = TextEditingController(text: widget.artist);
  late final _titleController = TextEditingController(text: widget.title);
  final _objectNumberController = TextEditingController();
  final _mediumController = TextEditingController();
  final _notesController = TextEditingController();

  String? _condition;
  final Set<String> _issues = {};
  bool _isSaving = false;
  List<File> _images = [];
  final ImagePicker _picker = ImagePicker();

  @override
  void dispose() {
    _artistController.dispose();
    _titleController.dispose();
    _objectNumberController.dispose();
    _mediumController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  String get _today {
    final d = DateTime.now();
    return '${d.month}/${d.day}/${d.year}';
  }

  Future<void> _takePicture() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 70,
      );

      if (image != null) {
        setState(() {
          _images.add(File(image.path),
        );
          _allLines.add([]);

        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Unable to access camera: $e')));
      }
    }
  }

  Widget _colorButton(Color color, VoidCallback onTap){
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: Colors.white,
            width: 2,
          ),
        ),
      ),
    );
  }

  List<List<DrawingLine>> _allLines = [];
  Color _selectedColor = AppColors.orange;
  List<Offset> _currentPoints = [];
  Size _displayImageSize = Size.zero;
  int _selectedImageIndex = 0;

  Future<List<Uint8List>> _buildAllAnnotatedImages() async {
    List<Uint8List> photos = [];

    for (int i = 0; i < _images.length; i++) {
      _selectedImageIndex = i;

      final photo = await _buildAnnotatedImage();

      if (photo != null) {
        photos.add(photo);
      }
    }

    return photos;
  }

  Future<Uint8List?> _buildAnnotatedImage() async {
    if (_images.isEmpty) return null;

    final bytes = await _images[_selectedImageIndex].readAsBytes();
    if (_allLines[_selectedImageIndex].isEmpty || _displayImageSize.isEmpty) return bytes;

    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    final ui.Image originalImage = frame.image;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    
    //Draw Photo
    canvas.drawImage(
      originalImage,
      Offset.zero,
      Paint(),
    );

    

    final scaleX =
    originalImage.width / _displayImageSize.width;

    final scaleY = 
    originalImage.height / _displayImageSize.height;
    //Draw Markups
    for (final line in _allLines[_selectedImageIndex]) {
      final paint = Paint()
      ..color = line.color
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;

      for (int i = 0; i < line.points.length - 1; i++) {
        canvas.drawLine(
          Offset(
            line.points[i].dx * scaleX,
            line.points[i].dy * scaleY,
          ),
           Offset(
            line.points[i + 1].dx * scaleX,
            line.points[i + 1].dy * scaleY,
          ),
          paint,
        );
      }
    }

    final picture = recorder.endRecording();
    final annotatedImage = await picture.toImage(
      originalImage.width,
      originalImage.height,
    );

    final byteData = await annotatedImage.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (byteData == null) return null;

    return compute(
      _encodeJpeg,
      _RawPhoto(
        byteData.buffer.asUint8List(
          byteData.offsetInBytes,
          byteData.lengthInBytes,
        ),
        annotatedImage.width,
        annotatedImage.height,
      ),
    );
  }
  
  //Pop-up for Mark-up editing
  Future<void> _openMarkupEditor(int index) async {
    _selectedImageIndex = index;
    if (_images.isEmpty) return;

    await showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, dialogSetState){
            return Dialog(
              insetPadding: const EdgeInsets.all(8),
              child: SizedBox(
                width: double.maxFinite,
                height: MediaQuery.of(context).size.height * .8,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [

                      // Toolbar
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                        children: [
                          _colorButton(
                            Colors.red,
                            () => dialogSetState(() {
                              _selectedColor = Colors.red;
                            }),
                          ),
                           _colorButton(
                            Colors.green,
                            () => dialogSetState(() {
                              _selectedColor = Colors.green;
                            }),
                          ),
                           _colorButton(
                            Colors.yellow,
                            () => dialogSetState(() {
                              _selectedColor = Colors.yellow;
                            }),
                          ),
                           _colorButton(
                            Colors.blue,
                            () => dialogSetState(() {
                              _selectedColor = Colors.blue;
                            }),
                          ),

                          IconButton(
                            icon: const Icon(Icons.undo),
                            onPressed: () {
                              dialogSetState(() {
                                if (_allLines[_selectedImageIndex].isNotEmpty) {
                                  _allLines[_selectedImageIndex].removeLast();
                                }
                              });
                            },
                          ),

                          IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              dialogSetState(() {
                                _allLines[_selectedImageIndex].clear();
                              });
                            },
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      SizedBox(
                        height: 500,
                        child: LayoutBuilder(
                          builder: (context, constraints) {

                            _displayImageSize = Size(
                              constraints.maxWidth,
                              constraints.maxHeight,
                            );

                            return GestureDetector(
                              onPanStart: (details) {
                                _currentPoints = [details.localPosition];
                              },

                              onPanUpdate: (details) {
                                dialogSetState(() {
                                  _currentPoints.add(
                                    details.localPosition,
                                  );
                                });
                              },

                              onPanEnd: (_) {
                                dialogSetState(() {
                                  _allLines[_selectedImageIndex].add(
                                    DrawingLine(
                                      points: List.from(_currentPoints),
                                      color: _selectedColor,
                                    ),
                                  );

                                  _currentPoints = [];
                                });
                              },

                              child: Stack(
                                fit: StackFit.expand,
                                children: [

                                  Image.file(
                                    _images[_selectedImageIndex],
                                    fit: BoxFit.contain,
                                  ),

                                  CustomPaint(
                                    painter: DrawingPainter(
                                      [
                                        ..._allLines[_selectedImageIndex],

                                        if (_currentPoints.isNotEmpty)
                                          DrawingLine(
                                            points: _currentPoints,
                                            color: _selectedColor,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),

                      const SizedBox(height: 12),

                      FilledButton(
                        onPressed: () {
                          Navigator.pop(context);
                        },
                        child: const Text('DONE'),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveReport() async {
    final objectNumber = int.tryParse(_objectNumberController.text.trim());
    if (objectNumber == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter the object number.')),
      );
      return;
    }
    if (_condition == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please choose a general condition.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final photos = await _buildAllAnnotatedImages();
      if (!mounted) return;

      /*Testing For Markup Saving
      showDialog(
        context: context,
        builder: (_) => AlertDialog(
          content: photo != null
              ? Image.memory(photo)
              : const Text('Photo is null'),
        ),
      );
      return;*/

      final report = ConditionReport(
        objectNumber: objectNumber,
        artist: _artistController.text.trim(),
        title: _titleController.text.trim(),
        medium: _mediumController.text.trim(),
        condition: _condition!,
        issues: _issues.toList(),
        notes: _notesController.text.trim(),
        createdAt: DateTime.now(),
        createdByUid: widget.user.uid,
        createdByName: widget.user.greetingName,
        createdByEmail: widget.user.email,
        hasPhoto: photos.isNotEmpty,
      );
      await widget.reportRepository.saveReport(report, photos: photos);

      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Report saved.')));
      Navigator.of(context).pop();
    } on ReportException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Condition report')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          children: [
            Text('Date: $_today', style: textTheme.bodyMedium),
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
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _takePicture,
              icon: const Icon(Icons.camera_alt),
              label: const Text('TAKE PHOTO'),
            ),

            const SizedBox(height: 16),

            if (_images.isNotEmpty) ...[
              // Edit Button
              for (int i = 0; i < _images.length; i++) ...[
                Stack(
                  alignment: Alignment.center,
                  children: [
                    Image.file(
                      _images[i],
                      height: 180,
                      fit: BoxFit.cover,
                    ),

                    Container(
                      color: Colors.black45,
                      child: const Text(
                        'EDIT PICTURE'
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 12),

                OutlinedButton.icon(
                  icon: const Icon(Icons.edit),
                  label: Text('EDIT PHOTO ${i + 1}'),
                  onPressed: () => _openMarkupEditor(i),
                ),
              ]
            ],

            const SizedBox(height: 20),


            // Saves to Firestore
            PrimaryButton(
              key: ConditionReportScreen.saveButtonKey,
              label: 'SAVE REPORT',
              isLoading: _isSaving,
              onPressed: _saveReport,
            ),
          ],
        ),
      ),
    );
  }
}

class DrawingPainter extends CustomPainter {
  final List<DrawingLine> lines;

  DrawingPainter(this.lines);

  @override
  void paint(Canvas canvas, Size size){
    for (final line in lines) {
      final paint = Paint()
      ..color = line.color
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;

      for (int i = 0; i < line.points.length - 1; i++){
        canvas.drawLine(
          line.points[i],
          line.points[i + 1],
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) {
    return true;
  }


}
