import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

abstract final class NexusIcons {
  static const addPlus = 'assets/icons/nexus/add_plus.svg';
  static const bellNotification = 'assets/icons/nexus/bell_notification.svg';
  static const calendar = 'assets/icons/nexus/calendar.svg';
  static const circleCheck = 'assets/icons/nexus/circle_check.svg';
  static const data = 'assets/icons/nexus/data.svg';
  static const fileDocument = 'assets/icons/nexus/file_document.svg';
  static const filter = 'assets/icons/nexus/filter.svg';
  static const gift = 'assets/icons/nexus/gift.svg';
  static const info = 'assets/icons/nexus/info.svg';
  static const lock = 'assets/icons/nexus/lock.svg';
  static const logOut = 'assets/icons/nexus/log_out.svg';
  static const mail = 'assets/icons/nexus/mail.svg';
  static const mobileButton = 'assets/icons/nexus/mobile_button.svg';
  static const note = 'assets/icons/nexus/note.svg';
  static const notebook = 'assets/icons/nexus/notebook.svg';
  static const palette = 'assets/icons/nexus/palette.svg';
  static const refresh = 'assets/icons/nexus/refresh.svg';
  static const shieldCheck = 'assets/icons/nexus/shield_check.svg';
  static const sliders = 'assets/icons/nexus/sliders.svg';
  static const star = 'assets/icons/nexus/star.svg';
  static const sort = 'assets/icons/nexus/sort.svg';
  static const userCircle = 'assets/icons/nexus/user_circle.svg';
}

class NexusIcon extends StatelessWidget {
  const NexusIcon(
    this.asset, {
    super.key,
    required this.color,
    this.size = 22,
    this.semanticLabel,
  });

  final String asset;
  final Color color;
  final double size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      asset,
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      semanticsLabel: semanticLabel,
    );
  }
}
