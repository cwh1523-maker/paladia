import 'package:flutter/material.dart';

class LoadingView extends StatelessWidget {
  const LoadingView({
    super.key,
    this.message,
    this.textStyle,
    this.indicatorColor,
  });

  final String? message;
  final TextStyle? textStyle;
  final Color? indicatorColor;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircularProgressIndicator(color: indicatorColor),
          if (message != null) ...[
            const SizedBox(height: 12),
            Text(message!, textAlign: TextAlign.center, style: textStyle),
          ],
        ],
      ),
    );
  }
}
