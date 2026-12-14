import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import 'navigation_service.dart';

/// S-6 · Choosing a navigation app (FR-14, US-6).
///
/// Shows "איך לנווט?" with Waze, Google Maps and "ביטול". After a choice it
/// opens the app with the spot as the destination, or the browser when the
/// app is not installed, and tells the driver what happened. "ביטול"
/// returns to the screen that opened it, without any change.
Future<void> showNavigationChooser(
  BuildContext context, {
  required NavigationService service,
  required double latitude,
  required double longitude,
}) async {
  final app = await showDialog<NavigationApp>(
    context: context,
    builder: (context) => const _NavigationChooserDialog(),
  );
  if (app == null || !context.mounted) return; // "ביטול" or back

  await _navigateAndReport(
    context,
    service: service,
    app: app,
    latitude: latitude,
    longitude: longitude,
    offerOther: true,
  );
}

/// Opens [app]. When it is not installed, the driver is told in a dialog
/// (not a snack bar: one would be hidden behind S-5, or time out while the
/// driver is in the browser). The dialog offers the other app once.
Future<void> _navigateAndReport(
  BuildContext context, {
  required NavigationService service,
  required NavigationApp app,
  required double latitude,
  required double longitude,
  required bool offerOther,
}) async {
  final outcome = await service.navigate(app, latitude, longitude);
  if (outcome == NavigationOutcome.openedApp || !context.mounted) return;

  final other = app == NavigationApp.waze
      ? NavigationApp.googleMaps
      : NavigationApp.waze;
  final openedBrowser = outcome == NavigationOutcome.openedBrowser;
  final useOther = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        openedBrowser
            ? '${app.label} לא מותקנת'
            : 'לא הצלחנו לפתוח את ${app.label}',
      ),
      content: Text(
        openedBrowser
            ? 'הניווט נפתח בדפדפן.'
                  '${offerOther ? ' אפשר לנווט גם עם ${other.label}.' : ''}'
            : offerOther
            ? 'נסו לנווט עם ${other.label}.'
            : 'בדקו שיש במכשיר אפליקציית ניווט או דפדפן.',
      ),
      actions: [
        if (offerOther)
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text('נווט עם ${other.label}'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('הבנתי'),
        ),
      ],
    ),
  );
  if (useOther != true || !context.mounted) return;
  await _navigateAndReport(
    context,
    service: service,
    app: other,
    latitude: latitude,
    longitude: longitude,
    offerOther: false, // offered once; no endless back and forth
  );
}

class _NavigationChooserDialog extends StatelessWidget {
  const _NavigationChooserDialog();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('איך לנווט?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('בחרו אפליקציית ניווט. החניה תוגדר בה כיעד.'),
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF05C8F7),
                foregroundColor: Colors.black,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () => Navigator.of(context).pop(NavigationApp.waze),
              child: Text(
                NavigationApp.waze.label,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.oceanDeep,
                minimumSize: const Size.fromHeight(52),
              ),
              onPressed: () =>
                  Navigator.of(context).pop(NavigationApp.googleMaps),
              child: Text(
                NavigationApp.googleMaps.label,
                textDirection: TextDirection.ltr,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('ביטול'),
        ),
      ],
    );
  }
}
