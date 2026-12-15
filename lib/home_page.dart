import 'package:flutter/material.dart';

import 'auth_service.dart';
import 'welcome_page.dart';

/// Akèy apre login: pwofil la soti sou sèvè a an tan reyèl.
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0D),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: const Text(
          'Ken Messenger',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        actions: [
          IconButton(
            onPressed: () async {
              await AuthService.instance.signOut();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute<void>(builder: (_) => const WelcomePage()),
                (_) => false,
              );
            },
            icon: const Icon(Icons.logout, color: Colors.white),
          ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>?>(
        stream: AuthService.instance.myProfileStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(
              child: CircularProgressIndicator(color: Color(0xFF8B7CF0)),
            );
          }
          final profile = snapshot.data;
          final name = (profile?['display_name'] as String?) ?? 'Ken Messenger';
          final phone = (profile?['phone'] as String?) ?? '';
          final photo = profile?['photo_url'] as String?;
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(
                    radius: 46,
                    backgroundColor: const Color(0xFF1C1C20),
                    backgroundImage:
                        photo != null ? NetworkImage(photo) : null,
                    child: photo == null
                        ? Text(
                            name.isNotEmpty ? name[0].toUpperCase() : 'K',
                            style: const TextStyle(
                              fontSize: 34,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    phone,
                    style: const TextStyle(
                      fontSize: 15,
                      color: Color(0xFF9A9AA2),
                    ),
                  ),
                  const SizedBox(height: 26),
                  const Text(
                    'Bienvenue sur Ken Messenger',
                    style: TextStyle(fontSize: 15, color: Color(0xFFC9C9D1)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
