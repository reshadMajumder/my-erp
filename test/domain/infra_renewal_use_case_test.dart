import 'package:flutter_test/flutter_test.dart';
import 'package:my_erp/domain/models/infra_asset.dart';
import 'package:my_erp/domain/use_cases/infra_renewal_use_case.dart';

void main() {
  const useCase = InfraRenewalUseCase();

  test('advances monthly renewal with end-of-month clamping', () {
    expect(
      useCase.nextRenewalDate(DateTime(2026, 1, 31), BillingCycle.monthly),
      DateTime(2026, 2, 28),
    );
  });

  test('advances quarterly and yearly renewals accurately', () {
    expect(
      useCase.nextRenewalDate(DateTime(2026, 11, 30), BillingCycle.quarterly),
      DateTime(2027, 2, 28),
    );
    expect(
      useCase.nextRenewalDate(DateTime(2024, 2, 29), BillingCycle.yearly),
      DateTime(2025, 2, 28),
    );
  });
}
