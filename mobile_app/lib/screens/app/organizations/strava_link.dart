import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens a Strava club or event page in the Strava app or the browser, and
/// tells the user when it cannot.
Future<void> openStravaLink(BuildContext context, String url) async {
  var opened = false;
  try {
    opened = await launchUrl(
      // Trimmed like isStravaEventUrl, so the checked value is the one opened.
      Uri.parse(url.trim()),
      mode: LaunchMode.externalApplication,
    );
  } catch (_) {
    opened = false;
  }
  if (opened || !context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('Could not open Strava.')));
}
