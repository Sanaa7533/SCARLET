import 'package:go_router/go_router.dart';
import '../screens/auth/splash_screen.dart';
import '../screens/auth/login_screen.dart';
import '../screens/auth/signup_screen.dart';
import '../screens/patient/patient_home_screen.dart';
import '../screens/patient/create_request_screen.dart';
import '../screens/patient/live_request_screen.dart';
import '../screens/donor/donor_home_screen.dart';
import '../screens/donor/accept_request_screen.dart';
import '../screens/donor/donor_notifications_screen.dart';
import '../screens/donor/donor_history_screen.dart';
import '../screens/donor/donor_profile_screen.dart';
import '../screens/shared/history_screen.dart';
import '../screens/shared/notifications_screen.dart';
import '../screens/shared/profile_screen.dart' show ProfileScreen;

final appRouter = GoRouter(
  initialLocation: '/',
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const SplashScreen(),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const LoginScreen(),
    ),
    GoRoute(
      path: '/signup',
      builder: (context, state) => const SignupScreen(),
    ),
    GoRoute(
      path: '/patient-home',
      builder: (context, state) => const PatientHomeScreen(),
    ),
    GoRoute(
      path: '/create-request',
      builder: (context, state) => const CreateRequestScreen(),
    ),
    GoRoute(
      path: '/live-request/:id',
      builder: (context, state) => LiveRequestScreen(
        requestId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/notifications',
      builder: (context, state) => const NotificationsScreen(),
    ),
    GoRoute(
      path: '/history',
      builder: (context, state) => const HistoryScreen(),
    ),
    GoRoute(
      path: '/profile',
      builder: (context, state) => const ProfileScreen(),
    ),
    GoRoute(
      path: '/donor-home',
      builder: (context, state) => const DonorHomeScreen(),
    ),
    GoRoute(
      path: '/accept-request/:id',
      builder: (context, state) => AcceptRequestScreen(
        requestId: state.pathParameters['id']!,
      ),
    ),
    GoRoute(
      path: '/donor-notifications',
      builder: (context, state) => const DonorNotificationsScreen(),
    ),
    GoRoute(
      path: '/donor-history',
      builder: (context, state) => const DonorHistoryScreen(),
    ),
    GoRoute(
      path: '/donor-profile',
      builder: (context, state) => const DonorProfileScreen(),
    ),
  ],
);
