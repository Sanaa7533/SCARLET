import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late AnimationController _logoController;
  late AnimationController _point1Controller;
  late AnimationController _point2Controller;
  late AnimationController _point3Controller;
  late AnimationController _buttonController;

  late Animation<double> _logoFade;
  late Animation<double> _logoScale;
  late Animation<double> _point1Fade;
  late Animation<Offset> _point1Slide;
  late Animation<double> _point2Fade;
  late Animation<Offset> _point2Slide;
  late Animation<double> _point3Fade;
  late Animation<Offset> _point3Slide;
  late Animation<double> _buttonFade;

  bool _showButton = false;

  @override
  void initState() {
    super.initState();

    _logoController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _point1Controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _point2Controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _point3Controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _buttonController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );

    _logoFade = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeIn),
    );
    _logoScale = Tween<double>(begin: 0.8, end: 1).animate(
      CurvedAnimation(parent: _logoController, curve: Curves.easeOutBack),
    );

    _point1Fade = Tween<double>(begin: 0, end: 1).animate(_point1Controller);
    _point1Slide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _point1Controller, curve: Curves.easeOut));

    _point2Fade = Tween<double>(begin: 0, end: 1).animate(_point2Controller);
    _point2Slide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _point2Controller, curve: Curves.easeOut));

    _point3Fade = Tween<double>(begin: 0, end: 1).animate(_point3Controller);
    _point3Slide = Tween<Offset>(
      begin: const Offset(0, 0.3),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _point3Controller, curve: Curves.easeOut));

    _buttonFade = Tween<double>(begin: 0, end: 1).animate(_buttonController);

    _runSequence();
  }

  Future<void> _runSequence() async {
    await Future.delayed(const Duration(milliseconds: 300));
    _logoController.forward();
    await Future.delayed(const Duration(milliseconds: 1000));
    _point1Controller.forward();
    await Future.delayed(const Duration(milliseconds: 600));
    _point2Controller.forward();
    await Future.delayed(const Duration(milliseconds: 600));
    _point3Controller.forward();
    await Future.delayed(const Duration(milliseconds: 700));
    _buttonController.forward();
    setState(() => _showButton = true);
  }

  void _proceed() async {
    final session = Supabase.instance.client.auth.currentSession;
    if (!mounted) return;

    if (session != null) {
      // Need to check role — not just session existence
      try {
        final data = await Supabase.instance.client
            .from('users')
            .select('role')
            .eq('id', session.user.id)
            .single();

        if (!mounted) return;
        final role = data['role'] as String;
        if (role == 'donor') {
          context.go('/donor-home');
        } else {
          context.go('/patient-home');
        }
      } catch (_) {
        if (!mounted) return;
        context.go('/login');
      }
    } else {
      context.go('/login');
    }
  }

  @override
  void dispose() {
    _logoController.dispose();
    _point1Controller.dispose();
    _point2Controller.dispose();
    _point3Controller.dispose();
    _buttonController.dispose();
    super.dispose();
  }

  Widget _buildPoint(
    Animation<double> fade,
    Animation<Offset> slide,
    IconData icon,
    String title,
    String subtitle,
  ) {
    return FadeTransition(
      opacity: fade,
      child: SlideTransition(
        position: slide,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 20),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFF1A0D0D),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFC0392B),
                    width: 0.5,
                  ),
                ),
                child: Icon(icon, color: const Color(0xFFC0392B), size: 20),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: Color(0xFF666666),
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0A),
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Padding(
            // ✅ FIX: reduced constraint so content expands into full screen (your orange area)
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Spacer(),
                FadeTransition(
                  opacity: _logoFade,
                  child: ScaleTransition(
                    scale: _logoScale,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: const Color(0xFFC0392B),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: const Icon(
                            Icons.water_drop,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'SCARLET',
                          style: TextStyle(
                            fontSize: 40,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            letterSpacing: -1.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'FAST. REAL. LIFE-SAVING.',
                          style: TextStyle(
                            fontSize: 11,
                            color: Color(0xFF555555),
                            letterSpacing: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 25),
                _buildPoint(
                  _point1Fade,
                  _point1Slide,
                  Icons.water_drop,
                  'Emergency Blood, One Tap Away.',
                  'Request blood instantly and connect to nearby donors in seconds.',
                ),
                _buildPoint(
                  _point2Fade,
                  _point2Slide,
                  Icons.bolt,
                  'Real-Time Donor Matching.',
                  'Nearest available donor gets notified and locked in instantly.',
                ),
                _buildPoint(
                  _point3Fade,
                  _point3Slide,
                  Icons.shield,
                  'Zero Double Booking. Ever.',
                  'Advanced database logic ensures only one donor per request.',
                ),
                const SizedBox(height: 8),
                FadeTransition(
                  opacity: _buttonFade,
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _showButton ? _proceed : null,
                      child: const Text(
                        'Get Started',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
