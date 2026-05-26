import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'profile_screen.dart';
import 'notes_directory_screen.dart';

class MainMapScreen extends StatefulWidget {
  const MainMapScreen({super.key});

  @override
  State<MainMapScreen> createState() => _MainMapScreenState();
}

class _MainMapScreenState extends State<MainMapScreen> {
  // Toggle for the Glass Dashboard
  bool _isDashboardOpen = false; // Set to true by default for testing

  // Dummy Data for UI Presentation
  List<Map<String, dynamic>> _dummyMaps = [
    {'id': 1, 'title': 'Database Systems - Final Exam', 'time': '1 hour ago', 'isPinned': true},
    {'id': 2, 'title': 'Project Notes 1', 'time': '2 hours ago', 'isPinned': false},
    {'id': 3, 'title': 'Software Engineering Concepts', 'time': 'Yesterday', 'isPinned': false},
    {'id': 4, 'title': 'Lecture 4: UX Design', 'time': '3 days ago', 'isPinned': false},
  ];

  // Function to toggle pin state for the presentation
  void _togglePin(int id) {
    setState(() {
      final index = _dummyMaps.indexWhere((map) => map['id'] == id);
      if (index != -1) {
        _dummyMaps[index]['isPinned'] = !_dummyMaps[index]['isPinned'];
      }
    });
  }

