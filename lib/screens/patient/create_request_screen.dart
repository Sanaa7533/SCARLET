import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../services/request_service.dart';
import '../../services/ai_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class CreateRequestScreen extends StatefulWidget {
  const CreateRequestScreen({super.key});

  @override
  State<CreateRequestScreen> createState() => _CreateRequestScreenState();
}

class _CreateRequestScreenState extends State<CreateRequestScreen> {
  final _hospitalController = TextEditingController();
  final _conditionController = TextEditingController();
  bool _isLoading = false;
  String _selectedBloodGroup = 'A+';
  String _selectedCity = 'Lahore';
  String _selectedUrgency = 'high';

  // ── Validation errors ──────────────────────────────────────────────────────
  String? _hospitalError;
  String? _conditionError;
  String? _generalError;

  List<Map<String, String>> _filteredHospitals = [];
  bool _showSuggestions = false;

  // AI state
  String? _aiPrediction;
  bool _isAIPredicting = false;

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

  final Map<String, List<Map<String, String>>> _hospitalsByCity = {
    'Lahore': [
      {'name': 'Mayo Hospital', 'address': 'Nila Gumbad, Anarkali, Lahore'},
      {'name': 'Jinnah Hospital', 'address': 'Jail Road, Lahore'},
      {'name': 'Services Hospital', 'address': 'Jail Road, Lahore'},
      {'name': 'Lahore General Hospital', 'address': 'Ferozepur Road, Lahore'},
      {'name': 'Sir Ganga Ram Hospital', 'address': 'Queens Road, Lahore'},
      {
        'name': 'Shaukat Khanum Cancer Hospital',
        'address': 'Johar Town, Lahore'
      },
      {'name': 'Doctors Hospital', 'address': '152-G, Canal Bank Road, Lahore'},
      {
        'name': 'Hameed Latif Hospital',
        'address': '14 Abu Bakar Block, Garden Town, Lahore'
      },
      {'name': 'Ittefaq Hospital', 'address': 'Model Town, Lahore'},
      {'name': 'Sheikh Zayed Hospital', 'address': 'University Avenue, Lahore'},
      {
        'name': 'Punjab Institute of Neurosciences',
        'address': 'Ferozepur Road, Lahore'
      },
      {
        'name': 'Pakistan Kidney & Liver Institute',
        'address': 'Bhobatian Chowk, Lahore'
      },
    ],
    'Karachi': [
      {'name': 'Civil Hospital Karachi', 'address': 'Boulton Market, Karachi'},
      {
        'name': 'Jinnah Postgraduate Medical Centre',
        'address': 'Rafiqui Shaheed Road, Karachi'
      },
      {
        'name': 'Aga Khan University Hospital',
        'address': 'Stadium Road, Karachi'
      },
      {'name': 'Liaquat National Hospital', 'address': 'Stadium Road, Karachi'},
      {'name': 'South City Hospital', 'address': 'Block 3, Clifton, Karachi'},
      {'name': 'Ziauddin Hospital', 'address': 'Clifton, Karachi'},
      {
        'name': 'Patel Hospital',
        'address': 'St-18, Block-4, Gulshan-e-Iqbal, Karachi'
      },
      {'name': 'Indus Hospital', 'address': 'Korangi, Karachi'},
      {
        'name': 'Karachi Institute of Heart Diseases',
        'address': 'National Stadium Road, Karachi'
      },
      {'name': 'Darul Sehat Hospital', 'address': 'Gulshan-e-Iqbal, Karachi'},
    ],
    'Islamabad': [
      {
        'name': 'Pakistan Institute of Medical Sciences (PIMS)',
        'address': 'G-8, Islamabad'
      },
      {'name': 'Shifa International Hospital', 'address': 'H-8/4, Islamabad'},
      {
        'name': 'Quaid-e-Azam International Hospital',
        'address': 'Peshawar Road, Islamabad'
      },
      {'name': 'Ali Medical Centre', 'address': 'G-8 Markaz, Islamabad'},
      {'name': 'Federal Government Polyclinic', 'address': 'G-6, Islamabad'},
      {'name': 'Maroof International Hospital', 'address': 'E-8, Islamabad'},
      {'name': 'KRL Hospital', 'address': 'Kanna Pul, Islamabad'},
      {
        'name': 'Medikay Heart & General Hospital',
        'address': 'F-8 Markaz, Islamabad'
      },
    ],
    'Rawalpindi': [
      {'name': 'Benazir Bhutto Hospital', 'address': 'Murree Road, Rawalpindi'},
      {'name': 'Holy Family Hospital', 'address': 'Satellite Town, Rawalpindi'},
      {
        'name': 'Combined Military Hospital (CMH)',
        'address': 'The Mall, Rawalpindi'
      },
      {
        'name': 'District Headquarters Hospital',
        'address': 'Tipu Road, Rawalpindi'
      },
      {
        'name': 'Rawalpindi Institute of Cardiology',
        'address': 'Rawal Road, Rawalpindi'
      },
      {'name': 'Bilal Hospital', 'address': '6th Road, Rawalpindi'},
      {
        'name': 'Mian Muhammad Trust Hospital',
        'address': 'Peshawar Road, Rawalpindi'
      },
    ],
    'Faisalabad': [
      {'name': 'Allied Hospital', 'address': 'Jail Road, Faisalabad'},
      {
        'name': 'DHQ Hospital Faisalabad',
        'address': 'People Colony, Faisalabad'
      },
      {
        'name': 'Punjab Institute of Cardiology',
        'address': 'Satiana Road, Faisalabad'
      },
      {
        'name': 'National Hospital Faisalabad',
        'address': 'Kohinoor City, Faisalabad'
      },
      {'name': 'Aziz Fatima Hospital', 'address': 'Kutchery Road, Faisalabad'},
      {'name': 'ABWA Hospital', 'address': 'Jaranwala Road, Faisalabad'},
    ],
    'Multan': [
      {'name': 'Nishtar Hospital', 'address': 'Nishtar Road, Multan'},
      {
        'name': 'Children Hospital Multan',
        'address': 'Nishtar Medical University, Multan'
      },
      {'name': 'DHQ Hospital Multan', 'address': 'LMQ Road, Multan'},
      {'name': 'Bakhtawar Amin Hospital', 'address': 'Bosan Road, Multan'},
      {'name': 'Ibn Sina Hospital', 'address': 'Gulgasht Colony, Multan'},
    ],
    'Peshawar': [
      {
        'name': 'Lady Reading Hospital',
        'address': 'Grand Trunk Road, Peshawar'
      },
      {
        'name': 'Khyber Teaching Hospital',
        'address': 'Peshawar Medical College Road, Peshawar'
      },
      {'name': 'Hayatabad Medical Complex', 'address': 'Hayatabad, Peshawar'},
      {'name': 'Pakistan Railway Hospital', 'address': 'GT Road, Peshawar'},
      {
        'name': 'Rehman Medical Institute',
        'address': 'Phase 5, Hayatabad, Peshawar'
      },
    ],
    'Quetta': [
      {
        'name': 'Sandeman Provincial Hospital',
        'address': 'Zarghoon Road, Quetta'
      },
      {'name': 'Civil Hospital Quetta', 'address': 'Mission Road, Quetta'},
      {
        'name': 'Combined Military Hospital Quetta',
        'address': 'Cantt Area, Quetta'
      },
      {'name': 'Bolan Medical Complex', 'address': 'Brewery Road, Quetta'},
      {'name': 'Fatima Jinnah Hospital', 'address': 'Jinnah Road, Quetta'},
    ],
    'Jhelum': [
      {'name': 'DHQ Hospital Jhelum', 'address': 'Jada, Jhelum'},
      {
        'name': 'Jhelum Doctors Hospital',
        'address': 'Old GT Road, Mohalla Islampura, Jhelum'
      },
      {
        'name': 'Sarmad Hospital',
        'address': 'Major Akram Shaheed Road, Islampura, Jhelum'
      },
      {
        'name': 'Sahara Hospital & Diagnostic Centre',
        'address': 'Old GT Road, Jada, Jhelum'
      },
      {
        'name': 'Mirza Hospital',
        'address': 'Shandar Chowk, Model Colony, Jhelum'
      },
      {'name': 'Al-Shifa Hospital Jhelum', 'address': 'GT Road, Jhelum'},
    ],
    'Mirpur': [
      {'name': 'DHQ Hospital Mirpur', 'address': 'New Mirpur City, Mirpur AJK'},
      {
        'name': 'Mirpur City Hospital',
        'address': 'Allama Iqbal Road, Mirpur AJK'
      },
      {'name': 'Sheikh Khalifa Bin Zayed Hospital', 'address': 'Mirpur, AJK'},
      {'name': 'Azad Kashmir Combined Hospital', 'address': 'Mirpur, AJK'},
      {
        'name': 'Al-Khidmat Hospital Mirpur',
        'address': 'Main Chowk, Mirpur AJK'
      },
    ],
  };

