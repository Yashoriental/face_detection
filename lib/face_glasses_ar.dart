import 'dart:async';
import 'dart:typed_data';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import 'face_detection_painter.dart';

class GlassesARPage extends StatefulWidget {
  const GlassesARPage({super.key});

  @override
  State<GlassesARPage> createState() => GlassesARPageState();
}

class GlassesARPageState extends State<GlassesARPage> {
  late CameraController _cameraController;
  bool _isInitialized = false;
  bool _isProcessing = false;
  List<Face> _faces = [];
  final FaceDetector _faceDetector = FaceDetector(
    options: FaceDetectorOptions(
      enableLandmarks: true,
      enableClassification: true,
      enableContours: true,
      enableTracking: true,
    ),
  );

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  /// Initialize the camera and start streaming frames
  Future<void> _initCamera() async {
    final cameras = await availableCameras();
    _cameraController = CameraController(
      cameras.first,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    await _cameraController.initialize();
    _isInitialized = true;

    // Start streaming frames
    _cameraController.startImageStream(_processCameraImage);
    setState(() {});
  }

  /// Convert CameraImage to InputImage and detect faces
  Future<void> _processCameraImage(CameraImage image) async {
    if (!_isInitialized || _isProcessing) return;
    _isProcessing = true;

    try {
      final WriteBuffer allBytes = WriteBuffer();
      for (var plane in image.planes) {
        allBytes.putUint8List(plane.bytes);
      }
      final bytes = allBytes.done().buffer.asUint8List();

      final Size imageSize = Size(
        image.width.toDouble(),
        image.height.toDouble(),
      );

      // Always use correct rotation for the device
      final camera = _cameraController.description;
      final rotation = _rotationIntToImageRotation(camera.sensorOrientation);

      // Correct input format
      final inputImageFormat =
          InputImageFormat.values.firstWhere((format) => format.rawValue == image.format.raw);

      // Plane metadata
      final planeData = image.planes.map(
        (plane) => InputImagePlaneMetadata(
          bytesPerRow: plane.bytesPerRow,
          height: plane.height,
          width: plane.width,
        ),
      ).toList();

      // Create InputImageData
      final inputImageData = InputImageData(
        size: imageSize,
        imageRotation: rotation,
        inputImageFormat: inputImageFormat,
        planeData: planeData,
      );

      // Build InputImage
      final inputImage =
          InputImage.fromBytes(bytes: bytes, inputImageData: inputImageData);

      // Detect faces
      final faces = await _faceDetector.processImage(inputImage);

      if (mounted) {
        setState(() {
          _faces = faces;
        });
      }
    } catch (e) {
      if (kDebugMode) {
        print('Error processing image: $e');
      }
    } finally {
      _isProcessing = false;
    }
  }

  /// Helper to convert rotation int to ImageRotation enum
  InputImageRotation _rotationIntToImageRotation(int rotation) {
    switch (rotation) {
      case 0:
        return InputImageRotation.rotation0deg;
      case 90:
        return InputImageRotation.rotation90deg;
      case 180:
        return InputImageRotation.rotation180deg;
      case 270:
        return InputImageRotation.rotation270deg;
      default:
        return InputImageRotation.rotation0deg;
    }
  }

  @override
  void dispose() {
    _cameraController.dispose();
    _faceDetector.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          CameraPreview(_cameraController),
          CustomPaint(
            painter: FaceDetectionPainter(
              faces: _faces,
              imageSize: Size(
                _cameraController.value.previewSize!.height,
                _cameraController.value.previewSize!.width,
              ),
              cameraLensDirection: _cameraController.description.lensDirection,
            ),
          ),
          // 3D Glasses Overlay
          if (_faces.isNotEmpty)
            Positioned(
              top: 150,
              left: 50,
              right: 50,
              child: SizedBox(
                height: 200,
                child: ModelViewer(
                  src: 'assets/glasses.glb',
                  autoRotate: false,
                  cameraControls: false,
                  disableZoom: true,
                  ar: false,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
