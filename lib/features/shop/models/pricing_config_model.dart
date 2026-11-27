class JourneyCategoryConfig {
  String categoryName;
  double maxDistanceKm; // e.g. 50, 200, 500, 99999
  double rateMultiplier; // e.g. 1.0, 0.95, 0.90, 0.85
  double baseFareMultiplier; // e.g. 1.0, 1.25, 1.50, 2.00
  double platformCommissionPercent; // e.g. 15.0, 15.0, 12.0, 10.0
  double roadAllowance; // Driver allowance for long-haul

  JourneyCategoryConfig({
    required this.categoryName,
    required this.maxDistanceKm,
    required this.rateMultiplier,
    this.baseFareMultiplier = 1.0,
    this.platformCommissionPercent = 15.0,
    required this.roadAllowance,
  });

  Map<String, dynamic> toJson() => {
        'categoryName': categoryName,
        'maxDistanceKm': maxDistanceKm,
        'rateMultiplier': rateMultiplier,
        'baseFareMultiplier': baseFareMultiplier,
        'platformCommissionPercent': platformCommissionPercent,
        'roadAllowance': roadAllowance,
      };

  factory JourneyCategoryConfig.fromJson(Map<String, dynamic> json) {
    final name = json['categoryName'] ?? 'Short Journey';
    double defaultBaseMult = 1.0;
    double defaultRateMult = 1.0;
    double defaultCommPercent = 15.0;
    double defaultRoadAllow = 0.0;

    if (name.contains('Medium')) {
      defaultBaseMult = 1.25;
      defaultRateMult = 0.95;
      defaultCommPercent = 15.0;
      defaultRoadAllow = 30.0;
    } else if (name.contains('Long')) {
      defaultBaseMult = 1.50;
      defaultRateMult = 0.90;
      defaultCommPercent = 12.0;
      defaultRoadAllow = 80.0;
    } else if (name.contains('Interstate') || name.contains('Cross')) {
      defaultBaseMult = 2.00;
      defaultRateMult = 0.85;
      defaultCommPercent = 10.0;
      defaultRoadAllow = 150.0;
    }

    return JourneyCategoryConfig(
      categoryName: name,
      maxDistanceKm: (json['maxDistanceKm'] ?? 50.0).toDouble(),
      rateMultiplier: (json['rateMultiplier'] ?? defaultRateMult).toDouble(),
      baseFareMultiplier: (json['baseFareMultiplier'] ?? defaultBaseMult).toDouble(),
      platformCommissionPercent: (json['platformCommissionPercent'] ?? defaultCommPercent).toDouble(),
      roadAllowance: (json['roadAllowance'] ?? defaultRoadAllow).toDouble(),
    );
  }
}

class PricingConfigModel {
  double platformCommissionPercent; // Global fallback commission %
  List<JourneyCategoryConfig> journeyCategories;

  PricingConfigModel({
    this.platformCommissionPercent = 15.0,
    required this.journeyCategories,
  });

  static PricingConfigModel defaultDefaults() {
    return PricingConfigModel(
      platformCommissionPercent: 15.0,
      journeyCategories: [
        JourneyCategoryConfig(
          categoryName: 'Short Journey (Intra-City <= 50 km)',
          maxDistanceKm: 50.0,
          rateMultiplier: 1.0,
          baseFareMultiplier: 1.0,
          platformCommissionPercent: 15.0,
          roadAllowance: 0.0,
        ),
        JourneyCategoryConfig(
          categoryName: 'Medium Journey (50 - 200 km)',
          maxDistanceKm: 200.0,
          rateMultiplier: 0.95,
          baseFareMultiplier: 1.25,
          platformCommissionPercent: 15.0,
          roadAllowance: 30.0,
        ),
        JourneyCategoryConfig(
          categoryName: 'Long Haul (200 - 500 km)',
          maxDistanceKm: 500.0,
          rateMultiplier: 0.90,
          baseFareMultiplier: 1.50,
          platformCommissionPercent: 12.0,
          roadAllowance: 80.0,
        ),
        JourneyCategoryConfig(
          categoryName: 'Interstate / Cross-Country (> 500 km)',
          maxDistanceKm: 99999.0,
          rateMultiplier: 0.85,
          baseFareMultiplier: 2.00,
          platformCommissionPercent: 10.0,
          roadAllowance: 150.0,
        ),
      ],
    );
  }

  factory PricingConfigModel.fromJson(Map<String, dynamic> json) {
    List<JourneyCategoryConfig> categories = [];
    if (json['journeyCategories'] is List) {
      categories = (json['journeyCategories'] as List)
          .map((c) => JourneyCategoryConfig.fromJson(Map<String, dynamic>.from(c)))
          .toList();
    }
    if (categories.isEmpty) {
      categories = defaultDefaults().journeyCategories;
    }

    return PricingConfigModel(
      platformCommissionPercent: (json['platformCommissionPercent'] ?? 15.0).toDouble(),
      journeyCategories: categories,
    );
  }

  /// Get the matching journey category and commission percentage for a given distance in KM
  JourneyCategoryConfig getCategoryForDistance(double distanceKm) {
    if (journeyCategories.isEmpty) {
      return defaultDefaults().journeyCategories.first;
    }
    for (var cat in journeyCategories) {
      if (distanceKm <= cat.maxDistanceKm) {
        return cat;
      }
    }
    return journeyCategories.last;
  }
}
