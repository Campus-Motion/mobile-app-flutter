import 'dart:convert';

class HealthData {
  static const int retentionYears = 2;

  /// `client_key_version` of records whose `sensitive_data` is encrypted on
  /// the device (HealthKeyService). Version 1 records hold plain JSON.
  static const int encryptedKeyVersion = 2;
  static final RegExp _isoDatePrefix = RegExp(r'^(\d{4})-(\d{2})-(\d{2})');

  final String? born; // ISO8601 date YYYY-MM-DD
  final double? weightKg;
  final double? heightCm;
  final String? sensitiveData;
  final int? clientKeyVersion;
  final DateTime? consentGivenAt;
  final String? retainUntil;
  final DateTime? deletionRequestedAt;

  HealthData({
    this.born,
    this.weightKg,
    this.heightCm,
    this.sensitiveData,
    this.clientKeyVersion,
    this.consentGivenAt,
    this.retainUntil,
    this.deletionRequestedAt,
  });

  /// Formats [date] as an ISO 8601 date string (`YYYY-MM-DD`).
  static String formatDate(DateTime date) {
    final year = date.year.toString().padLeft(4, '0');
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Parses [raw] into a validated `YYYY-MM-DD` string, or `null` if missing
  /// or invalid. Accepts bare dates (`YYYY-MM-DD`) and ISO 8601 timestamps.
  static String? normalizeDate(dynamic raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final match = _isoDatePrefix.firstMatch(trimmed);
    if (match == null) return null;
    if (DateTime.tryParse(trimmed) == null) return null;

    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final calendar = DateTime.utc(year, month, day);
    if (calendar.year != year ||
        calendar.month != month ||
        calendar.day != day) {
      return null;
    }
    return formatDate(calendar);
  }

  /// Computes the GDPR retention date (`YYYY-MM-DD`) [retentionYears] years
  /// after [consentGivenAt] in UTC.
  static String computeRetainUntil(DateTime consentGivenAt) {
    final utc = consentGivenAt.toUtc();
    final targetYear = utc.year + retentionYears;
    final isLeapTarget =
        (targetYear % 4 == 0 && targetYear % 100 != 0) || targetYear % 400 == 0;
    final targetDay = (utc.month == 2 && utc.day == 29 && !isLeapTarget)
        ? 28
        : utc.day;
    return formatDate(DateTime.utc(targetYear, utc.month, targetDay));
  }

  /// Parses a record. [decrypted] is the decrypted `sensitive_data` of an
  /// encrypted record (weight, height and birth date); without it the
  /// plaintext fields of a version 1 record are read.
  factory HealthData.fromJson(
    Map<String, dynamic> jsonMap, {
    Map<String, dynamic>? decrypted,
  }) {
    double? wKg = _parseDouble(jsonMap['weight_kg']);
    double? hCm = _parseDouble(jsonMap['height_cm']);
    dynamic born = jsonMap['born'];

    if (decrypted != null) {
      wKg = _parseDouble(decrypted['weight_kg']);
      hCm = _parseDouble(decrypted['height_cm']);
      born = decrypted['born'];
    } else if (jsonMap['sensitive_data'] != null) {
      try {
        final sensitive = json.decode(jsonMap['sensitive_data']);
        if (sensitive['weight_kg'] != null) {
          wKg = _parseDouble(sensitive['weight_kg']);
        }
        if (sensitive['height_cm'] != null) {
          hCm = _parseDouble(sensitive['height_cm']);
        }
      } catch (_) {}
    }

    return HealthData(
      born: normalizeDate(born),
      weightKg: wKg,
      heightCm: hCm,
      sensitiveData: jsonMap['sensitive_data'] as String?,
      clientKeyVersion: jsonMap['client_key_version'] as int?,
      consentGivenAt: jsonMap['consent_given_at'] != null
          ? DateTime.parse(jsonMap['consent_given_at'] as String)
          : null,
      retainUntil: normalizeDate(jsonMap['retain_until']),
      deletionRequestedAt: jsonMap['deletion_requested_at'] != null
          ? DateTime.parse(jsonMap['deletion_requested_at'] as String)
          : null,
    );
  }

  static double? _parseDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  /// The values that are encrypted before they leave the device.
  Map<String, dynamic> toSensitiveJson() => {
    'weight_kg': ?weightKg,
    'height_cm': ?heightCm,
    'born': ?normalizeDate(born),
  };

  /// The decrypted record for Settings, Export My Data.
  Map<String, dynamic> toExportJson() => {
    ...toSensitiveJson(),
    ..._consentJson(),
  };

  /// The request body, with [sensitiveData] the encrypted [toSensitiveJson].
  Map<String, dynamic> toJson({required String sensitiveData}) => {
    'sensitive_data': sensitiveData,
    'client_key_version': encryptedKeyVersion,
    ..._consentJson(),
  };

  Map<String, dynamic> _consentJson() => {
    if (consentGivenAt != null)
      'consent_given_at': consentGivenAt!.toUtc().toIso8601String(),
    'retain_until': ?normalizeDate(retainUntil),
  };
}
