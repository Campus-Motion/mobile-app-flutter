import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/news_item.dart';
import 'package:mobile_app/widgets/app_card.dart';

/// Displays a single [NewsItem]: optional cover photo, publish date, title and body.
/// Falls back to a broken-image placeholder when the photo fails to load.
///
/// Pass [maxBodyLines] to clamp the body with an ellipsis. When both [onTap]
/// and [maxBodyLines] are provided, a subtle "Read more" cue is shown below
/// the body.
class NewsCard extends StatelessWidget {
  final NewsItem item;
  final VoidCallback? onTap;
  final int? maxBodyLines;

  static const double imageHeight = 200;

  const NewsCard({
    super.key,
    required this.item,
    this.onTap,
    this.maxBodyLines,
  });

  /// Formats a news publish timestamp consistently across cards and full views.
  static String formatDate(DateTime date) =>
      DateFormat('MMM d, yyyy').format(date);

  /// Renders a news cover image with a broken-image placeholder on load error.
  ///
  /// When [height] is omitted, the image sizes to its natural aspect ratio at
  /// full width while the error fallback retains [imageHeight].
  static Widget buildCoverImage(String photoUrl, {double? height}) {
    return Image.network(
      photoUrl,
      height: height,
      width: double.infinity,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => SizedBox(
        height: height ?? imageHeight,
        child: const Center(
          child: Icon(Icons.broken_image, color: AppColors.textMuted, size: 50),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = item.fullPhotoUrl;
    final showReadMore = onTap != null && maxBodyLines != null;

    return AppCard(
      padding: EdgeInsets.zero,
      margin: const EdgeInsets.only(bottom: 24),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photoUrl != null) buildCoverImage(photoUrl, height: imageHeight),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDate(item.publishedAt),
                  style: const TextStyle(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  item.body,
                  maxLines: maxBodyLines,
                  overflow: maxBodyLines != null ? TextOverflow.ellipsis : null,
                  style: const TextStyle(
                    fontSize: 15,
                    color: AppColors.textPrimary,
                    height: 1.5,
                  ),
                ),
                if (showReadMore) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Read more',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
