class WorkoutDraft {
  final String? draftId;
  final int? userId;
  final String sportType;
  final int elapsedSeconds;
  final double distanceKm;
  final bool isSummarizing;
  final String title;
  final String notes;
  final bool isPublic;
  final DateTime savedAt;

  const WorkoutDraft({
    this.draftId,
    this.userId,
    required this.sportType,
    required this.elapsedSeconds,
    required this.distanceKm,
    required this.savedAt,
    this.isSummarizing = false,
    this.title = '',
    this.notes = '',
    this.isPublic = false,
  });

  Duration get elapsed => Duration(seconds: elapsedSeconds);

  factory WorkoutDraft.fromJson(Map<String, dynamic> json) {
    final rawElapsed = json['elapsed_seconds'] as int? ?? 0;
    final rawDistance = json['distance_km'] != null
        ? double.tryParse(json['distance_km'].toString()) ?? 0.0
        : 0.0;
    return WorkoutDraft(
      draftId: json['draft_id'] as String?,
      userId: json['user_id'] as int?,
      sportType: json['sport_type'] as String? ?? 'run',
      elapsedSeconds: rawElapsed < 0 ? 0 : rawElapsed,
      distanceKm: rawDistance < 0 ? 0.0 : rawDistance,
      isSummarizing: json['is_summarizing'] as bool? ?? false,
      title: json['title'] as String? ?? '',
      notes: json['notes'] as String? ?? '',
      isPublic: json['is_public'] as bool? ?? false,
      savedAt: json['saved_at'] != null
          ? DateTime.tryParse(json['saved_at'].toString())?.toLocal() ??
                DateTime.now()
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (draftId != null) 'draft_id': draftId,
      if (userId != null) 'user_id': userId,
      'sport_type': sportType,
      'elapsed_seconds': elapsedSeconds,
      'distance_km': distanceKm,
      'is_summarizing': isSummarizing,
      'title': title,
      'notes': notes,
      'is_public': isPublic,
      'saved_at': savedAt.toUtc().toIso8601String(),
    };
  }
}
