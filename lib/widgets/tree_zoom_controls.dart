import 'package:flutter/material.dart';

import '../utils/app_theme.dart';

/// Floating zoom in, reset, and zoom out controls for tree canvases.
class TreeZoomControls extends StatelessWidget {
  const TreeZoomControls({
    super.key,
    required this.onZoomIn,
    required this.onZoomOut,
    required this.onReset,
  });

  final VoidCallback onZoomIn;
  final VoidCallback onZoomOut;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.cardSurface,
      elevation: 3,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppTheme.warmBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Zoom in',
            onPressed: onZoomIn,
            icon: const Icon(Icons.add_rounded, color: AppTheme.primaryGreen),
          ),
          const Divider(height: 1),
          IconButton(
            tooltip: 'Reset view',
            onPressed: onReset,
            icon: const Icon(
              Icons.fit_screen_outlined,
              color: AppTheme.primaryGreen,
              size: 20,
            ),
          ),
          const Divider(height: 1),
          IconButton(
            tooltip: 'Zoom out',
            onPressed: onZoomOut,
            icon: const Icon(Icons.remove_rounded, color: AppTheme.primaryGreen),
          ),
        ],
      ),
    );
  }
}
