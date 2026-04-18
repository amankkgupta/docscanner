import 'package:docscan/features/camera/presentation/screens/camera_screen.dart';
import 'package:docscan/features/home/presentation/screens/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key});

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _currentIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      const HomeScreen(),
      CameraScreen(isActive: _currentIndex == 1),
    ];
    Future<void> _openPrivacyPolicy() async {
      final Uri url = Uri.parse("https://devhopperspolicy.blogspot.com/2026/04/privacy-policy-for-doc-scanner.html?m=1");

      if (!await launchUrl(url, mode: LaunchMode.externalApplication)) {
        throw 'Could not launch $url';
      }
    }

    void _handleMenuClick(String value) {
      if (value == "privacy") {
        _openPrivacyPolicy();
      }
    }


    return Scaffold(
      appBar: AppBar(
        title: Text("Doc Scanner", style: TextStyle(
          fontWeight: FontWeight.w800,
        ),),
        actions: [
          PopupMenuButton<String>(
            onSelected: _handleMenuClick,
            itemBuilder: (context) => [
              PopupMenuItem(
                value: "privacy",
                child: Text("Privacy Policy"),
              ),
            ],
          ),
        ],
      ),
      body: IndexedStack(index: _currentIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (index) => setState(() => _currentIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.camera_alt_outlined),
            selectedIcon: Icon(Icons.camera_alt),
            label: 'Camera',
          ),
        ],
      ),
    );
  }
}