  // ── Validation ─────────────────────────────────────────────────────────────
  bool _validateForm() {
    setState(() {
      _hospitalError = null;
      _conditionError = null;
      _generalError = null;
    });

    bool valid = true;

    final hospital = _hospitalController.text.trim();
    if (hospital.isEmpty) {
      setState(() => _hospitalError = 'Please enter the hospital name');
      valid = false;
    } else if (hospital.length < 3) {
      setState(
          () => _hospitalError = 'Hospital name must be at least 3 characters');
      valid = false;
    } else if (RegExp(r'^[0-9]+$').hasMatch(hospital)) {
      setState(() => _hospitalError = 'Enter a valid hospital name');
      valid = false;
    }

    return valid;
  }

  void _onHospitalChanged(String value) {
    setState(() {
      _hospitalError = null;
      if (value.trim().isEmpty) {
        _filteredHospitals = [];
        _showSuggestions = false;
        return;
      }
      final cityHospitals = _hospitalsByCity[_selectedCity] ?? [];
      _filteredHospitals = cityHospitals
          .where((h) => h['name']!.toLowerCase().contains(value.toLowerCase()))
          .toList();
      _showSuggestions = _filteredHospitals.isNotEmpty;
    });
  }

  void _selectHospital(Map<String, String> hospital) {
    setState(() {
      _hospitalController.text = hospital['name']!;
      _showSuggestions = false;
      _filteredHospitals = [];
      _hospitalError = null;
    });
  }