  // Supabase Sign Out Logic
  Future<void> _signOut(BuildContext context) async {
    try {
      await Supabase.instance.client.auth.signOut();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: $error'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Theme Colors based on your Duck UI palette
    const Color darkCanvas = Color(0xFF1A1918);
    const Color darkPanel = Color(0xFF1F1F22);
    const Color primaryPurple = Color(0xFFC8BCF6);
    const Color textGrey = Color(0xFFC0BFBD);


    // Filter our dummy data
    final pinnedMaps = _dummyMaps.where((map) => map['isPinned'] == true).toList();
    final recentMaps = _dummyMaps.where((map) => map['isPinned'] == false).toList();

    // Dynamically checks system theme for the status bar
    final Brightness currentBrightness = Theme.of(context).brightness;

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: currentBrightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        backgroundColor: darkCanvas,
        // 1. THE DUCK UI SIDE DRAWER
        drawer: Drawer(
          backgroundColor: darkPanel,
          child: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nexus Branding
                const Padding(
                  padding: EdgeInsets.fromLTRB(24, 24, 24, 16),
                  child: Row(
                    children: [
                      Icon(Icons.account_tree_rounded, color: primaryPurple, size: 32),
                      SizedBox(width: 16),
                      Text('NEXUS', style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold, letterSpacing: 2)),
                    ],
                  ),
                ),
                // NEW: User Profile Header
                InkWell(
                  onTap: () {
                    Navigator.pop(context); // Close drawer
                    Navigator.push(context, MaterialPageRoute(builder: (context) => const ProfileScreen()));
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    child: Row(
                      children: [
                        CircleAvatar(
                          backgroundColor: primaryPurple.withValues(alpha: 0.2),
                          child: const Text('N', style: TextStyle(color: primaryPurple, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 16),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('User', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                              Text('View Profile', style: TextStyle(color: textGrey, fontSize: 12)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),

                // Navigation Items
                _buildDrawerItem(Icons.search, 'Search...', textGrey),
                // ... inside your drawer column ...
                _buildDrawerItem(Icons.home_outlined, 'Dashboard', textGrey),
                // Updated Routing to Notes Directory with Delay
                ListTile(
                  leading: const Icon(Icons.edit_document, color: textGrey),
                  title: const Text('Notes Workspace', style: TextStyle(color: textGrey)),
                  onTap: () {
                    Navigator.pop(context); // Starts closing the drawer

                    // Waits 250ms for the drawer to finish closing before jumping screens
                    Future.delayed(const Duration(milliseconds: 250), () {
                      Navigator.push(
                        context,
                        PageRouteBuilder(
                          pageBuilder: (context, animation, secondaryAnimation) => const NotesDirectoryScreen(),
                          transitionDuration: Duration.zero,
                          reverseTransitionDuration: Duration.zero,
                        ),
                      );
                    });
                  },
                ),
                _buildDrawerItem(Icons.notifications_none, 'Notifications', textGrey),
                _buildDrawerItem(Icons.inventory_2_outlined, 'Junk Drawer', textGrey),

                const Spacer(),
                const Divider(color: Colors.white12, endIndent: 24, indent: 24),

                // NEW: Settings & Logout
                _buildDrawerItem(Icons.settings_outlined, 'Settings', textGrey),
                ListTile(
                  leading: const Icon(Icons.logout, color: textGrey),
                  title: const Text('Logout', style: TextStyle(color: textGrey)),
                  onTap: () => _signOut(context),
                ),
                const Padding(
                  padding: EdgeInsets.all(16.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Dark Mode', style: TextStyle(color: textGrey)),
                      Icon(Icons.dark_mode, color: primaryPurple),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // 2. THE MAIN BODY STACK
        body: Stack(
          children: [
            // LAYER 1: The Infinite Canvas (Background)
            InteractiveViewer(
              boundaryMargin: const EdgeInsets.all(2000),
              minScale: 0.1,
              maxScale: 4.0,
              child: Container(
                width: 4000,
                height: 4000,
                decoration: const BoxDecoration(
                  image: DecorationImage(
                    image: AssetImage('assets/grid_pattern.png'), // Placeholder
                    repeat: ImageRepeat.repeat,
                    opacity: 0.05,
                  ),
                ),
                child: const Center(
                  child: Text(
                    'Node Canvas Space\n(Pinch to Zoom, Drag to Pan)',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white24, fontSize: 24),
                  ),
                ),
              ),
            ),

            // LAYER 2: The Glass Dashboard (Organizer Overlay)
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeOutCubic,
              bottom: _isDashboardOpen ? 0 : -600, // Slides up and down
              left: 0,
              right: 0,
              height: 500, // Increased height to fit both sections
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                  child: Container(
                    color: darkPanel.withValues(alpha: 0.85),
                    padding: const EdgeInsets.fromLTRB(24, 16, 24, 100),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // SECTION A: PINNED MAPS
                        const Text('Pinned Maps', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        if (pinnedMaps.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 16.0),
                            child: Text('No maps pinned yet.', style: TextStyle(color: textGrey.withValues(alpha: 0.5))),
                          )
                        else
                          Column(
                            children: pinnedMaps.map((map) => Container(
                              margin: const EdgeInsets.only(bottom: 12),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.05),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: primaryPurple.withValues(alpha: 0.3)), // Subtle purple border for priority
                              ),
                              child: ListTile(
                                leading: const Icon(Icons.account_tree_rounded, color: primaryPurple),
                                title: Text(map['title'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                                subtitle: Text(map['time'], style: TextStyle(color: textGrey.withValues(alpha: 0.7), fontSize: 12)),
                                trailing: IconButton(
                                  icon: const Icon(Icons.push_pin_rounded, color: primaryPurple),
                                  onPressed: () => _togglePin(map['id']),
                                ),
                              ),
                            )).toList(),
                          ),

                        const SizedBox(height: 24),

                        // SECTION B: RECENT MAPS
                        const Text('Recent Maps', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 12),
                        Expanded(
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: recentMaps.length,
                            itemBuilder: (context, index) {
                              final map = recentMaps[index];
                              return Container(
                                width: 160,
                                margin: const EdgeInsets.only(right: 16),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.03),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: Colors.white12),
                                ),
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                      children: [
                                        const Icon(Icons.description_outlined, color: textGrey),
                                        GestureDetector(
                                          onTap: () => _togglePin(map['id']),
                                          child: const Icon(Icons.push_pin_outlined, color: textGrey, size: 20),
                                        )
                                      ],
                                    ),
                                    const Spacer(),
                                    Text(map['title'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500), maxLines: 2, overflow: TextOverflow.ellipsis),
                                    const SizedBox(height: 4),
                                    Text(map['time'], style: TextStyle(color: textGrey.withValues(alpha: 0.7), fontSize: 12)),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // LAYER 3: Minimalist Top Header
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Builder(
                        builder: (context) => IconButton(
                          icon: const Icon(Icons.menu, color: Colors.white),
                          onPressed: () => Scaffold.of(context).openDrawer(),
                        ),
                      ),
                      const Text('Nexus Workspace', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      IconButton(
                        // Changed to dashboard_rounded to represent the "Template Gallery"
                        icon: const Icon(Icons.dashboard_rounded, color: Colors.white),
                        onPressed: () {},
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // LAYER 4: Floating Bottom Bar (Notion Style)
            Positioned(
              bottom: 32,
              left: 24,
              right: 24,
              child: Container(
                height: 64,
                decoration: BoxDecoration(
                  color: darkPanel,
                  borderRadius: BorderRadius.circular(32),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.5), blurRadius: 20, offset: const Offset(0, 10)),
                  ],
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    IconButton(
                      icon: Icon(Icons.view_agenda_rounded, color: _isDashboardOpen ? primaryPurple : textGrey),
                      onPressed: () => setState(() => _isDashboardOpen = !_isDashboardOpen),
                      tooltip: 'Toggle Dashboard',
                    ),
                    // The Primary "Create / Ask AI" Button
                    GestureDetector(
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('AI Creation Node Triggered')));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(color: primaryPurple, borderRadius: BorderRadius.circular(24)),
                        child: const Row(
                          children: [
                            Icon(Icons.auto_awesome, color: darkCanvas, size: 20),
                            SizedBox(width: 8),
                            Text('Ask AI', style: TextStyle(color: darkCanvas, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.folder_copy_outlined, color: textGrey),
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Junk Drawer Opened')));
                      },
                      tooltip: 'Junk Drawer',
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper widget for Drawer items
  Widget _buildDrawerItem(IconData icon, String title, Color color) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(color: color)),
      onTap: () {},
    );
  }
}