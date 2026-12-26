import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/social.dart';
import '../services/social_repo.dart';
import 'discover_screen.dart';
import 'friends_screen.dart';
import 'library_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;
  late final Stream<List<FriendRequest>> _incomingRequestsStream;

  @override
  void initState() {
    super.initState();
    _incomingRequestsStream = SocialRepo.watchIncomingRequests();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          const LibraryScreen(),
          DiscoverScreen(
            onOpenFriendsTab: () => setState(() => _selectedIndex = 2),
          ),
          const FriendsScreen(),
          const ProfileScreen(),
        ],
      ),
      bottomNavigationBar: StreamBuilder<List<FriendRequest>>(
        stream: _incomingRequestsStream,
        builder: (context, snapshot) {
          final pendingCount = snapshot.data?.length ?? 0;

          Widget buildFriendsIcon(IconData iconData) {
            if (pendingCount <= 0) return Icon(iconData);
            return Badge(
              backgroundColor: gold,
              textColor: ink,
              label: Text('$pendingCount'),
              child: Icon(iconData),
            );
          }

          return NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: (index) =>
                setState(() => _selectedIndex = index),
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.auto_stories_outlined),
                selectedIcon: Icon(Icons.auto_stories),
                label: 'Kütüphanem',
              ),
              const NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore),
                label: 'Keşfet',
              ),
              NavigationDestination(
                icon: buildFriendsIcon(Icons.people_outline),
                selectedIcon: buildFriendsIcon(Icons.people),
                label: 'Arkadaşlar',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profil',
              ),
            ],
          );
        },
      ),
    );
  }
}