  Future<void> _getAIPrediction() async {
    // Validate hospital before AI prediction
    if (_hospitalController.text.trim().isEmpty) {
      setState(() => _hospitalError = 'Enter hospital name first');
      return;
    }
    setState(() {
      _isAIPredicting = true;
      _aiPrediction = null;
      _conditionError = null;
    });
    try {
      final result = AIService.predictUnitsNeeded(
        bloodGroup: _selectedBloodGroup,
        urgency: _selectedUrgency,
        hospital: _hospitalController.text.trim(),
        condition: _conditionController.text.trim().isEmpty
            ? 'Not specified'
            : _conditionController.text.trim(),
      );
      if (mounted) setState(() => _aiPrediction = result);
    } catch (e) {
      if (mounted) {
        setState(() =>
            _aiPrediction = 'AI unavailable. Please specify units manually.');
      }
    } finally {
      if (mounted) setState(() => _isAIPredicting = false);
    }
  }

  Future<void> _submitRequest() async {
    // Run full validation before submitting
    if (!_validateForm()) return;

    setState(() => _isLoading = true);

    try {
      // Check for existing active request
      final existing = await Supabase.instance.client
          .from('requests')
          .select('id')
          .eq('patient_id', Supabase.instance.client.auth.currentUser!.id)
          .inFilter('status', ['pending', 'accepted']).limit(1);

      if ((existing as List).isNotEmpty) {
        setState(() {
          _isLoading = false;
          _generalError =
              'You already have an active request. Cancel or complete it first.';
        });
        return;
      }

      final request = await RequestService.createRequest(
        bloodGroup: _selectedBloodGroup,
        unitsNeeded: 1,
        hospital: _hospitalController.text.trim(),
        city: _selectedCity,
        urgency: _selectedUrgency,
        notes: _conditionController.text.trim().isNotEmpty
            ? _conditionController.text.trim()
            : null,
      );

      if (!mounted) return;
      context.go('/live-request/${request.id}');
    } catch (e) {
      if (mounted) {
        String msg = 'Failed to submit request. Please try again.';
        final err = e.toString();

        if (err.contains('idx_one_active_request_per_patient') ||
            err.contains('duplicate key')) {
          msg =
              'You already have an active request. Cancel or complete it first.';
        } else if (err.contains('wait a moment')) {
          msg = 'Please wait a moment before submitting another request.';
        }

        setState(() {
          _isLoading = false;
          _generalError = msg;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _hospitalController.dispose();
    _conditionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const brand = Color(0xFFC0392B);
    const aiColor = Color(0xFF7D3C98);

    final bg = isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF5F5F5);
    final cardBg = isDark ? const Color(0xFF161616) : Colors.white;
    final cardBorder =
        isDark ? const Color(0xFF2A2A2A) : const Color(0xFFE0E0E0);
    final textPrimary = isDark ? Colors.white : const Color(0xFF111111);
    final textSecondary =
        isDark ? const Color(0xFF888888) : const Color(0xFF777777);
    final textMuted =
        isDark ? const Color(0xFF666666) : const Color(0xFF999999);
    final iconMuted =
        isDark ? const Color(0xFF555555) : const Color(0xFFAAAAAA);
    final inputHint =
        isDark ? const Color(0xFF444444) : const Color(0xFFBBBBBB);
    final dividerColor =
        isDark ? const Color(0xFF1E1E1E) : const Color(0xFFEEEEEE);

    Widget buildLabel(String text) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(text,
              style: TextStyle(
                  fontSize: 13,
                  color: textSecondary,
                  fontWeight: FontWeight.w500)),
        );

    Widget buildErrorText(String? error) {
      if (error == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: 6, left: 4),
        child: Row(
          children: [
            const Icon(Icons.error_outline, color: brand, size: 13),
            const SizedBox(width: 4),
            Expanded(
              child: Text(error,
                  style: const TextStyle(color: brand, fontSize: 12)),
            ),
          ],
        ),
      );
    }

    Widget buildDropdown(String value, List<String> items,
            void Function(String?) onChanged) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cardBorder, width: 0.5),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              dropdownColor: cardBg,
              style: TextStyle(color: textPrimary, fontSize: 15),
              icon: Icon(Icons.keyboard_arrow_down, color: iconMuted, size: 20),
              isExpanded: true,
              items: items
                  .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                  .toList(),
              onChanged: onChanged,
            ),
          ),
        );

    Widget buildUrgencySelector() => Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedUrgency = 'high'),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  margin: const EdgeInsets.only(right: 8),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: _selectedUrgency == 'high' ? brand : cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: _selectedUrgency == 'high' ? brand : cardBorder,
                        width: 0.5),
                  ),
                  child: Column(children: [
                    Icon(Icons.emergency,
                        color: _selectedUrgency == 'high'
                            ? Colors.white
                            : iconMuted,
                        size: 24),
                    const SizedBox(height: 6),
                    Text('URGENT',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedUrgency == 'high'
                                ? Colors.white
                                : iconMuted,
                            letterSpacing: 1)),
                    const SizedBox(height: 2),
                    Text('Zaroori — Needed immediately',
                        style: TextStyle(
                            fontSize: 11,
                            color: _selectedUrgency == 'high'
                                ? Colors.white70
                                : textMuted)),
                  ]),
                ),
              ),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _selectedUrgency = 'medium'),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: BoxDecoration(
                    color: _selectedUrgency == 'medium'
                        ? const Color(0xFF2A7A4B)
                        : cardBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: _selectedUrgency == 'medium'
                            ? const Color(0xFF2A7A4B)
                            : cardBorder,
                        width: 0.5),
                  ),
                  child: Column(children: [
                    Icon(Icons.schedule,
                        color: _selectedUrgency == 'medium'
                            ? Colors.white
                            : iconMuted,
                        size: 24),
                    const SizedBox(height: 6),
                    Text('NORMAL',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: _selectedUrgency == 'medium'
                                ? Colors.white
                                : iconMuted,
                            letterSpacing: 1)),
                    const SizedBox(height: 2),
                    Text('Within 24 hours',
                        style: TextStyle(
                            fontSize: 11,
                            color: _selectedUrgency == 'medium'
                                ? Colors.white70
                                : textMuted)),
                  ]),
                ),
              ),
            ),
          ],
        );

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                  shape: BoxShape.circle, color: brand.withOpacity(0.06)),
            ),
          ),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      GestureDetector(
                        onTap: () => context.go('/patient-home'),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(10),
                              border:
                                  Border.all(color: cardBorder, width: 0.5)),
                          child: Icon(Icons.arrow_back,
                              color: textSecondary, size: 18),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text('Request Blood',
                          style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                              letterSpacing: -0.5)),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Text('Fill the details\nbelow.',
                      style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                          height: 1.1,
                          letterSpacing: -1)),
                  const SizedBox(height: 6),
                  Text('Donors in your city will be notified instantly.',
                      style: TextStyle(fontSize: 13, color: textMuted)),
                  const SizedBox(height: 32),

                  // ── General error ──
                  if (_generalError != null) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A0D0D)
                            : const Color(0xFFFDF0F0),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                            color: brand.withOpacity(0.5), width: 0.5),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.error_outline,
                              color: brand, size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(_generalError!,
                                style: const TextStyle(
                                    color: brand, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  buildLabel('How urgent is this?'),
                  buildUrgencySelector(),
                  const SizedBox(height: 24),

                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              buildLabel('Blood Group'),
                              buildDropdown(
                                  _selectedBloodGroup,
                                  _bloodGroups,
                                  (v) =>
                                      setState(() => _selectedBloodGroup = v!)),
                            ]),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              buildLabel('City'),
                              buildDropdown(_selectedCity, _cities, (v) {
                                setState(() {
                                  _selectedCity = v!;
                                  _hospitalController.clear();
                                  _filteredHospitals = [];
                                  _showSuggestions = false;
                                });
                              }),
                            ]),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),

                  // ── Hospital field ──
                  buildLabel('Hospital Name'),
                  Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: _hospitalError != null ? brand : cardBorder,
                          width: _hospitalError != null ? 1 : 0.5),
                    ),
                    child: TextField(
                      controller: _hospitalController,
                      style: TextStyle(color: textPrimary),
                      onChanged: _onHospitalChanged,
                      decoration: InputDecoration(
                        hintText: 'Type hospital name...',
                        hintStyle: TextStyle(color: inputHint),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        suffixIcon: _hospitalController.text.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.close,
                                    color: iconMuted, size: 18),
                                onPressed: () => setState(() {
                                  _hospitalController.clear();
                                  _filteredHospitals = [];
                                  _showSuggestions = false;
                                }),
                              )
                            : Icon(Icons.local_hospital_outlined,
                                color: inputHint, size: 18),
                      ),
                    ),
                  ),
                  buildErrorText(_hospitalError),

                  // ── Hospital suggestions ──
                  if (_showSuggestions) ...[
                    const SizedBox(height: 4),
                    Container(
                      decoration: BoxDecoration(
                          color: cardBg,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cardBorder, width: 0.5)),
                      child: Column(
                        children: _filteredHospitals.map((hospital) {
                          final isLast = hospital == _filteredHospitals.last;
                          return GestureDetector(
                            onTap: () => _selectHospital(hospital),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                border: isLast
                                    ? null
                                    : Border(
                                        bottom: BorderSide(
                                            color: dividerColor, width: 0.5)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.local_hospital_outlined,
                                      color: brand, size: 16),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(hospital['name']!,
                                              style: TextStyle(
                                                  color: textPrimary,
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w500)),
                                          const SizedBox(height: 2),
                                          Text(hospital['address']!,
                                              style: TextStyle(
                                                  color: textMuted,
                                                  fontSize: 11)),
                                        ]),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],

                  // ── AI Section ──
                  const SizedBox(height: 24),
                  buildLabel(
                      'Medical Condition (optional — helps AI predict units)'),
                  Container(
                    decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: cardBorder, width: 0.5)),
                    child: TextField(
                      controller: _conditionController,
                      style: TextStyle(color: textPrimary),
                      decoration: InputDecoration(
                        hintText: 'e.g. Surgery, accident, thalassemia...',
                        hintStyle: TextStyle(color: inputHint),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 14),
                        suffixIcon: Icon(Icons.medical_information_outlined,
                            color: inputHint, size: 18),
                      ),
                    ),
                  ),
                  buildErrorText(_conditionError),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: _isAIPredicting ? null : _getAIPrediction,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A0D2E)
                            : const Color(0xFFF5EEF8),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: aiColor.withOpacity(0.4), width: 0.5),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _isAIPredicting
                              ? SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                      color: aiColor, strokeWidth: 2))
                              : Icon(Icons.auto_awesome,
                                  color: aiColor, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            _isAIPredicting
                                ? 'AI Analyzing...'
                                : 'AI: Predict Units Needed',
                            style: TextStyle(
                                color: aiColor,
                                fontWeight: FontWeight.w600,
                                fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (_aiPrediction != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF1A0D2E)
                            : const Color(0xFFF5EEF8),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: aiColor.withOpacity(0.3), width: 0.5),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.auto_awesome, color: aiColor, size: 16),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(_aiPrediction!,
                                style: TextStyle(
                                    color: aiColor, fontSize: 13, height: 1.6)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F1A14)
                          : const Color(0xFFF0FAF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: isDark
                              ? const Color(0xFF1A3A28)
                              : const Color(0xFFB2DFCC),
                          width: 0.5),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.info_outline,
                            color: Color(0xFF2A7A4B), size: 18),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'All available donors with matching blood group in $_selectedCity will be notified immediately.',
                            style: const TextStyle(
                                fontSize: 12,
                                color: Color(0xFF2A7A4B),
                                height: 1.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _submitRequest,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: brand,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  color: Colors.white, strokeWidth: 2))
                          : const Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.water_drop,
                                    color: Colors.white, size: 18),
                                SizedBox(width: 8),
                                Text('Send Request Now',
                                    style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700)),
                              ],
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
