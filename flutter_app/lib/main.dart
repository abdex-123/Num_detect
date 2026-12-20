
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material';
import 'package:image_picker/image_picker.dart';
import 'package:http/http.dart' as http;

void main() {
  runApp(const ArabicDigitRecognizerApp());
}

class ArabicDigitRecognizerApp extends StatelessWidget {
  const ArabicDigitRecognizerApp({Key? key}) : super(key: key);

  @override
  Widget build(BuildContext ThemeData context) {
    return MaterialApp(
      title: 'Arabic-Indic Digit Recognition',
      theme: ThemeData(
        primarySwatch: Colors.indigo,
        scaffoldBackgroundColor: Colors.grey[100],
      ),
      home: const RecognitionHomeScreen(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class RecognitionHomeScreen extends StatefulWidget {
  const RecognitionHomeScreen({Key? key}) : super(key: key);

  @override
  State<RecognitionHomeScreen> createState() => _RecognitionHomeScreenState();
}

class _RecognitionHomeScreenState extends State<RecognitionHomeScreen> {
  File? _selectedImage;
  bool _isLoading = false;
  String _selectedModel = 'Augmented MobileNetV2';

  String? _predictedEnglish;
  String? _predictedArabic;
  String? _confidence;
  String? _digitsDetected;
  String? _annotatedImageBase64;

  final ImagePicker _picker = ImagePicker();
  
  // Change this to your hosted API endpoint (e.g. Render, AWS, Ngrok)
  final String _apiURL = 'http://YOUR_API_IP_OR_DOMAIN:5000/predict';

  Future<void> _pickImage(ImageSource source) async {
    final pickedFile = await _picker.pickImage(source: source);
    if (pickedFile != null) {
      setState(() {
        _selectedImage = File(pickedFile.path);
        _clearPreviousResults();
      });
    }
  }

  void _clearPreviousResults() {
    _predictedEnglish = null;
    _predictedArabic = null;
    _confidence = null;
    _digitsDetected = null;
    _annotatedImageBase64 = null;
  }

  Future<void> _sendImageToAPI() async {
    if (_selectedImage == null) return;

    setState(() {
      _isLoading = true;
    });

    try {
      final bytes = await _selectedImage!.readAsBytes();
      String base64Image = base64Encode(bytes);

      final response = await http.post(
        Uri.parse(_apiURL),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'image': base64Image,
          'model_name': _selectedModel,
        }),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> responseData = jsonDecode(response.body);
        if (responseData.containsKey('error')) {
          _showError(responseData['error']);
        } else {
          setState(() {
            _predictedEnglish = responseData['predicted_english'];
            _predictedArabic = responseData['predicted_arabic'];
            _confidence = responseData['confidence'];
            _digitsDetected = responseData['digits_detected'].toString();
            _annotatedImageBase64 = responseData['annotated_image'];
          });
        }
      } else {
        _showError('Server connection error. Please try again.');
      }
    } catch (e) {
      _showError('Failed to connect to backend.');
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.redAccent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Arabic Digit Recognizer'),
        centerTitle: true,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              elevation: 4,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedModel,
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        setState(() {
                          _selectedModel = newValue;
                        });
                      }
                    },
                    items: <String>['Custom CNN', 'MobileNetV2', 'Augmented MobileNetV2']
                        .map<DropdownMenuItem<String>>((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
                      );
                    }).toList(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            // Image Preview
            Container(
              height: 250,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(15),
                boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 6)],
              ),
              child: _annotatedImageBase64 != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(15),
                      child: Image.memory(base64Decode(_annotatedImageBase64!), fit: BoxFit.contain),
                    )
                  : _selectedImage != null
                      ? ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: Image.file(_selectedImage!, fit: BoxFit.contain),
                        )
                      : const Center(child: Text('No image selected', style: TextStyle(color: Colors.grey))),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Camera'),
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
                ),
                ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library),
                  label: const Text('Gallery'),
                  style: ElevatedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12)),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (_selectedImage != null && _annotatedImageBase64 == null)
              ElevatedButton(
                onPressed: _isLoading ? null : _sendImageToAPI,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.indigo,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _isLoading
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('RECOGNIZE NUMBER', style: TextStyle(fontSize: 16, color: Colors.white)),
              ),
            if (_predictedEnglish != null)
              Card(
                elevation: 4,
                margin: const EdgeInsets.only(top: 24),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
                child: Padding(
                  padding: const EdgeInsets.all(16.0),
                  child: Column(
                    children: [
                      const Text('Recognition Results', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.indigo)),
                      const Divider(),
                      ListTile(
                        title: const Text('Predicted Arabic Digits'),
                        trailing: Text(_predictedArabic ?? '', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green)),
                      ),
                      ListTile(
                        title: const Text('English Output'),
                        trailing: Text(_predictedEnglish ?? '', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                      ),
                      ListTile(
                        title: const Text('Confidence'),
                        trailing: Text(_confidence ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                      ),
                      ListTile(
                        title: const Text('Digits Detected'),
                        trailing: Text(_digitsDetected ?? '', style: const TextStyle(fontSize: 18)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
