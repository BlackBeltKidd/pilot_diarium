import 'package:material_ui/material_ui.dart';
import 'flight_list_screen.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _startBootSequence();
  }

  Future<void> _startBootSequence() async {
    // 1. Wait for 2.5 seconds to show off the beautiful logo
    await Future.delayed(const Duration(milliseconds: 2500));

    // 2. Smoothly transition to your main app screen
    if (mounted) {
      Navigator.pushReplacement(
        context,
        PageRouteBuilder(
          pageBuilder: (context, animation, secondaryAnimation) =>
              const FlightListScreen(), // Change this if your home screen is named differently!
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            // This adds a slick fade-in effect instead of a harsh jump
            return FadeTransition(opacity: animation, child: child);
          },
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF121212),
      body: Center(
        child: Image.asset(
          'assets/icon/app.icon.png',
          width: 200,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
