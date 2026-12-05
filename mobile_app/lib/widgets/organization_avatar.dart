import 'package:flutter/material.dart';
import 'package:mobile_app/constants/colors.dart';
import 'package:mobile_app/models/organization.dart';

/// A club's logo, or its initials when it has none.
class OrganizationAvatar extends StatelessWidget {
  const OrganizationAvatar({
    super.key,
    required this.organization,
    this.radius = 24,
  });

  final Organization organization;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final logo = organization.logoUrl;
    final initials = organization.name
        .split(' ')
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primaryLight,
      foregroundImage: logo != null && logo.isNotEmpty
          ? NetworkImage(logo)
          : null,
      onForegroundImageError: logo != null && logo.isNotEmpty
          ? (_, _) {}
          : null,
      child: Text(
        initials,
        style: TextStyle(
          color: AppColors.primary,
          fontWeight: FontWeight.bold,
          fontSize: radius * 0.6,
        ),
      ),
    );
  }
}
