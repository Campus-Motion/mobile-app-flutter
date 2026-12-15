import 'package:flutter/material.dart';
import 'package:mobile_app/models/organization.dart';
import 'package:mobile_app/services/error_messages.dart';
import 'package:mobile_app/services/organization_service.dart';

/// Optimistic follow and unfollow for club screens: the button flips at
/// once, and rolls back with a SnackBar if the request fails.
mixin OrganizationFollowToggle<T extends StatefulWidget> on State<T> {
  /// Follow requests in flight, across screens, by organization id.
  static final Map<int, Future<void>> _inFlight = {};

  /// Completes when every follow request in flight has finished, so a
  /// reload never reads the state from before a tap.
  static Future<void> pendingFollows() => Future.wait(_inFlight.values);

  /// Calls [apply] with the new state at once, with the server's follower
  /// count when it answers, and with [organization] again on failure.
  Future<void> toggleFollow(
    Organization organization,
    void Function(Organization) apply,
  ) async {
    if (_inFlight.containsKey(organization.id)) return;
    final request = _send(organization, apply);
    _inFlight[organization.id] = request;
    try {
      await request;
    } finally {
      _inFlight.remove(organization.id);
    }
  }

  Future<void> _send(
    Organization organization,
    void Function(Organization) apply,
  ) async {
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
    }
  }
}
