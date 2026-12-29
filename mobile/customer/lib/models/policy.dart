class Policy {
  const Policy({
    required this.type,
    required this.version,
    required this.contentEn,
    this.contentAr,
    required this.publishedAt,
    this.requiresAcceptance = true,
  });

  final String type;
  final String version;
  final String contentEn;
  final String? contentAr;
  final DateTime publishedAt;
  final bool requiresAcceptance;

  factory Policy.fromJson(Map<String, dynamic> json) => Policy(
    type: json['type']?.toString() ?? '',
    version: json['version']?.toString() ?? '',
    contentEn: json['contentEn']?.toString() ?? '',
    contentAr: json['contentAr']?.toString(),
    publishedAt: DateTime.tryParse(json['publishedAt']?.toString() ?? '') ??
        DateTime.now(),
    requiresAcceptance: json['requiresAcceptance'] != false,
  );

  Map<String, dynamic> toJson() => {
    'type': type,
    'version': version,
    'contentEn': contentEn,
    'contentAr': contentAr,
    'publishedAt': publishedAt.toIso8601String(),
    'requiresAcceptance': requiresAcceptance,
  };

  String getContent(String language) {
    if (language == 'ar' && contentAr != null && contentAr!.isNotEmpty) {
      return contentAr!;
    }
    return contentEn;
  }

  bool get hasArabicContent => contentAr != null && contentAr!.isNotEmpty;
}

class PoliciesResponse {
  const PoliciesResponse({
    required this.policies,
    this.requiresAcceptance = false,
  });

  final List<Policy> policies;
  final bool requiresAcceptance;

  factory PoliciesResponse.fromJson(Map<String, dynamic> json) {
    final rawPolicies = json['policies'];
    if (rawPolicies is! List) {
      throw const FormatException('Policy response is missing policies.');
    }
    if (rawPolicies.any((item) => item is! Map)) {
      throw const FormatException('Policy response contains invalid policies.');
    }
    return PoliciesResponse(
      policies: rawPolicies
          .whereType<Map>()
          .map((item) => Policy.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
      requiresAcceptance: json['requiresAcceptance'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'policies': policies.map((p) => p.toJson()).toList(),
    'requiresAcceptance': requiresAcceptance,
  };

  Policy? getByType(String type) {
    try {
      return policies.firstWhere((p) => p.type == type);
    } catch (_) {
      return null;
    }
  }

  List<Policy> get acceptingRequired =>
      policies.where((p) => p.requiresAcceptance).toList();
}