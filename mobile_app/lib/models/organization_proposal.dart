enum ProposalStatus {
  pending,
  approved,
  rejected;

  static ProposalStatus fromJson(Object? value) => ProposalStatus.values
      .firstWhere((s) => s.name == value, orElse: () => ProposalStatus.pending);
}

/// A club proposed through the "Propose your club" form, reviewed by an admin.
/// [isOrganizer] is the sender's confirmation that they organize the club and
/// agree that its public events are shown in Campus Motion.
class OrganizationProposal {
  final int id;
  final String clubName;
  final String stravaUrl;
  final String description;
  final String contactName;
  final String contactEmail;
  final bool isOrganizer;
  final ProposalStatus status;
  final String? rejectionReason;
  final DateTime submittedAt;

  OrganizationProposal({
    this.id = 0,
    required this.clubName,
    required this.stravaUrl,
    this.description = '',
    required this.contactName,
    required this.contactEmail,
    required this.isOrganizer,
    this.status = ProposalStatus.pending,
    this.rejectionReason,
    DateTime? submittedAt,
  }) : submittedAt = submittedAt ?? DateTime.now();

  factory OrganizationProposal.fromJson(Map<String, dynamic> json) {
    return OrganizationProposal(
      id: json['id'] as int? ?? 0,
      clubName: json['club_name'] as String? ?? '',
      stravaUrl: json['strava_url'] as String? ?? '',
      description: json['description'] as String? ?? '',
      contactName: json['contact_name'] as String? ?? '',
      contactEmail: json['contact_email'] as String? ?? '',
      isOrganizer: json['is_organizer'] as bool? ?? false,
      status: ProposalStatus.fromJson(json['status']),
      rejectionReason: json['rejection_reason'] as String?,
      submittedAt: json['submitted_at'] != null
          ? DateTime.tryParse(json['submitted_at'] as String)?.toLocal()
          : null,
    );
  }

  OrganizationProposal copyWith({
    ProposalStatus? status,
    String? rejectionReason,
  }) {
    return OrganizationProposal(
      id: id,
      clubName: clubName,
      stravaUrl: stravaUrl,
      description: description,
      contactName: contactName,
      contactEmail: contactEmail,
      isOrganizer: isOrganizer,
      status: status ?? this.status,
      rejectionReason: rejectionReason ?? this.rejectionReason,
      submittedAt: submittedAt,
    );
  }

  /// The body of `POST /organization-proposals`: the fields the form fills in.
  Map<String, dynamic> toRequestJson() {
    return {
      'club_name': clubName,
      'strava_url': stravaUrl,
      'description': description,
      'contact_name': contactName,
      'contact_email': contactEmail,
      'is_organizer': isOrganizer,
    };
  }

  /// The full record, as in the data export.
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      ...toRequestJson(),
      'status': status.name,
      'rejection_reason': rejectionReason,
      'submitted_at': submittedAt.toUtc().toIso8601String(),
    };
  }
}
