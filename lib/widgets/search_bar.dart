import 'package:flutter/material.dart';

import '../localization/app_localizations.dart';
import '../utils/constants.dart';

/// A global search bar that can be used anywhere in the app.
/// Calls [onChanged] whenever the user types.
class GlobalSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String hintText;

  const GlobalSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    this.hintText = 'Search offices, tenants, blocks...',
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 320,
      child: TextField(
        controller: controller,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hintText,
          prefixIcon: const Icon(Icons.search, color: AppColors.textMuted),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.symmetric(vertical: 0),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.borderColor),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: AppColors.borderColor),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
          ),
          isDense: true,
        ),
      ),
    );
  }
}

/// A search button that opens a global search dialog from any screen.
class GlobalSearchButton extends StatelessWidget {
  const GlobalSearchButton({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.tr('searchEverywhere'),
      icon: const Icon(Icons.search_rounded),
      onPressed: () => _showSearchDialog(context),
    );
  }

  void _showSearchDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.tr('searchEverywhere')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(context.tr('searchEverywhereDescription')),
            const SizedBox(height: 16),
            GlobalSearchBar(
              controller: controller,
              hintText: context.tr('searchRooms'),
              onChanged: (value) {
                // The search is handled by the parent screen via the controller
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(context.tr('close')),
          ),
        ],
      ),
    );
  }
}
