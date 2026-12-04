import 'package:flutter/material.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/organization_service.dart';

/// Optimistic follow and unfollow for club screens: the button flips at
/// once, and rolls back with a SnackBar if the request fails.
mixin OrganizationFollowToggle<T extends StatefulWidget> on State<T> {
  final Set<int> _pendingFollows = {};

  /// Calls [apply] with the new state at once, with the server's follower
  /// count when it answers, and with [organization] again on failure.
  Future<void> toggleFollow(
    Organization organization,
    void Function(Organization) apply,
  ) async {
    if (!_pendingFollows.add(organization.id)) return;
    final wasFollowing = organization.isFollowed;
    final next = organization.copyWith(
      isFollowed: !wasFollowing,
      followerCount: organization.followerCount + (wasFollowing ? -1 : 1),
    );
    apply(next);
    try {
      final service = OrganizationService();
      final count = wasFollowing
          ? await service.unfollow(organization.id)
          : await service.follow(organization.id);
      if (!mounted) return;
      if (count != null) apply(next.copyWith(followerCount: count));
    } catch (e) {
      if (!mounted) return;
      apply(organization);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            friendlyErrorMessage(
              e,
              action: wasFollowing
                  ? 'Could not unfollow ${organization.name}'
                  : 'Could not follow ${organization.name}',
            ),
          ),
        ),
      );
    } finally {
      _pendingFollows.remove(organization.id);
    }
  }
}
