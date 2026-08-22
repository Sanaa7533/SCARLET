import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import '../../app/theme_provider.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailFocusNode = FocusNode();
  final _passwordFocusNode = FocusNode();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _isResetMode = false;
  bool _resetSent = false;

  bool _showEmailSuggestions = false;

  String? _errorMessage;
  String? _emailError;
  String? _passwordError;

  List<String> _savedEmails = [];
  List<String> _filteredEmails = [];
  Map<String, String> _savedPasswords = {};

  @override
  void initState() {
    super.initState();
    _loadSavedData();

    _emailFocusNode.addListener(() {
      if (_emailFocusNode.hasFocus) {
        _filterEmails(_emailController.text);
        if (_filteredEmails.isNotEmpty) {
          setState(() => _showEmailSuggestions = true);
        }
      } else {
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _showEmailSuggestions = false);
        });
      }
    });

    _emailController.addListener(() {
      _filterEmails(_emailController.text);
    });
  }

  Future<void> _loadSavedData() async {
    final prefs = await SharedPreferences.getInstance();
    final emails = prefs.getStringList('saved_emails') ?? [];
    final Map<String, String> passwords = {};
    for (final email in emails) {
      final pw = prefs.getString('pw_$email');
      if (pw != null) passwords[email] = pw;
    }
    if (!mounted) return;
    setState(() {
      _savedEmails = emails;
      _filteredEmails = List.from(emails);
      _savedPasswords = passwords;
    });
  }

  Future<void> _saveEmail(String email) async {
    if (email.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final emails = prefs.getStringList('saved_emails') ?? [];
    if (!emails.contains(email)) {
      emails.insert(0, email);
      if (emails.length > 5) emails.removeLast();
      await prefs.setStringList('saved_emails', emails);
    }
    if (!mounted) return;
    setState(() {
      _savedEmails = List.from(emails);
      _filteredEmails = List.from(emails);
    });
  }

  Future<void> _savePassword(String email, String password) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('pw_$email', password);
    if (!mounted) return;
    setState(() => _savedPasswords[email] = password);
  }

  Future<void> _removeEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    final emails = prefs.getStringList('saved_emails') ?? [];
    emails.remove(email);
    await prefs.setStringList('saved_emails', emails);
    await prefs.remove('pw_$email');
    if (!mounted) return;
    setState(() {
      _savedEmails = List.from(emails);
      _filteredEmails = List.from(emails);
      _savedPasswords.remove(email);
    });
  }

  void _selectEmail(String email) {
    setState(() {
      _emailController.text = email;
      _emailController.selection =
          TextSelection.fromPosition(TextPosition(offset: email.length));
      _showEmailSuggestions = false;
      _emailError = null;
    });
    if (_savedPasswords.containsKey(email)) {
      _passwordController.text = _savedPasswords[email]!;
    } else {
      _passwordController.clear();
    }
    _passwordFocusNode.requestFocus();
  }

  void _filterEmails(String query) {
    final filtered = query.isEmpty
        ? List<String>.from(_savedEmails)
        : _savedEmails
            .where((e) => e.toLowerCase().contains(query.toLowerCase()))
            .toList();
    setState(() {
      _filteredEmails = filtered;
      _showEmailSuggestions = _emailFocusNode.hasFocus && filtered.isNotEmpty;
    });
  }

  bool _isValidEmail(String email) {
    return RegExp(r'^[\w.+\-]+@[a-zA-Z0-9\-]+\.[a-zA-Z]{2,}$')
        .hasMatch(email.trim());
  }

  Future<void> _askToSaveCredentials(String email, String password) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final shouldSave = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF161616) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Save credentials?',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : const Color(0xFF111111),
          ),
        ),
        content: Text(
          'Save email and password so you can sign in faster next time.',
          style: TextStyle(
            fontSize: 14,
            color: isDark ? const Color(0xFF888888) : const Color(0xFF666666),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Not now',
                style: TextStyle(
                    color: isDark
                        ? const Color(0xFF666666)
                        : const Color(0xFF999999))),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save',
                style: TextStyle(
                    color: Color(0xFFC0392B), fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    if (shouldSave == true) {
      await _saveEmail(email);
      await _savePassword(email, password);
    } else {
      await _saveEmail(email);
    }
  }

  Future<void> _login() async {
    setState(() {
      _errorMessage = null;
      _emailError = null;
      _passwordError = null;
      _showEmailSuggestions = false;
    });

    if (_emailController.text.trim().isEmpty) {
      setState(() => _emailError = 'Email is required');
      return;
    }
    if (!_isValidEmail(_emailController.text.trim())) {
      setState(() => _emailError = 'Enter a valid email (e.g. name@gmail.com)');
      return;
    }
    if (_passwordController.text.isEmpty) {
      setState(() => _passwordError = 'Password is required');
      return;
    }
    if (_passwordController.text.length < 6) {
      setState(() => _passwordError = 'Password must be at least 6 characters');
      return;
    }

    setState(() => _isLoading = true);

    try {
      final email = _emailController.text.trim();
      final password = _passwordController.text.trim();

      final response = await Supabase.instance.client.auth.signInWithPassword(
        email: email,
        password: password,
      );
      if (!mounted) return;

      if (response.session != null) {
        final alreadySaved =
            _savedEmails.contains(email) && _savedPasswords.containsKey(email);
        if (!alreadySaved) {
          await _askToSaveCredentials(email, password);
        }
        if (!mounted) return;

        final user = await Supabase.instance.client
            .from('users')
            .select('role')
            .eq('id', response.user!.id)
            .single();
        if (!mounted) return;

        if (user['role'] == 'donor') {
          context.go('/donor-home');
        } else {
          context.go('/patient-home');
        }
      }
    } on AuthException catch (e) {
      String msg = e.message;
      if (msg.contains('Invalid login') || msg.contains('invalid')) {
        msg = 'Incorrect email or password. Please try again.';
      }
      if (mounted) setState(() => _errorMessage = msg);
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = 'Something went wrong. Try again.');
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendResetEmail() async {
    setState(() {
      _emailError = null;
      _errorMessage = null;
    });

    if (_emailController.text.trim().isEmpty) {
      setState(() => _emailError = 'Enter your email to reset password');
      return;
    }

    if (!_isValidEmail(_emailController.text.trim())) {
      setState(() => _emailError = 'Enter a valid email address');
      return;
    }

    setState(() => _isLoading = true);

    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        _emailController.text.trim(),
      );
    } catch (_) {}

    if (mounted) {
      setState(() {
        _isLoading = false;
        _resetSent = true;
      });
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _emailFocusNode.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Widget _buildLabel(String text, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          color: isDark ? const Color(0xFF888888) : const Color(0xFF555555),
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildErrorText(String? error) {
    if (error == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6, left: 4),
      child: Text(
        error,
        style: const TextStyle(color: Color(0xFFC0392B), fontSize: 12),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      body: Stack(
        children: [
          // background glow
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

          // theme toggle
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

          // main content — ClampingScrollPhysics so it scrolls to end (same as signup)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: SafeArea(
                child: SingleChildScrollView(
                  // ← THE FIX: matches signup screen behaviour
                  physics: const ClampingScrollPhysics(),
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: KeyboardListener(
                    focusNode: FocusNode(),
                    onKeyEvent: (event) {
                      if (event is KeyDownEvent &&
                          event.logicalKey == LogicalKeyboardKey.enter) {
                        _isResetMode ? _sendResetEmail() : _login();
                      }
                    },
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 28),
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: const Color(0xFFC0392B),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.water_drop,
                              color: Colors.white, size: 26),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          _isResetMode ? 'Reset\npassword.' : 'Welcome\nback.',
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
                          _isResetMode
                              ? "We'll send a reset link to your email."
                              : 'Sign in to continue saving lives.',
                          style: TextStyle(
                            fontSize: 14,
                            color: isDark
                                ? const Color(0xFF666666)
                                : const Color(0xFF777777),
                          ),
                        ),
                        const SizedBox(height: 32),

                        if (_errorMessage != null) ...[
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
                            child: Text(_errorMessage!,
                                style: const TextStyle(
                                    color: Color(0xFFC0392B), fontSize: 13)),
                          ),
                          const SizedBox(height: 16),
                        ],

                        if (_resetSent) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF0F1A14)
                                  : const Color(0xFFF0FAF5),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                  color: const Color(0xFF2A7A4B), width: 0.5),
                            ),
                            child: const Text(
                              'Password reset link sent to your email.\nOpen your inbox and click the link to reset your password.',
                              style: TextStyle(
                                  color: Color(0xFF4A9A6A),
                                  fontSize: 13,
                                  height: 1.5),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // ── EMAIL ─────────────────────────────────────────
                        _buildLabel('Email', isDark),
                        Container(
                          decoration: BoxDecoration(
                            color:
                                isDark ? const Color(0xFF161616) : Colors.white,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: _emailError != null
                                  ? const Color(0xFFC0392B)
                                  : isDark
                                      ? const Color(0xFF2A2A2A)
                                      : const Color(0xFFDDDDDD),
                              width: 0.5,
                            ),
                          ),
                          child: TextField(
                            controller: _emailController,
                            focusNode: _emailFocusNode,
                            keyboardType: TextInputType.emailAddress,
                            style: TextStyle(
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF111111)),
                            decoration: InputDecoration(
                              hintText: 'your@email.com',
                              hintStyle: TextStyle(
                                color: isDark
                                    ? const Color(0xFF444444)
                                    : const Color(0xFFAAAAAA),
                              ),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 14),
                            ),
                          ),
                        ),
                        _buildErrorText(_emailError),

                        // ── EMAIL SUGGESTIONS ─────────────────────────────
                        if (_showEmailSuggestions &&
                            _filteredEmails.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF1A1A1A)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF2A2A2A)
                                      : const Color(0xFFDDDDDD),
                                  width: 0.5),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black
                                      .withOpacity(isDark ? 0.4 : 0.08),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Column(
                                children: _filteredEmails
                                    .asMap()
                                    .entries
                                    .map((entry) {
                                  final index = entry.key;
                                  final email = entry.value;
                                  final isLast =
                                      index == _filteredEmails.length - 1;
                                  final savedPw = _savedPasswords[email];
                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () => _selectEmail(email),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          border: isLast
                                              ? null
                                              : Border(
                                                  bottom: BorderSide(
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF222222)
                                                        : const Color(
                                                            0xFFEEEEEE),
                                                    width: 0.5,
                                                  ),
                                                ),
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 16, vertical: 13),
                                        child: Row(
                                          children: [
                                            Icon(Icons.history,
                                                color: isDark
                                                    ? const Color(0xFF555555)
                                                    : const Color(0xFF999999),
                                                size: 16),
                                            const SizedBox(width: 10),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    email,
                                                    style: TextStyle(
                                                      fontSize: 14,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      color: isDark
                                                          ? const Color(
                                                              0xFFDDDDDD)
                                                          : const Color(
                                                              0xFF222222),
                                                    ),
                                                  ),
                                                  if (savedPw != null) ...[
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '••••••••',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color: isDark
                                                            ? const Color(
                                                                0xFF555555)
                                                            : const Color(
                                                                0xFFAAAAAA),
                                                        letterSpacing: 2,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () => _removeEmail(email),
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                    left: 8),
                                                child: Icon(Icons.close,
                                                    color: isDark
                                                        ? const Color(
                                                            0xFF444444)
                                                        : const Color(
                                                            0xFFBBBBBB),
                                                    size: 16),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 20),

                        // ── PASSWORD ──────────────────────────────────────
                        if (!_isResetMode) ...[
                          _buildLabel('Password', isDark),
                          Container(
                            decoration: BoxDecoration(
                              color: isDark
                                  ? const Color(0xFF161616)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: _passwordError != null
                                    ? const Color(0xFFC0392B)
                                    : isDark
                                        ? const Color(0xFF2A2A2A)
                                        : const Color(0xFFDDDDDD),
                                width: 0.5,
                              ),
                            ),
                            child: TextField(
                              controller: _passwordController,
                              focusNode: _passwordFocusNode,
                              obscureText: _obscurePassword,
                              style: TextStyle(
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF111111)),
                              onSubmitted: (_) => _login(),
                              decoration: InputDecoration(
                                hintText: '••••••••',
                                hintStyle: TextStyle(
                                  color: isDark
                                      ? const Color(0xFF444444)
                                      : const Color(0xFFAAAAAA),
                                ),
                                filled: false,
                                border: InputBorder.none,
                                enabledBorder: InputBorder.none,
                                focusedBorder: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 14),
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
                                  onPressed: () => setState(() =>
                                      _obscurePassword = !_obscurePassword),
                                ),
                              ),
                            ),
                          ),
                          _buildErrorText(_passwordError),
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: GestureDetector(
                              onTap: () => setState(() {
                                _isResetMode = true;
                                _resetSent = false;
                                _errorMessage = null;
                                _emailError = null;
                                _passwordError = null;
                              }),
                              child: const Text(
                                'Forgot Password?',
                                style: TextStyle(
                                  color: Color(0xFFC0392B),
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 28),

                        _AnimatedButton(
                          onTap: _isLoading
                              ? null
                              : _isResetMode
                                  ? _sendResetEmail
                                  : _login,
                          child: _isLoading
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                      color: Colors.white, strokeWidth: 2),
                                )
                              : Text(
                                  _isResetMode ? 'Send Reset Link' : 'Sign In',
                                  style: const TextStyle(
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
                            if (_isResetMode) ...[
                              GestureDetector(
                                onTap: () => setState(() {
                                  _isResetMode = false;
                                  _resetSent = false;
                                  _errorMessage = null;
                                }),
                                child: const Text(
                                  '← Back to Sign In',
                                  style: TextStyle(
                                    color: Color(0xFFC0392B),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ] else ...[
                              Text(
                                "Don't have an account? ",
                                style: TextStyle(
                                    color: isDark
                                        ? const Color(0xFF555555)
                                        : const Color(0xFF777777),
                                    fontSize: 14),
                              ),
                              GestureDetector(
                                onTap: () => context.go('/signup'),
                                child: const Text(
                                  'Sign Up',
                                  style: TextStyle(
                                    color: Color(0xFFC0392B),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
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
