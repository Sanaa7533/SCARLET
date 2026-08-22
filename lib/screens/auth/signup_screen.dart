import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';
import '../../app/theme_provider.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  bool _isLoading = false;
  bool _obscurePassword = true;

  String? _nameError;
  String? _phoneError;
  String? _emailError;
  String? _passwordError;
  String? _generalError;

  String _selectedRole = 'patient';
  String _selectedBloodGroup = 'A+';
  String _selectedCity = 'Lahore';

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

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w.+\-]+@[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}$')
        .hasMatch(email.trim());
  }

  bool _isValidPhone(String phone) {
    final cleaned = phone.replaceAll(RegExp(r'[\s\-]'), '');
    return RegExp(r'^(0)?3[0-9]{9}$').hasMatch(cleaned);
  }

  // ── Password strength checker ─────────────────────────────────────────────
  String? _getPasswordError(String password) {
    if (password.isEmpty) return 'Password is required';
    if (password.length < 8) return 'Password must be at least 8 characters';
    if (!RegExp(r'[A-Za-z]').hasMatch(password)) {
      return 'Password must contain at least one letter';
    }
    if (!RegExp(r'[0-9]').hasMatch(password)) {
      return 'Password must contain at least one number';
    }
    return null;
  }

  // ── Password strength indicator ───────────────────────────────────────────
  int _passwordStrength(String password) {
    int score = 0;
    if (password.length >= 8) score++;
    if (password.length >= 12) score++;
    if (RegExp(r'[A-Z]').hasMatch(password)) score++;
    if (RegExp(r'[0-9]').hasMatch(password)) score++;
    if (RegExp(r'[!@#\$&*~]').hasMatch(password)) score++;
    return score;
  }

  Color _strengthColor(int score) {
    if (score <= 1) return const Color(0xFFC0392B);
    if (score <= 3) return const Color(0xFFF39C12);
    return const Color(0xFF2A7A4B);
  }

  String _strengthLabel(int score) {
    if (score <= 1) return 'Weak';
    if (score <= 3) return 'Medium';
    return 'Strong';
  }

  bool _validateAll() {
    setState(() {
      _nameError = null;
      _phoneError = null;
      _emailError = null;
      _passwordError = null;
      _generalError = null;
    });

    bool valid = true;

    // Name validation
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      setState(() => _nameError = 'Full name is required');
      valid = false;
    } else if (name.length < 3) {
      setState(() => _nameError = 'Name must be at least 3 characters');
      valid = false;
    } else if (RegExp(r'[0-9]').hasMatch(name)) {
      setState(() => _nameError = 'Name cannot contain numbers');
      valid = false;
    } else if (RegExp(r'[!@#\$&*~_=+<>]').hasMatch(name)) {
      setState(() => _nameError = 'Name cannot contain special characters');
      valid = false;
    }

    // Phone validation
    final phone = _phoneController.text.trim();
    if (phone.isEmpty) {
      setState(() => _phoneError = 'Phone number is required');
      valid = false;
    } else if (!_isValidPhone(phone)) {
      setState(() =>
          _phoneError = 'Enter a valid Pakistani number (e.g. 03001234567)');
      valid = false;
    }

    // Email validation
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _emailError = 'Email is required');
      valid = false;
    } else if (!_isValidEmail(email)) {
      setState(() => _emailError = 'Enter a valid email (e.g. name@gmail.com)');
      valid = false;
    }

    // Password validation — stronger rules
    final pwdError = _getPasswordError(_passwordController.text);
    if (pwdError != null) {
      setState(() => _passwordError = pwdError);
      valid = false;
    }

    return valid;
  }

  Future<void> _signup() async {
    if (!_validateAll()) return;
    setState(() => _isLoading = true);
    try {
      final response = await Supabase.instance.client.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );
      if (response.user == null) {
        setState(() => _generalError = 'Signup failed. Try again.');
        return;
      }
      await Supabase.instance.client.from('users').insert({
        'id': response.user!.id,
        'full_name': _nameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'blood_group': _selectedBloodGroup,
        'city': _selectedCity,
        'role': _selectedRole,
      });
      if (!mounted) return;
      final session = Supabase.instance.client.auth.currentSession;
      if (session != null) {
        if (_selectedRole == 'donor') {
          context.go('/donor-home');
        } else {
          context.go('/patient-home');
        }
      } else {
        if (mounted) {
          setState(() => _generalError =
              'Account created! Check your email to confirm before signing in.');
          _isLoading = false;
        }
      }
    } on AuthException catch (e) {
      String msg = e.message;
      if (msg.contains('already registered') ||
          msg.contains('already exists')) {
        msg = 'This email is already registered. Try signing in.';
      } else if (msg.contains('invalid')) {
        msg = 'Invalid email or password. Please check and try again.';
      }
      setState(() => _generalError = msg);
    } catch (e) {
      setState(() => _generalError = 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Widget _buildLabel(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(text,
          style: TextStyle(
            fontSize: 13,
            color: isDark ? const Color(0xFF888888) : const Color(0xFF555555),
            fontWeight: FontWeight.w500,
          )),
    );
  }

  Widget _buildErrorText(String? error) {
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Color(0xFFC0392B), size: 13),
          const SizedBox(width: 4),
          Expanded(
            child: Text(error,
                style: const TextStyle(color: Color(0xFFC0392B), fontSize: 12)),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleSelector(bool isDark) {
    return Row(
      children: ['patient', 'donor'].map((role) {
        final isSelected = _selectedRole == role;
        return Expanded(
          child: GestureDetector(
            onTap: () => setState(() => _selectedRole = role),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: EdgeInsets.only(right: role == 'patient' ? 8 : 0),
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFFC0392B)
                    : isDark
                        ? const Color(0xFF161616)
                        : const Color(0xFFF0F0F0),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? const Color(0xFFC0392B)
                      : isDark
                          ? const Color(0xFF2A2A2A)
                          : const Color(0xFFDDDDDD),
                  width: 0.5,
                ),
              ),
              child: Column(
                children: [
                  Icon(
                    role == 'patient'
                        ? Icons.personal_injury
                        : Icons.volunteer_activism,
                    color: isSelected
                        ? Colors.white
                        : isDark
                            ? const Color(0xFF555555)
                            : const Color(0xFF888888),
                    size: 22,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    role == 'patient' ? 'I Need Blood' : 'I Donate Blood',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : isDark
                              ? const Color(0xFF555555)
                              : const Color(0xFF888888),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildDropdown(String value, List<String> items,
      void Function(String?) onChanged, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF161616) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
            color: isDark ? const Color(0xFF2A2A2A) : const Color(0xFFDDDDDD),
            width: 0.5),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          dropdownColor: isDark ? const Color(0xFF161616) : Colors.white,
          style: TextStyle(
              color: isDark ? Colors.white : const Color(0xFF111111),
              fontSize: 15),
          icon: Icon(Icons.keyboard_arrow_down,
              color: isDark ? const Color(0xFF555555) : const Color(0xFF999999),
              size: 20),
          isExpanded: true,
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final passwordStrength = _passwordStrength(_passwordController.text);

    return Scaffold(
      body: Stack(
        children: [
          Positioned(
            top: -120,
            right: -120,
            child: Container(
              width: 350,
              height: 350,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFFC0392B).withOpacity(0.07),
              ),
            ),
          ),
          Positioned(
            top: 48,
            right: 24,
            child: GestureDetector(
              onTap: () => context.read<ThemeProvider>().toggle(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF161616)
                      : const Color(0xFFFFFFFF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF2A2A2A)
                        : const Color(0xFFDDDDDD),
                    width: 0.5,
                  ),
                ),
                child: Icon(
                  isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                  color: isDark
                      ? const Color(0xFF888888)
                      : const Color(0xFF555555),
                  size: 20,
                ),
              ),
            ),
          ),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SafeArea(
                child: SingleChildScrollView(
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: KeyboardListener(
                    focusNode: FocusNode(),
                    onKeyEvent: (event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.enter) {
                        _signup();
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 48),
                        GestureDetector(
                          onTap: () => context.go('/login'),
                          child: Icon(Icons.arrow_back,
                              color: isDark
                                  ? const Color(0xFF555555)
                                  : const Color(0xFF777777)),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          'Create\naccount.',
                          style: TextStyle(
                            fontSize: 36,
                            fontWeight: FontWeight.w700,
                            color:
                                isDark ? Colors.white : const Color(0xFF111111),
                            letterSpacing: -1,
                            height: 1.1,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Join SCARLET. Save a life today.',
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark
                                ? const Color(0xFF666666)
                                : const Color(0xFF777777),
                          ),
                        ),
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
                                  color: const Color(0xFFC0392B), width: 0.5),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.error_outline,
                                    color: Color(0xFFC0392B), size: 16),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(_generalError!,
                                      style: const TextStyle(
                                          color: Color(0xFFC0392B),
                                          fontSize: 13)),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        _buildLabel('I am a...', isDark),
                        _buildRoleSelector(isDark),
                        const SizedBox(height: 20),

                        // ── Full Name ──
                        _buildLabel('Full Name', isDark),
                        TextField(
                          controller: _nameController,
                          focusNode: _nameFocus,
                          style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF111111)),
                          textCapitalization: TextCapitalization.words,
                          onSubmitted: (_) =>
                              FocusScope.of(context).requestFocus(_phoneFocus),
                          onChanged: (_) => setState(() => _nameError = null),
                          decoration: InputDecoration(
                            hintText: 'Your full name',
                            hintStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFF444444)
                                    : const Color(0xFFAAAAAA)),
                            filled: true,
                            fillColor:
                                isDark ? const Color(0xFF161616) : Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: _nameError != null
                                    ? const Color(0xFFC0392B)
                                    : isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD),
                                width: 0.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                          ),
                        ),
                        _buildErrorText(_nameError),
                        const SizedBox(height: 20),

                        // ── Phone ──
                        _buildLabel('Phone Number', isDark),
                        TextField(
                          controller: _phoneController,
                          focusNode: _phoneFocus,
                          keyboardType: TextInputType.phone,
                          style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF111111)),
                          onSubmitted: (_) =>
                              FocusScope.of(context).requestFocus(_emailFocus),
                          onChanged: (_) => setState(() => _phoneError = null),
                          decoration: InputDecoration(
                            hintText: '03001234567',
                            hintStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFF444444)
                                    : const Color(0xFFAAAAAA)),
                            filled: true,
                            fillColor:
                                isDark ? const Color(0xFF161616) : Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: _phoneError != null
                                    ? const Color(0xFFC0392B)
                                    : isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD),
                                width: 0.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                          ),
                        ),
                        _buildErrorText(_phoneError),
                        const SizedBox(height: 20),

                        // ── Blood Group + City ──
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLabel('Blood Group', isDark),
                                  _buildDropdown(
                                      _selectedBloodGroup,
                                      _bloodGroups,
                                      (v) => setState(
                                          () => _selectedBloodGroup = v!),
                                      isDark),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  _buildLabel('City', isDark),
                                  _buildDropdown(
                                      _selectedCity,
                                      _cities,
                                      (v) => setState(() => _selectedCity = v!),
                                      isDark),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),

                        // ── Email ──
                        _buildLabel('Email', isDark),
                        TextField(
                          controller: _emailController,
                          focusNode: _emailFocus,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF111111)),
                          onSubmitted: (_) => FocusScope.of(context)
                              .requestFocus(_passwordFocus),
                          onChanged: (_) => setState(() => _emailError = null),
                          decoration: InputDecoration(
                            hintText: 'name@gmail.com',
                            hintStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFF444444)
                                    : const Color(0xFFAAAAAA)),
                            filled: true,
                            fillColor:
                                isDark ? const Color(0xFF161616) : Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: _emailError != null
                                    ? const Color(0xFFC0392B)
                                    : isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD),
                                width: 0.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                          ),
                        ),
                        _buildErrorText(_emailError),
                        const SizedBox(height: 20),

                        // ── Password ──
                        _buildLabel('Password', isDark),
                        TextField(
                          controller: _passwordController,
                          focusNode: _passwordFocus,
                          obscureText: _obscurePassword,
                          style: TextStyle(
                              color: isDark
                                  ? Colors.white
                                  : const Color(0xFF111111)),
                          onSubmitted: (_) => _signup(),
                          onChanged: (_) =>
                              setState(() => _passwordError = null),
                          decoration: InputDecoration(
                            hintText: '••••••••',
                            hintStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFF444444)
                                    : const Color(0xFFAAAAAA)),
                            filled: true,
                            fillColor:
                                isDark ? const Color(0xFF161616) : Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: BorderSide(
                                color: _passwordError != null
                                    ? const Color(0xFFC0392B)
                                    : isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD),
                                width: 0.5,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(
                                  color: Color(0xFFC0392B), width: 1),
                            ),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off
                                    : Icons.visibility,
                                color: isDark
                                    ? const Color(0xFF555555)
                                    : const Color(0xFF999999),
                                size: 20,
                              ),
                              onPressed: () => setState(
                                  () => _obscurePassword = !_obscurePassword),
                            ),
                          ),
                        ),
                        _buildErrorText(_passwordError),

                        // ── Password strength bar ─────────────────────────
                        if (_passwordController.text.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: passwordStrength / 5,
                                    backgroundColor: isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFEEEEEE),
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                        _strengthColor(passwordStrength)),
                                    minHeight: 4,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Text(
                                _strengthLabel(passwordStrength),
                                style: TextStyle(
                                    fontSize: 11,
                                    color: _strengthColor(passwordStrength),
                                    fontWeight: FontWeight.w600),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Min 8 chars, 1 letter, 1 number',
                            style: TextStyle(
                                fontSize: 11,
                                color: isDark
                                    ? const Color(0xFF555555)
                                    : const Color(0xFFAAAAAA)),
                          ),
                        ],

                        const SizedBox(height: 32),
                        _AnimatedButton(
                          onTap: _isLoading ? null : _signup,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2),
                                )
                              : const Text(
                                  'Create Account',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              'Already have an account? ',
                              style: TextStyle(
                                  color: isDark
                                      ? const Color(0xFF555555)
                                      : const Color(0xFF777777),
                                  fontSize: 14),
                            ),
                            GestureDetector(
                              onTap: () => context.go('/login'),
                              child: const Text(
                                'Sign In',
                                style: TextStyle(
                                  color: Color(0xFFC0392B),
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 40),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedButton extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  const _AnimatedButton({required this.onTap, required this.child});

  @override
  State<_AnimatedButton> createState() => _AnimatedButtonState();
}

class _AnimatedButtonState extends State<_AnimatedButton>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
      lowerBound: 0.0,
      upperBound: 0.03,
    );
    _scale = Tween<double>(begin: 1.0, end: 0.97).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => _controller.forward(),
      onTapUp: (_) {
        _controller.reverse();
        widget.onTap?.call();
      },
      onTapCancel: () => _controller.reverse(),
      child: ScaleTransition(
        scale: _scale,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: widget.onTap == null
                ? const Color(0xFF8B1A1A)
                : const Color(0xFFC0392B),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Center(child: widget.child),
        ),
      ),
    );
  }
}
