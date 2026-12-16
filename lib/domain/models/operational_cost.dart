class OperationalCost {
  const OperationalCost({
    required this.id,
    required this.date,
    required this.localDate,
    required this.description,
    required this.amount,
    required this.createdAt,
  });

  final String id;
  final String date;
  final String localDate;
  final String description;
  final int amount;
  final String createdAt;

  Map<String, dynamic> toMap() => {
        'id': id,
        'date': date,
        'localDate': localDate,
        'description': description,
        'amount': amount,
        'createdAt': createdAt,
      };

  factory OperationalCost.fromMap(Map<String, dynamic> map) {
    final rawDate = map['date']?.toString() ?? '';
    final parsed = DateTime.tryParse(rawDate)?.toLocal();
    final fallbackLocalDate = parsed != null
        ? '${parsed.year.toString().padLeft(4, '0')}-'
            '${parsed.month.toString().padLeft(2, '0')}-'
            '${parsed.day.toString().padLeft(2, '0')}'
        : (rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate);

    return OperationalCost(
      id: map['id']?.toString() ?? '',
      date: rawDate,
      localDate: map['localDate']?.toString() ?? fallbackLocalDate,
      description: map['description']?.toString() ?? '',
      amount: (map['amount'] as num?)?.round() ?? 0,
      createdAt: map['createdAt']?.toString() ?? rawDate,
    );
  }
}
