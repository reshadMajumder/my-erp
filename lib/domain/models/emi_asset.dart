import 'package:flutter/material.dart';

enum EmiAssetCategory {
  laptop('laptop', 'Laptop', Icons.laptop_mac_rounded),
  phone('phone', 'Phone', Icons.smartphone_rounded),
  electronics('electronics', 'Electronics', Icons.devices_other_rounded),
  vehicle('vehicle', 'Vehicle', Icons.directions_car_outlined),
  furniture('furniture', 'Furniture', Icons.chair_outlined),
  appliance('appliance', 'Appliance', Icons.kitchen_outlined),
  other('other', 'Other', Icons.inventory_2_outlined);

  const EmiAssetCategory(this.dbValue, this.label, this.icon);
  final String dbValue;
  final String label;
  final IconData icon;

  static EmiAssetCategory fromDb(String? value) {
    return EmiAssetCategory.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => EmiAssetCategory.electronics,
    );
  }
}

enum EmiInstallmentStatus {
  pending('pending', 'Pending'),
  paid('paid', 'Paid');

  const EmiInstallmentStatus(this.dbValue, this.label);
  final String dbValue;
  final String label;

  static EmiInstallmentStatus fromDb(String? value) {
    return EmiInstallmentStatus.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => EmiInstallmentStatus.pending,
    );
  }
}

class EmiAsset {
  const EmiAsset({
    required this.id,
    required this.name,
    required this.category,
    this.vendorOrLender,
    required this.purchaseDate,
    required this.totalPrice,
    this.downPayment = 0,
    required this.totalInstallments,
    required this.monthlyEmi,
    required this.currency,
    required this.firstEmiDate,
    this.notes,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final EmiAssetCategory category;
  final String? vendorOrLender;
  final DateTime purchaseDate;
  final double totalPrice;
  final double downPayment;
  final int totalInstallments;
  final double monthlyEmi;
  final String currency;
  final DateTime firstEmiDate;
  final String? notes;
  final DateTime createdAt;
  final DateTime updatedAt;

  double get financedAmount => (totalPrice - downPayment).clamp(0.0, double.infinity);

  double get totalEmiPayable => monthlyEmi * totalInstallments;
}

class EmiInstallment {
  const EmiInstallment({
    required this.id,
    required this.emiAssetId,
    required this.installmentNumber,
    required this.dueDate,
    required this.amount,
    required this.status,
    this.paidAt,
    this.paymentMethod,
    this.notes,
    required this.createdAt,
  });

  final String id;
  final String emiAssetId;
  final int installmentNumber;
  final DateTime dueDate;
  final double amount;
  final EmiInstallmentStatus status;
  final DateTime? paidAt;
  final String? paymentMethod;
  final String? notes;
  final DateTime createdAt;

  bool get isPaid => status == EmiInstallmentStatus.paid;
}

class EmiInstallmentDraft {
  const EmiInstallmentDraft({
    required this.installmentNumber,
    required this.dueDate,
    required this.amount,
    required this.status,
    this.paidAt,
  });

  final int installmentNumber;
  final DateTime dueDate;
  final double amount;
  final EmiInstallmentStatus status;
  final DateTime? paidAt;
}

class EmiAssetSummary {
  const EmiAssetSummary({
    required this.asset,
    required this.installments,
    required this.paidCount,
    required this.remainingCount,
    required this.totalCount,
    required this.paidEmiAmount,
    required this.remainingEmiAmount,
    required this.totalScheduledEmiAmount,
    required this.totalPaidWithDownPayment,
    required this.progressRatio,
    required this.isCompleted,
    required this.nextDueInstallment,
    required this.overdueCount,
    required this.estimatedPayoffDate,
  });

  final EmiAsset asset;
  final List<EmiInstallment> installments;
  final int paidCount;
  final int remainingCount;
  final int totalCount;
  final double paidEmiAmount;
  final double remainingEmiAmount;
  final double totalScheduledEmiAmount;
  final double totalPaidWithDownPayment;
  final double progressRatio;
  final bool isCompleted;
  final EmiInstallment? nextDueInstallment;
  final int overdueCount;
  final DateTime estimatedPayoffDate;
}

class EmiPortfolioSummary {
  const EmiPortfolioSummary({
    required this.activeAssetsCount,
    required this.completedAssetsCount,
    required this.totalAssetsCount,
    required this.monthlyCommitment,
    required this.totalPaidEmiAmount,
    required this.totalPaidWithDownPayment,
    required this.totalRemainingAmount,
    required this.totalAssetValue,
    required this.totalInstallmentsPaid,
    required this.totalInstallmentsRemaining,
    required this.overdueInstallmentsCount,
    required this.currency,
  });

  static const empty = EmiPortfolioSummary(
    activeAssetsCount: 0,
    completedAssetsCount: 0,
    totalAssetsCount: 0,
    monthlyCommitment: 0,
    totalPaidEmiAmount: 0,
    totalPaidWithDownPayment: 0,
    totalRemainingAmount: 0,
    totalAssetValue: 0,
    totalInstallmentsPaid: 0,
    totalInstallmentsRemaining: 0,
    overdueInstallmentsCount: 0,
    currency: 'USD',
  );

  final int activeAssetsCount;
  final int completedAssetsCount;
  final int totalAssetsCount;
  final double monthlyCommitment;
  final double totalPaidEmiAmount;
  final double totalPaidWithDownPayment;
  final double totalRemainingAmount;
  final double totalAssetValue;
  final int totalInstallmentsPaid;
  final int totalInstallmentsRemaining;
  final int overdueInstallmentsCount;
  final String currency;
}
