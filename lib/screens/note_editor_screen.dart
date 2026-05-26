import 'package:flutter/material.dart';

class NoteEditorScreen extends StatelessWidget {
  const NoteEditorScreen({super.key});

  // Helper method to trigger the Sliding Bottom Sheet
  void _showJunkDrawer(BuildContext context, Color darkPanel, Color primaryPurple, Color textGrey) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent, // Transparent to allow custom rounded corners
      isScrollControlled: true, // Allows the sheet to take up more space if needed
      builder: (BuildContext context) {
        return Container(
          padding: const EdgeInsets.only(top: 12, bottom: 24, left: 16, right: 16),
          decoration: BoxDecoration(
            color: darkPanel,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Grab Handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),

              // ZONE 1: Typography (Aesthetics)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _buildFontOption('Ag', 'Default', primaryPurple, true),
                  _buildFontOption('Ag', 'Serif', textGrey, false),
                  _buildFontOption('Ag', 'Mono', textGrey, false),
                ],
              ),
              const SizedBox(height: 24),
              const Divider(color: Colors.white12),

              // ZONE 2: Core Nexus Actions
              _buildSheetAction(Icons.account_tree_rounded, 'Generate Node Map', primaryPurple),
              _buildSheetAction(Icons.picture_as_pdf_outlined, 'Attach PDF', Colors.white),
              _buildSheetAction(Icons.ios_share_rounded, 'Export to PDF', Colors.white),
              const Divider(color: Colors.white12),
              _buildSheetAction(Icons.delete_outline, 'Move to Bin', Colors.redAccent),

              const SizedBox(height: 16),

              // ZONE 3: Metadata Footer
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Word count: 342 words', style: TextStyle(color: textGrey.withValues(alpha: 0.7), fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('Last edited by You', style: TextStyle(color: textGrey.withValues(alpha: 0.5), fontSize: 12)),
                      ],
                    ),
                    Text('Today, 10:42 AM', style: TextStyle(color: textGrey.withValues(alpha: 0.5), fontSize: 12)),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // Helper widget for Typography buttons
  Widget _buildFontOption(String symbol, String label, Color color, bool isSelected) {
    return Column(
      children: [
        Text(symbol, style: TextStyle(color: color, fontSize: 24, fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(color: color.withValues(alpha: 0.7), fontSize: 12)),
      ],
    );
  }

  // Helper widget for Action Rows
  Widget _buildSheetAction(IconData icon, String title, Color color) {
    return ListTile(
      leading: Icon(icon, color: color, size: 22),
      title: Text(title, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w500)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      onTap: () {}, // Action logic will go here later
    );
  }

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
        actions: [
          // The new Bottom Sheet Trigger
          IconButton(
            icon: const Icon(Icons.more_horiz, color: Colors.white),
            onPressed: () => _showJunkDrawer(context, darkPanel, primaryPurple, textGrey),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              TextField(
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold),
                decoration: InputDecoration(
                  hintText: 'Account Summary',
                  hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 32, fontWeight: FontWeight.bold),
                  border: InputBorder.none,
                ),
              ),
              const SizedBox(height: 24),
              Expanded(
                child: TextField(
                  maxLines: null,
                  keyboardType: TextInputType.multiline,
                  style: const TextStyle(color: textGrey, fontSize: 16, height: 1.6),
                  decoration: InputDecoration(
                    hintText: 'Type your personal notes here...',
                    hintStyle: TextStyle(color: textGrey.withValues(alpha: 0.5), fontSize: 16),
                    border: InputBorder.none,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}