import 'package:flutter/material.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    // Theme Colors
    const Color darkCanvas = Color(0xFF1A1918);
    const Color darkPanel = Color(0xFF1F1F22);
    const Color primaryPurple = Color(0xFFC8BCF6);
    const Color textGrey = Color(0xFFC0BFBD);

    return Scaffold(
      backgroundColor: darkCanvas,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: const Text('Profile', style: TextStyle(color: Colors.white, fontSize: 16)),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // --- AVATAR & IDENTITY ---
            const CircleAvatar(
              radius: 50,
              backgroundColor: darkPanel,
              backgroundImage: AssetImage('assets/avatar_placeholder.png'), // Add an image later, or leave null for initials
              child: Icon(Icons.person, size: 50, color: primaryPurple),
            ),
            const SizedBox(height: 16),
            const Text('User', style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Test User • Nexus', style: TextStyle(color: primaryPurple.withValues(alpha: 0.8), fontSize: 14)),
            const SizedBox(height: 16),

            // Edit Profile Button
            OutlinedButton(
              onPressed: () {},
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
                side: const BorderSide(color: Colors.white24),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 12),
              ),
              child: const Text('Edit Profile'),
            ),
            const SizedBox(height: 32),

            // --- STATS ROW (Inspired by Reference Image 2) ---
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildStatItem('Maps Built', '24', primaryPurple),
                _buildStatItem('Day Streak', '12', Colors.orangeAccent),
                _buildStatItem('Total Nodes', '43', Colors.blueAccent),
              ],
            ),
            const SizedBox(height: 40),

            // --- THE HABIT HEATMAP ---
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Activity Heatmap', style: TextStyle(color: textGrey.withValues(alpha: 0.8), fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 1)),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: darkPanel,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Last 30 Days', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w500)),
                      Text('High Activity', style: TextStyle(color: primaryPurple.withValues(alpha: 0.8), fontSize: 12)),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // Mock Heatmap Grid
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: List.generate(35, (index) {
                      // Generating random-looking opacities to simulate activity
                      double activityLevel = (index % 5 == 0) ? 0.8 : (index % 3 == 0) ? 0.4 : 0.05;
                      return Container(
                        width: 16,
                        height: 16,
                        decoration: BoxDecoration(
                          color: index > 28 ? primaryPurple.withValues(alpha: 0.05) : primaryPurple.withValues(alpha: activityLevel),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // --- SETTINGS CARDS (Inspired by Reference Image 3) ---
            Align(
              alignment: Alignment.centerLeft,
              child: Text('Settings & Info', style: TextStyle(color: textGrey.withValues(alpha: 0.8), fontSize: 14, fontWeight: FontWeight.w600, letterSpacing: 1)),
            ),
            const SizedBox(height: 16),

            _buildSettingsCard([
              _buildSettingsTile(Icons.school_outlined, 'Academic Details', 'Raffles University', primaryPurple),
              _buildSettingsTile(Icons.language, 'Language', 'English', Colors.white),
              _buildSettingsTile(Icons.palette_outlined, 'Appearance', 'Dark Mode', Colors.white),
            ], darkPanel),

            const SizedBox(height: 16),

            _buildSettingsCard([
              _buildSettingsTile(Icons.privacy_tip_outlined, 'Terms & Privacy', 'Read policies', Colors.white),
              _buildSettingsTile(Icons.help_outline, 'Help & Support', 'FAQs', Colors.white),
            ], darkPanel),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  // Helper Widget for the Top Stats
  Widget _buildStatItem(String label, String value, Color iconColor) {
    return Column(
      children: [
        Text(value, style: TextStyle(color: iconColor, fontSize: 28, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(label, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      ],
    );
  }

  // Helper Widget for the Rounded Settings Containers
  Widget _buildSettingsCard(List<Widget> children, Color bgColor) {
    return Container(
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(children: children),
    );
  }

  // Helper Widget for individual Settings rows
  Widget _buildSettingsTile(IconData icon, String title, String subtitle, Color iconColor) {
    return ListTile(
      leading: Icon(icon, color: iconColor),
      title: Text(title, style: const TextStyle(color: Colors.white)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
          const SizedBox(width: 8),
          const Icon(Icons.arrow_forward_ios, color: Colors.white24, size: 14),
        ],
      ),
      onTap: () {},
    );
  }
}
