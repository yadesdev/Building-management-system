import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';
import '../utils/constants.dart';

/// Displays a panel that slides in smoothly from the right side of the screen.
Future<T?> showRightSideSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  double width = 540,
  bool barrierDismissible = true,
  bool replaceCurrent = false,
}) {
  final route = RawDialogRoute<T>(
    barrierDismissible: barrierDismissible,
    barrierLabel: MaterialLocalizations.of(context).modalBarrierDismissLabel,
    barrierColor: Colors.black38,
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      final maxWidth = MediaQuery.sizeOf(dialogContext).width * 0.94;
      final effectiveWidth = math.min(width, maxWidth);

      return Align(
        alignment: Alignment.centerRight,
        child: Material(
          color: Colors.transparent,
          child: Container(
            width: effectiveWidth,
            height: double.infinity,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.horizontal(left: Radius.circular(12)),
              boxShadow: [
                BoxShadow(
                  color: Color(0x28000000),
                  blurRadius: 28,
                  offset: Offset(-6, 0),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.horizontal(
                left: Radius.circular(20),
              ),
              child: builder(dialogContext),
            ),
          ),
        ),
      );
    },
    transitionBuilder: (_, animation, _, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
        reverseCurve: Curves.easeInCubic,
      );
      return SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(1.0, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: child,
      );
    },
  );
  final navigator = Navigator.of(context, rootNavigator: true);
  return replaceCurrent
      ? navigator.pushReplacement<T, Object?>(route)
      : navigator.push<T>(route);
}

/// Standard header / body / footer layout for right-side slide forms and detail sheets.
class RightSideSheetLayout extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData? icon;
  final Widget? badge;
  final List<Widget> headerActions;
  final Widget body;
  final Widget? footer;
  final VoidCallback? onClose;

  const RightSideSheetLayout({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.badge,
    this.headerActions = const [],
    required this.body,
    this.footer,
    this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AppColors.borderColor)),
          ),
          child: Row(
            children: [
              if (icon != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: AppColors.primary, size: 22),
                ),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textDark,
                          ),
                        ),
                        ?badge,
                      ],
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black54,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              ...headerActions,
              IconButton(
                tooltip: context.tr('close'),
                onPressed: onClose ?? () => Navigator.pop(context),
                icon: const Icon(Icons.close_rounded),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(color: AppColors.lightSurface, child: body),
        ),
        if (footer != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.borderColor)),
            ),
            child: footer,
          ),
      ],
    );
  }
}
