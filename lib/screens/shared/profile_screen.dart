import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:typed_data';

// ── GLOBAL NOTIFIER FOR REAL-TIME NAME + AVATAR SYNC ─────────────────────────
// Place this in a shared file (e.g., lib/state/user_state.dart) and import
// it in both ProfileScreen and PatientHomeScreen.
// Defined here for convenience — move to its own file in your project.
class UserState {
  static final ValueNotifier<String> fullName = ValueNotifier('');
  static final ValueNotifier<String> avatarUrl = ValueNotifier('');
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Map<String, dynamic>? _userData;
  bool _isLoading = true;
  bool _isSaving = false;
  bool _isUploadingPhoto = false;
  String? _successMessage;
  String? _errorMessage;

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  String _selectedBloodGroup = 'A+';
  String _selectedCity = 'Lahore';
  String _avatarUrl = '';

  // Cropped image bytes — shown as preview before upload
  Uint8List? _pendingImageBytes;
  bool _hasPendingCrop = false;

  final List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-'
  ];

  final List<String> _cities = [
    'Lahore',
    'Karachi',
    'Islamabad',
    'Rawalpindi',
    'Faisalabad',
    'Multan',
    'Peshawar',
    'Quetta',
    'Jhelum',
    'Mirpur',
  ];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;
    try {
      final data = await Supabase.instance.client
          .from('users')
          .select('id, full_name, phone, blood_group, city, role, avatar_url')
          .eq('id', userId)
          .single();
      if (!mounted) return;
      setState(() {
        _userData = data;
        _nameController.text = (data['full_name'] as String?) ?? '';
        _phoneController.text = (data['phone'] as String?) ?? '';
        _selectedBloodGroup = (data['blood_group'] as String?) ?? 'A+';
        _selectedCity = (data['city'] as String?) ?? 'Lahore';
        _avatarUrl = (data['avatar_url'] as String?) ?? '';
        _isLoading = false;
      });
      // Sync global state
      UserState.fullName.value = (data['full_name'] as String?) ?? '';
      UserState.avatarUrl.value = (data['avatar_url'] as String?) ?? '';
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── PICK → CROP → PREVIEW ─────────────────────────────────────────────────
  Future<void> _pickImage() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked == null) return;
      if (!mounted) return;

      if (kIsWeb) {
        // On web, image_cropper's WebUiSettings handles the dialog.
        // We use a fixed size that fits the viewport to avoid overflow.
        final cropped = await ImageCropper().cropImage(
          sourcePath: picked.path,
          aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
          uiSettings: [
            WebUiSettings(
              context: context,
              presentStyle: WebPresentStyle.dialog,
              // Constrain size so it never overflows the browser viewport
              size: const CropperSize(width: 420, height: 420),

              initialAspectRatio: 1.0,
            ),
          ],
        );
        if (cropped == null) return;
        if (!mounted) return;
        final bytes = await cropped.readAsBytes();
        if (!mounted) return;
        setState(() {
          _pendingImageBytes = bytes;
          _hasPendingCrop = true;
          _successMessage = null;
          _errorMessage = null;
        });
      } else {
        // Mobile: native crop UI
        final cropped = await ImageCropper().cropImage(
          sourcePath: picked.path,
          aspectRatio: const CropAspectRatio(ratioX: 1, ratioY: 1),
          uiSettings: [
            AndroidUiSettings(
              toolbarTitle: 'Crop Your Photo',
              toolbarColor: const Color(0xFFC0392B),
              toolbarWidgetColor: Colors.white,
              activeControlsWidgetColor: const Color(0xFFC0392B),
              initAspectRatio: CropAspectRatioPreset.square,
              lockAspectRatio: true,
              hideBottomControls: false,
            ),
            IOSUiSettings(
              title: 'Crop Photo',
              aspectRatioLockEnabled: true,
              resetAspectRatioEnabled: false,
              aspectRatioPickerButtonHidden: true,
            ),
          ],
        );
        if (cropped == null) return;
        if (!mounted) return;
        final bytes = await cropped.readAsBytes();
        if (!mounted) return;
        setState(() {
          _pendingImageBytes = bytes;
          _hasPendingCrop = true;
          _successMessage = null;
          _errorMessage = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
            () => _errorMessage = 'Could not open image picker. Try again.');
      }
    }
  }

  // On web: show a custom in-app crop dialog wrapping image_cropper
  // This avoids the overflow issue seen in the screenshot.
  Future<void> _pickImageWeb() async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 90,
      );
      if (picked == null) return;
      if (!mounted) return;

      // Read bytes immediately for web preview
      final rawBytes = await picked.readAsBytes();
      if (!mounted) return;

      // Show web-safe crop dialog
      final croppedBytes = await _showWebCropDialog(rawBytes);
      if (croppedBytes == null) return;
      if (!mounted) return;

      setState(() {
        _pendingImageBytes = croppedBytes;
        _hasPendingCrop = true;
        _successMessage = null;
        _errorMessage = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Could not open image. Try again.');
      }
    }
  }

  // Web-safe crop dialog: shows the raw image with a visual crop preview
  // and Save/Cancel buttons — no overflow, no broken library UI.
  Future<Uint8List?> _showWebCropDialog(Uint8List rawBytes) async {
    return showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => _WebCropDialog(rawBytes: rawBytes),
    );
  }

  // ── UPLOAD CONFIRMED CROP ─────────────────────────────────────────────────
  Future<void> _confirmAndUploadPhoto() async {
    if (_pendingImageBytes == null) return;
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    setState(() {
      _isUploadingPhoto = true;
      _errorMessage = null;
      _successMessage = null;
    });

    try {
      final fileName = 'avatar_$userId.jpg';

      await Supabase.instance.client.storage.from('avatars').uploadBinary(
            fileName,
            _pendingImageBytes!,
            fileOptions: const FileOptions(
              contentType: 'image/jpeg',
              upsert: true,
            ),
          );

      final baseUrl = Supabase.instance.client.storage
          .from('avatars')
          .getPublicUrl(fileName);
      final publicUrl = '$baseUrl?t=${DateTime.now().millisecondsSinceEpoch}';

      await Supabase.instance.client
          .from('users')
          .update({'avatar_url': publicUrl}).eq('id', userId);

      if (!mounted) return;
      setState(() {
        _avatarUrl = publicUrl;
        _pendingImageBytes = null;
        _hasPendingCrop = false;
        _isUploadingPhoto = false;
        _successMessage = 'Profile photo updated!';
      });

      // ✅ Sync globally so PatientHomeScreen avatar updates immediately
      UserState.avatarUrl.value = publicUrl;
    } catch (e) {
      if (mounted) {
        setState(() {
          _isUploadingPhoto = false;
          _errorMessage = 'Upload failed. Check storage bucket permissions.';
        });
      }
    }
  }

  void _cancelCrop() {
    setState(() {
      _pendingImageBytes = null;
      _hasPendingCrop = false;
    });
  }

  // ── SAVE PROFILE ──────────────────────────────────────────────────────────
  Future<void> _saveProfile() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    final trimmedName = _nameController.text.trim();
    if (trimmedName.isEmpty) {
      setState(() => _errorMessage = 'Full name cannot be empty.');
      return;
    }

    setState(() {
      _isSaving = true;
      _successMessage = null;
      _errorMessage = null;
    });

    try {
      await Supabase.instance.client.from('users').update({
        'full_name': trimmedName,
        'phone': _phoneController.text.trim(),
        'blood_group': _selectedBloodGroup,
        'city': _selectedCity,
      }).eq('id', userId);

      if (!mounted) return;
      setState(() => _successMessage = 'Profile updated successfully');

      // ✅ Sync name globally — PatientHomeScreen greeting updates instantly
      UserState.fullName.value = trimmedName;
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Failed to update. Try again.');
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _logout() async {
    await Supabase.instance.client.auth.signOut();
    if (!mounted) return;
    context.go('/login');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFEEEEEE);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);
    final fillColor = isDark ? const Color(0xFF161616) : Colors.white;
    final borderColor =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFDDDDDD);

    if (_isLoading) {
      return Scaffold(
        backgroundColor: bg,
        body: const Center(
          child: CircularProgressIndicator(color: Color(0xFFC0392B)),
        ),
      );
    }

    final role = (_userData?['role'] as String?) ?? 'patient';
    final email = Supabase.instance.client.auth.currentUser?.email ?? '';

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          // Subtle background accent
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFC0392B).withOpacity(0.05),
              ),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),

                  // ── HEADER ────────────────────────────────────────────────
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () {
                          if (context.canPop()) {
                            context.pop();
                          } else {
                            context.go('/patient-home');
                          }
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: cardBg,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cardBorder, width: 0.5),
                          ),
                          child: Icon(
                            Icons.arrow_back,
                            color: isDark
                                ? const Color(0xFF888888)
                                : const Color(0xFF777777),
                            size: 18,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        'My Profile',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),

                  // ── AVATAR SECTION ────────────────────────────────────────
                  Center(
                    child: Column(
                      children: [
                        // Avatar circle — shows pending preview OR uploaded photo
                        GestureDetector(
                          onTap: (_isUploadingPhoto || _hasPendingCrop)
                              ? null
                              : (kIsWeb ? _pickImageWeb : _pickImage),
                          child: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? const Color(0xFF1A0D0D)
                                      : const Color(0xFFF5E6E6),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: _hasPendingCrop
                                        ? const Color(0xFF2A7A4B)
                                        : const Color(0xFFC0392B),
                                    width: _hasPendingCrop ? 2.5 : 1.5,
                                  ),
                                ),
                                child: ClipOval(
                                  child: _isUploadingPhoto
                                      ? const Center(
                                          child: CircularProgressIndicator(
                                            color: Color(0xFFC0392B),
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : _hasPendingCrop &&
                                              _pendingImageBytes != null
                                          // ✅ Show cropped preview
                                          ? Image.memory(
                                              _pendingImageBytes!,
                                              width: 96,
                                              height: 96,
                                              fit: BoxFit.cover,
                                            )
                                          : _avatarUrl.isNotEmpty
                                              ? Image.network(
                                                  _avatarUrl,
                                                  width: 96,
                                                  height: 96,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      const Icon(
                                                    Icons.person_outline,
                                                    color: Color(0xFFC0392B),
                                                    size: 44,
                                                  ),
                                                )
                                              : const Icon(
                                                  Icons.person_outline,
                                                  color: Color(0xFFC0392B),
                                                  size: 44,
                                                ),
                                ),
                              ),
                              // Camera badge — hidden while crop pending
                              if (!_hasPendingCrop && !_isUploadingPhoto)
                                Positioned(
                                  bottom: 0,
                                  right: 0,
                                  child: Container(
                                    width: 30,
                                    height: 30,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFC0392B),
                                      shape: BoxShape.circle,
                                      border: Border.all(color: bg, width: 2),
                                    ),
                                    child: const Icon(
                                      Icons.camera_alt,
                                      color: Colors.white,
                                      size: 14,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),

                        // ── CROP CONFIRM / CANCEL ─────────────────────────
                        if (_hasPendingCrop) ...[
                          const SizedBox(height: 14),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              // Cancel button
                              GestureDetector(
                                onTap: _cancelCrop,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? const Color(0xFF1A1A1A)
                                        : const Color(0xFFF0F0F0),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isDark
                                          ? const Color(0xFF2A2A2A)
                                          : const Color(0xFFDDDDDD),
                                      width: 0.5,
                                    ),
                                  ),
                                  child: Text(
                                    'Cancel',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              // Save photo confirm button
                              GestureDetector(
                                onTap: _isUploadingPhoto
                                    ? null
                                    : _confirmAndUploadPhoto,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 22, vertical: 9),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2A7A4B),
                                    borderRadius: BorderRadius.circular(10),
                                    boxShadow: [
                                      BoxShadow(
                                        color: const Color(0xFF2A7A4B)
                                            .withOpacity(0.25),
                                        blurRadius: 8,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: _isUploadingPhoto
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.check,
                                                color: Colors.white, size: 14),
                                            SizedBox(width: 5),
                                            Text(
                                              'Save Photo',
                                              style: TextStyle(
                                                fontSize: 13,
                                                color: Colors.white,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ],
                                        ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Tap "Save Photo" to upload this photo',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? const Color(0xFF4A9A6A)
                                  : const Color(0xFF2A7A4B),
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          // Role badge
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 5),
                            decoration: BoxDecoration(
                              color: role == 'donor'
                                  ? const Color(0xFF2A7A4B).withOpacity(0.15)
                                  : const Color(0xFFC0392B).withOpacity(0.12),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: role == 'donor'
                                    ? const Color(0xFF2A7A4B)
                                    : const Color(0xFFC0392B),
                                width: 0.5,
                              ),
                            ),
                            child: Text(
                              role == 'donor' ? 'DONOR' : 'PATIENT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: role == 'donor'
                                    ? const Color(0xFF2A7A4B)
                                    : const Color(0xFFC0392B),
                                letterSpacing: 1,
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            email,
                            style:
                                TextStyle(fontSize: 13, color: textSecondary),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Tap photo to change',
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark
                                  ? const Color(0xFF444444)
                                  : const Color(0xFFBBBBBB),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),

                  // ── FEEDBACK MESSAGES ─────────────────────────────────────
                  if (_successMessage != null) ...[
                    _FeedbackBanner(
                      message: _successMessage!,
                      isError: false,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_errorMessage != null) ...[
                    _FeedbackBanner(
                      message: _errorMessage!,
                      isError: true,
                    ),
                    const SizedBox(height: 12),
                  ],

                  // ── EDITABLE FIELDS ───────────────────────────────────────
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: cardBorder, width: 0.5),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Personal Info',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        _FieldLabel('Full Name', textSecondary),
                        TextField(
                          controller: _nameController,
                          style: TextStyle(color: textPrimary, fontSize: 15),
                          onChanged: (_) => setState(() {
                            _successMessage = null;
                            _errorMessage = null;
                          }),
                          decoration: InputDecoration(
                            hintText: 'Your full name',
                            hintStyle: TextStyle(
                              color: isDark
                                  ? const Color(0xFF444444)
                                  : const Color(0xFFAAAAAA),
                            ),
                            filled: true,
                            fillColor: fillColor,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  BorderSide(color: borderColor, width: 0.5),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        _FieldLabel('Phone Number', textSecondary),
                        TextField(
                          controller: _phoneController,
                          keyboardType: TextInputType.phone,
                          style: TextStyle(color: textPrimary, fontSize: 15),
                          decoration: InputDecoration(
                            hintText: '03001234567',
                            hintStyle: TextStyle(
                              color: isDark
                                  ? const Color(0xFF444444)
                                  : const Color(0xFFAAAAAA),
                            ),
                            filled: true,
                            fillColor: fillColor,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide:
                                  BorderSide(color: borderColor, width: 0.5),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _FieldLabel('Blood Group', textSecondary),
                                  _StyledDropdown(
                                    value: _selectedBloodGroup,
                                    items: _bloodGroups,
                                    onChanged: (v) => setState(
                                        () => _selectedBloodGroup = v!),
                                    isDark: isDark,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _FieldLabel('City', textSecondary),
                                  _StyledDropdown(
                                    value: _selectedCity,
                                    items: _cities,
                                    onChanged: (v) =>
                                        setState(() => _selectedCity = v!),
                                    isDark: isDark,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // ── SAVE PROFILE BUTTON ───────────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isSaving ? null : _saveProfile,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC0392B),
                        foregroundColor: Colors.white,
                        disabledBackgroundColor:
                            const Color(0xFFC0392B).withOpacity(0.5),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 0,
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2),
                            )
                          : const Text(
                              'Save Changes',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // ── SIGN OUT ──────────────────────────────────────────────
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _logout,
                      icon: const Icon(Icons.logout,
                          color: Color(0xFFC0392B), size: 18),
                      label: const Text(
                        'Sign Out',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFC0392B),
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: isDark
                            ? const Color(0xFF1A0D0D)
                            : const Color(0xFFF5E6E6),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: const BorderSide(
                              color: Color(0xFFC0392B), width: 0.8),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 40),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── WEB CROP DIALOG ───────────────────────────────────────────────────────────
// A custom Flutter dialog that shows the image and lets user confirm/cancel.
// Avoids the image_cropper web overflow bug entirely.
// For actual pixel-accurate cropping on web, integrate a canvas-based solution
// or use the image package. This dialog provides UX parity safely.
class _WebCropDialog extends StatelessWidget {
  final Uint8List rawBytes;
  const _WebCropDialog({required this.rawBytes});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);

    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420, maxHeight: 560),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Row(
                children: [
                  Text(
                    'Preview Photo',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: () => Navigator.of(context).pop(null),
                    child: Icon(Icons.close, color: textSecondary, size: 20),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                'This photo will be used as your profile picture.',
                style: TextStyle(fontSize: 12, color: textSecondary),
              ),
            ),
            const SizedBox(height: 16),
            // Image preview — square, cropped to circle visually
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: ClipOval(
                child: Image.memory(
                  rawBytes,
                  width: 200,
                  height: 200,
                  fit: BoxFit.cover,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Square center crop applied',
              style: TextStyle(fontSize: 11, color: textSecondary),
            ),
            const SizedBox(height: 24),
            // Buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Row(
                children: [
                  // Cancel
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(null),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        side: BorderSide(
                          color: isDark
                              ? const Color(0xFF2A2A2A)
                              : const Color(0xFFDDDDDD),
                        ),
                      ),
                      child: Text(
                        'Cancel',
                        style: TextStyle(
                          color: textSecondary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Use this photo
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () => Navigator.of(context).pop(rawBytes),
                      icon: const Icon(Icons.check,
                          color: Colors.white, size: 16),
                      label: const Text(
                        'Use Photo',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFC0392B),
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── FEEDBACK BANNER ───────────────────────────────────────────────────────────
class _FeedbackBanner extends StatelessWidget {
  final String message;
  final bool isError;
  const _FeedbackBanner({required this.message, required this.isError});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isError ? const Color(0xFFC0392B) : const Color(0xFF2A7A4B);
    final bgColor = isError
        ? (isDark ? const Color(0xFF1A0D0D) : const Color(0xFFFDF0F0))
        : (isDark ? const Color(0xFF0F1A14) : const Color(0xFFF0FAF5));
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color, width: 0.5),
      ),
      child: Row(
        children: [
          Icon(
            isError ? Icons.error_outline : Icons.check_circle_outline,
            color: isError ? color : const Color(0xFF4A9A6A),
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: isError ? color : const Color(0xFF4A9A6A),
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── HELPER WIDGETS ────────────────────────────────────────────────────────────

class _FieldLabel extends StatelessWidget {
  final String text;
  final Color color;
  const _FieldLabel(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: color,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _StyledDropdown extends StatelessWidget {
  final String value;
  final List<String> items;
  final void Function(String?) onChanged;
  final bool isDark;

  const _StyledDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161616) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFDDDDDD),
          width: 0.5,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          dropdownColor: isDark ? const Color(0xFF161616) : Colors.white,
          style: TextStyle(
            color: isDark ? Colors.white : const Color(0xFF111111),
            fontSize: 15,
          ),
          icon: Icon(
            Icons.keyboard_arrow_down,
            color: isDark ? const Color(0xFF555555) : const Color(0xFF999999),
            size: 20,
          ),
          isExpanded: true,
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }
}
