class AppSettings {
  const AppSettings({
    this.agencyName = 'ShipSprint',
    this.defaultCurrency = 'USD',
    this.sprintWarnDays = 3,
    this.paymentWarnDays = 5,
    this.infraWarnDays = 30,
    this.updatedAt,
  });

  final String agencyName;
  final String defaultCurrency;
  final int sprintWarnDays;
  final int paymentWarnDays;
  final int infraWarnDays;
  final DateTime? updatedAt;

  AppSettings copyWith({
    String? agencyName,
    String? defaultCurrency,
    int? sprintWarnDays,
    int? paymentWarnDays,
    int? infraWarnDays,
    DateTime? updatedAt,
  }) {
    return AppSettings(
      agencyName: agencyName ?? this.agencyName,
      defaultCurrency: defaultCurrency ?? this.defaultCurrency,
      sprintWarnDays: sprintWarnDays ?? this.sprintWarnDays,
      paymentWarnDays: paymentWarnDays ?? this.paymentWarnDays,
      infraWarnDays: infraWarnDays ?? this.infraWarnDays,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}
