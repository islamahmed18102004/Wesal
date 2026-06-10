class Alimony {
  final String id;
  final double amount;
  final String startDate;
  final String frequency;
  final String? nextPaymentDate;
  final String? paymentMethod;
  final String? status;
  final List<dynamic>? history;

  Alimony({
    required this.id,
    required this.amount,
    required this.startDate,
    required this.frequency,
    this.nextPaymentDate,
    this.paymentMethod,
    this.status,
    this.history,
  });

  factory Alimony.fromJson(Map<String, dynamic> json) {
    // Server sends frequency as an Enum (int or string), potentially PascalCase
    String freqMapping(dynamic val) {
      if (val == null) return 'غير محددة';
      final s = val.toString().toLowerCase().trim();
      if (s == 'daily') return 'يومياً';
      if (s == '0' || s == 'monthly') return 'شهرياً';
      if (s == '1' || s == 'weekly') return 'أسبوعياً';
      if (s == '2' || s == 'yearly') return 'سنوياً';
      return 'غير محددة';
    }

    // Handle different possible field names for amount, including PascalCase
    double parseAmount(Map<String, dynamic> json) {
      final val =
          json['amount'] ??
          json['Amount'] ??
          json['monthlyAmount'] ??
          json['MonthlyAmount'] ??
          json['value'] ??
          json['Value'];
      final raw = double.tryParse(val?.toString() ?? '0') ?? 0.0;
      return raw > 10000 ? raw / 100 : raw;
    }

    return Alimony(
      id: (json['id'] ?? json['Id'])?.toString() ?? '',
      amount: parseAmount(json),
      startDate: (json['startDate'] ?? json['StartDate'])?.toString() ?? '',
      frequency: freqMapping(
        json['frequency'] ??
            json['Frequency'] ??
            json['alimonyFrequency'] ??
            json['AlimonyFrequency'],
      ),
      nextPaymentDate: (json['nextPaymentDate'] ?? json['NextPaymentDate'])
          ?.toString(),
      paymentMethod: (json['paymentMethod'] ?? json['PaymentMethod'])
          ?.toString(),
      status: (json['status'] ?? json['Status'])?.toString(),
      history: (json['history'] ?? json['History']) as List?,
    );
  }
}

class PaymentDue {
  final String id;
  final double amount;
  final String dueDate;
  final String? paidAt;
  final String? status;
  final String? billingMonth;

  PaymentDue({
    required this.id,
    required this.amount,
    required this.dueDate,
    this.paidAt,
    this.status,
    this.billingMonth,
  });

  factory PaymentDue.fromJson(Map<String, dynamic> json) {
    double parseAmount(Map<String, dynamic> json) {
      final val =
          json['amount'] ?? json['Amount'] ?? json['value'] ?? json['Value'];
      final raw = double.tryParse(val?.toString() ?? '0') ?? 0.0;
      return raw > 10000 ? raw / 100 : raw;
    }

    return PaymentDue(
      id: (json['id'] ?? json['Id'])?.toString() ?? '',
      amount: parseAmount(json),
      dueDate:
          (json['dueDate'] ?? json['DueDate'] ?? json['date'] ?? json['Date'])
              ?.toString() ??
          '',
      paidAt: (json['paidAt'] ?? json['PaidAt'])?.toString(),
      status: (json['status'] ?? json['Status'])?.toString(),
      billingMonth: (json['billingMonth'] ?? json['BillingMonth'])?.toString(),
    );
  }

  bool get isPaid => paidAt != null || status?.toLowerCase() == 'success';
}

class PagedResponse<T> {
  final List<T> items;
  final int totalCount;

  PagedResponse({required this.items, required this.totalCount});

  factory PagedResponse.fromJson(
    Map<String, dynamic> json,
    T Function(Map<String, dynamic>) fromJsonT,
  ) {
    final List<dynamic> itemsJson = json['items'] ?? [];
    return PagedResponse(
      items: itemsJson
          .map((i) => fromJsonT(i as Map<String, dynamic>))
          .toList(),
      totalCount: json['totalCount'] ?? itemsJson.length,
    );
  }
}
