enum BillCadence { weekly, monthly, onDemand }

BillCadence billCadenceFromString(String? s) {
  switch (s) {
    case 'weekly':
      return BillCadence.weekly;
    case 'onDemand':
      return BillCadence.onDemand;
    case 'monthly':
    default:
      return BillCadence.monthly;
  }
}

String billCadenceToString(BillCadence c) {
  switch (c) {
    case BillCadence.weekly:
      return 'weekly';
    case BillCadence.onDemand:
      return 'onDemand';
    case BillCadence.monthly:
      return 'monthly';
  }
}

String billCadenceLabel(BillCadence c) {
  switch (c) {
    case BillCadence.weekly:
      return 'Weekly';
    case BillCadence.monthly:
      return 'Monthly';
    case BillCadence.onDemand:
      return 'As needed';
  }
}

class BillTemplate {
  final int? id;
  final String name;
  final String icon;
  final int categoryId;
  final int sourceId;
  final int amount;
  final bool isFixed;
  final BillCadence cadence;

  /// Whether the bill records itself from [sourceId] when it falls due.
  final bool autoPay;

  /// Day of the month (1-31) for monthly bills, weekday (1-7) for weekly ones.
  final int? payDay;

  /// Time of day in minutes after midnight.
  final int payMinute;
  final DateTime? nextDue;

  BillTemplate({
    this.id,
    required this.name,
    required this.icon,
    required this.categoryId,
    required this.sourceId,
    required this.amount,
    required this.isFixed,
    this.cadence = BillCadence.monthly,
    this.autoPay = false,
    this.payDay,
    this.payMinute = 540,
    this.nextDue,
  });

  factory BillTemplate.fromMap(Map<String, dynamic> map) {
    return BillTemplate(
      id: map['id'] as int?,
      name: map['name'] as String,
      icon: map['icon'] as String,
      categoryId: map['categoryId'] as int,
      sourceId: map['sourceId'] as int,
      amount: map['amount'] as int,
      isFixed: (map['isFixed'] as int) == 1,
      cadence: billCadenceFromString(map['cadence'] as String?),
      autoPay: map['autoPay'] == 1,
      payDay: map['payDay'] as int?,
      payMinute: (map['payMinute'] as int?) ?? 540,
      nextDue: DateTime.tryParse((map['nextDue'] as String?) ?? ''),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name,
      'icon': icon,
      'categoryId': categoryId,
      'sourceId': sourceId,
      'amount': amount,
      'isFixed': isFixed ? 1 : 0,
      'cadence': billCadenceToString(cadence),
      'autoPay': autoPay ? 1 : 0,
      'payDay': payDay,
      'payMinute': payMinute,
      'nextDue': nextDue?.toIso8601String(),
    };
  }
}
