import 'package:drone_academy/widgets/scroll_aware_scaffold.dart';
import 'dart:typed_data';
import 'package:animate_do/animate_do.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:cropperx/cropperx.dart';
import 'package:drone_academy/l10n/app_localizations.dart';
import 'package:drone_academy/services/api_service.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart'; // إضافة حزمة المسح

class EditEquipmentScreen extends StatefulWidget {
  final Map<String, dynamic>? equipment;
  const EditEquipmentScreen({super.key, this.equipment});

  @override
  State<EditEquipmentScreen> createState() => _EditEquipmentScreenState();
}

class _EditEquipmentScreenState extends State<EditEquipmentScreen> {
  final ApiService _apiService = ApiService();
  late AppLocalizations l10n;
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _notesController = TextEditingController();
  final _flightHoursController = TextEditingController();
  final _chargeCyclesController = TextEditingController();
  final _barcodeController =
      TextEditingController(); // إضافة متحكم حقل الباركود

  String _selectedType = 'drone';
  String _selectedStatus = 'available';
  String? _imageUrl;
  bool _isUploading = false;
  bool get _isEditing => widget.equipment != null;
  final _cropKey = GlobalKey();

  // ألوان التصميم
  final Color _bgColor = const Color(0xFF111318);
  final Color _cardColor = const Color(0xFF1E2230);
  final Color _primaryColor = const Color(0xFFFF9800);

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final data = widget.equipment!;
      _nameController.text = data['name'] ?? '';
      _notesController.text = data['notes'] ?? '';
      _barcodeController.text =
          data['barcode'] ?? ''; // تعبئة الباركود في التعديل
      _flightHoursController.text = (data['totalFlightHours'] ?? 0).toString();
      _chargeCyclesController.text = (data['totalChargeCycles'] ?? 0)
          .toString();
      _selectedType = data['type'] ?? 'drone';
      _selectedStatus = data['status'] ?? 'available';
      _imageUrl = data['imageUrl'];
    }
  }

  // دالة فتح الكاميرا لمسح الباركود المتقدم والتقريب البصري[cite: 13]
  void _openBarcodeScanner() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (context) => _BarcodeScannerPage(
          onBarcodeScanned: (code) {
            if (code != null) {
              debugPrint('✅ [BARCODE] تم رصد كود تكتيكي: $code');
              if (mounted) {
                setState(() {
                  _barcodeController.text = code;
                });
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('تم رصد الكود بنجاح: $code'),
                    backgroundColor: Colors.green,
                  ),
                );
              }
            }
          },
        ),
      ),
    );
  }

  Future<void> _pickAndUploadImage() async {
    final imagePicker = ImagePicker();
    final pickedFile = await imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (pickedFile == null) return;
    final imageBytes = await pickedFile.readAsBytes();

    if (!mounted) return;
    final Uint8List? croppedBytes = await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ScrollAwareScaffold(
          child: Scaffold(
            backgroundColor: Colors.black,
            appBar: AppBar(
              title: const Text('قص الصورة'),
              backgroundColor: Colors.black,
              actions: [
                IconButton(
                  icon: const Icon(Icons.check, color: Colors.white),
                  onPressed: () async {
                    final c = await Cropper.crop(cropperKey: _cropKey);
                    if (!context.mounted) return;
                    Navigator.pop(context, c);
                  },
                ),
              ],
            ),
            body: Center(
              child: Cropper(
                cropperKey: _cropKey,
                image: Image.memory(imageBytes),
                aspectRatio: 1.0,
                overlayType: OverlayType.rectangle,
              ),
            ),
          ),
        ),
      ),
    );

    if (croppedBytes != null) {
      setState(() => _isUploading = true);
      try {
        final cloudinary = CloudinaryPublic('dvocrpapc', 'ml_default');
        final response = await cloudinary.uploadFile(
          CloudinaryFile.fromBytesData(
            croppedBytes,
            identifier: 'eq_${DateTime.now().millisecondsSinceEpoch}',
            resourceType: CloudinaryResourceType.Image,
          ),
        );
        setState(() {
          _imageUrl = response.secureUrl;
          _isUploading = false;
        });
      } catch (e) {
        setState(() => _isUploading = false);
      }
    }
  }

  Future<void> _saveEquipment() async {
    if (_formKey.currentState!.validate()) {
      final data = {
        'name': _nameController.text,
        'barcode': _barcodeController.text
            .trim(), // حفظ الباركود التكتيكي[cite: 13]
        'type': _selectedType,
        'status': _selectedStatus,
        'imageUrl': _imageUrl ?? '',
        'notes': _notesController.text,
        'totalFlightHours': int.tryParse(_flightHoursController.text) ?? 0,
        'totalChargeCycles': int.tryParse(_chargeCyclesController.text) ?? 0,
        'updatedAt': DateTime.now().toIso8601String(),
      };

      if (_isEditing) {
        await _apiService.updateEquipment(widget.equipment!['id'], data);
      } else {
        data['createdAt'] = DateTime.now().toIso8601String();
        await _apiService.addEquipment(data);
      }
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    l10n = AppLocalizations.of(context)!;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _notesController.dispose();
    _barcodeController.dispose(); // تفريغ متحكم الباركود
    _flightHoursController.dispose();
    _chargeCyclesController.dispose();
    super.dispose();
  }

  /// Optimizes a Cloudinary URL to fetch a smaller, faster-loading image.
  ///
  /// This adds transformations for height, quality, and format to the URL.
  String _getOptimizedImageUrl(String? originalUrl) {
    if (originalUrl == null ||
        originalUrl.isEmpty ||
        !originalUrl.contains('res.cloudinary.com')) {
      return originalUrl ?? '';
    }

    // Split the URL at the /upload/ part to inject transformations
    final parts = originalUrl.split('/upload/');
    if (parts.length == 2) {
      // h_400: height of 400px (for high-dpi screens, as the container is 200)
      // q_auto:good: automatically adjust quality to a good level
      // f_auto: automatically select the best format (like webp)
      const transformations = 'h_400,q_auto:good,f_auto';
      return '${parts[0]}/upload/$transformations/${parts[1]}';
    }

    // Fallback to the original URL if the structure is unexpected
    return originalUrl;
  }

  @override
  Widget build(BuildContext context) {
    final optimizedUrl = _getOptimizedImageUrl(_imageUrl);

    return ScrollAwareScaffold(
      child: Scaffold(
        backgroundColor: _bgColor,
        appBar: AppBar(
          backgroundColor: _bgColor,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          title: Text(
            _isEditing ? l10n.editEquipment : l10n.addEquipment,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              icon: const Icon(Icons.save, color: Colors.green),
              onPressed: _saveEquipment,
            ),
          ],
        ),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              children: [
                // 1. صورة المعدة
                FadeInDown(
                  duration: const Duration(milliseconds: 800),
                  child: Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      Container(
                        height: 200,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: _cardColor,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.05),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: optimizedUrl.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: Image(
                                  image: CachedNetworkImageProvider(
                                    optimizedUrl,
                                  ),
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => Center(
                                    child: Icon(
                                      Icons.precision_manufacturing_outlined,
                                      size: 60,
                                      color: Colors.grey.withValues(alpha: 0.3),
                                    ),
                                  ),
                                ),
                              )
                            : Center(
                                child: Icon(
                                  Icons.precision_manufacturing_outlined,
                                  size: 60,
                                  color: Colors.grey.withValues(alpha: 0.3),
                                ),
                              ),
                      ),
                      if (_isUploading)
                        const Positioned.fill(
                          child: Center(child: CircularProgressIndicator()),
                        ),

                      Padding(
                        padding: const EdgeInsets.all(12.0),
                        child: GestureDetector(
                          onTap: _pickAndUploadImage,
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: _primaryColor,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 5,
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.camera_alt,
                              color: Colors.white,
                              size: 20,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 30),

                // 💥 2. حقل الباركود المطور مع زر الكاميرا (تمت إضافته هنا تكتيكياً)[cite: 13]
                FadeInUp(
                  delay: const Duration(milliseconds: 100),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildInputCard(
                          icon: Icons.qr_code,
                          label: "باركود / QR القطعة",
                          child: TextFormField(
                            controller: _barcodeController,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: InputDecoration(
                              border: InputBorder.none,
                              hintText: "اضغط على الزر الجانبي للمسح الضوئي",
                              hintStyle: TextStyle(color: Colors.grey.shade600),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          backgroundColor: _primaryColor,
                          padding: const EdgeInsets.all(16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                        icon: const Icon(
                          Icons.qr_code_scanner,
                          color: Colors.black,
                        ),
                        onPressed: _openBarcodeScanner,
                        tooltip: 'تصوير الكود والتقريب المتقدم',
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // 3. البيانات الأساسية
                FadeInUp(
                  delay: const Duration(milliseconds: 200),
                  child: _buildInputCard(
                    icon: Icons.label,
                    label: l10n.equipmentName,
                    child: TextFormField(
                      controller: _nameController,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: InputDecoration(
                        border: InputBorder.none,
                        hintText: "مثال: طائرة مافيك 3",
                        hintStyle: TextStyle(color: Colors.grey.shade600),
                      ),
                      validator: (v) => v!.isEmpty ? 'هذا الحقل مطلوب' : null,
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // النوع والحالة
                FadeInUp(
                  delay: const Duration(milliseconds: 300),
                  child: Row(
                    children: [
                      Expanded(
                        child: _buildInputCard(
                          icon: Icons.category,
                          label: l10n.equipmentType,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedType,
                              dropdownColor: const Color(0xFF2C2C2C),
                              style: const TextStyle(color: Colors.white),
                              icon: const Icon(
                                Icons.keyboard_arrow_down,
                                color: Colors.grey,
                              ),
                              isExpanded: true,
                              items: ['drone', 'battery', 'controller', 'other']
                                  .map((t) {
                                    String label = t;
                                    if (t == 'drone') label = 'طائرة درون';
                                    if (t == 'battery') label = 'بطارية';
                                    if (t == 'controller') label = 'وحدة تحكم';
                                    if (t == 'other') label = 'أخرى';
                                    return DropdownMenuItem(
                                      value: t,
                                      child: Text(label),
                                    );
                                  })
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedType = v!),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: _buildInputCard(
                          icon: Icons.info_outline,
                          label: l10n.status,
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: _selectedStatus,
                              dropdownColor: const Color(0xFF2C2C2C),
                              style: TextStyle(
                                color: _getStatusColor(_selectedStatus),
                                fontWeight: FontWeight.bold,
                              ),
                              icon: const Icon(
                                Icons.keyboard_arrow_down,
                                color: Colors.grey,
                              ),
                              isExpanded: true,
                              items: ['available', 'inUse', 'inMaintenance']
                                  .map((s) {
                                    String label = s;
                                    if (s == 'available') label = 'متاح';
                                    if (s == 'inUse') label = 'قيد الاستخدام';
                                    if (s == 'inMaintenance') {
                                      label = 'في الصيانة';
                                    }
                                    return DropdownMenuItem(
                                      value: s,
                                      child: Text(label),
                                    );
                                  })
                                  .toList(),
                              onChanged: (v) =>
                                  setState(() => _selectedStatus = v!),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // حقول ديناميكية
                AnimatedSize(
                  duration: const Duration(milliseconds: 300),
                  child: Column(
                    children: [
                      if (_selectedType == 'drone')
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: FadeInUp(
                            child: _buildInputCard(
                              icon: Icons.access_time,
                              label: l10n.totalFlightHours,
                              child: TextFormField(
                                controller: _flightHoursController,
                                style: const TextStyle(color: Colors.white),
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  hintText: "0",
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (_selectedType == 'battery')
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: FadeInUp(
                            child: _buildInputCard(
                              icon: Icons.battery_charging_full,
                              label: l10n.totalChargeCycles,
                              child: TextFormField(
                                controller: _chargeCyclesController,
                                style: const TextStyle(color: Colors.white),
                                keyboardType: TextInputType.number,
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  hintText: "0",
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Mلاحظات
                FadeInUp(
                  delay: const Duration(milliseconds: 400),
                  child: _buildInputCard(
                    icon: Icons.note,
                    label: l10n.notes,
                    child: TextFormField(
                      controller: _notesController,
                      style: const TextStyle(color: Colors.white),
                      maxLines: 3,
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: "أي ملاحظات إضافية حول الحالة...",
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 40),

                // زر الحفظ الشامل
                FadeInUp(
                  delay: const Duration(milliseconds: 500),
                  child: SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton.icon(
                      onPressed: _saveEquipment,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _primaryColor,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 8,
                      ),
                      icon: const Icon(
                        Icons.save_outlined,
                        color: Colors.black,
                      ),
                      label: Text(
                        l10n.save,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.black,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'available':
        return Colors.greenAccent;
      case 'inUse':
        return Colors.orangeAccent;
      case 'inMaintenance':
        return Colors.redAccent;
      default:
        return Colors.white;
    }
  }

  Widget _buildInputCard({
    required IconData icon,
    required String label,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: _cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black12,
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(icon, color: _primaryColor, size: 18),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(left: 26.0, bottom: 4),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ============== 🔍 صفحة فحص الكود المتقدمة المدمجة بالكامل مع ميزة الـ ZOOM[cite: 13] ============= //

class _BarcodeScannerPage extends StatefulWidget {
  final Function(String? code) onBarcodeScanned;

  const _BarcodeScannerPage({required this.onBarcodeScanned});

  @override
  State<_BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<_BarcodeScannerPage> {
  final MobileScannerController _scannerController = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    facing: CameraFacing.back,
    torchEnabled: false,
  );
  double _zoomScale =
      0.0; // البداية من صفر لرؤية كاملة ثم التحكم بالـ Slider[cite: 13]

  @override
  void dispose() {
    _scannerController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ScrollAwareScaffold(
      child: Scaffold(
        appBar: AppBar(
          title: const Text('امسح باركود / QR القطعة'),
          backgroundColor: const Color(0xFF111318),
          actions: [
            IconButton(
              icon: const Icon(Icons.flash_on, color: Colors.amber),
              onPressed: () => _scannerController.toggleTorch(),
            ),
          ],
        ),
        body: Stack(
          alignment: Alignment.center,
          children: [
            MobileScanner(
              controller: _scannerController,
              onDetect: (capture) {
                final List<Barcode> barcodes = capture.barcodes;
                if (barcodes.isNotEmpty) {
                  widget.onBarcodeScanned(barcodes.first.rawValue);
                }
              },
            ),
            // مؤشر شريط التقريب المطور لقطع الداتا ماتركس الصغيرة[cite: 13]
            Positioned(
              bottom: 40,
              left: 20,
              right: 20,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Icon(Icons.zoom_out, color: Colors.white70),
                        Text(
                          'مستوى التقريب: ${(_zoomScale * 100).toInt()}%',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                        const Icon(Icons.zoom_in, color: Colors.white70),
                      ],
                    ),
                    Slider(
                      value: _zoomScale,
                      min: 0.0,
                      max: 1.0,
                      activeColor: const Color(0xFFFF9800),
                      inactiveColor: Colors.white24,
                      onChanged: (value) {
                        setState(() {
                          _zoomScale = value;
                          _scannerController.setZoomScale(
                            value,
                          ); // دفع مستوى التكبير للعدسة[cite: 13]
                        });
                      },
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
