class Country {
  const Country({
    required this.code,
    required this.name,
    this.flag = '',
  });

  final String code;
  final String name;
  final String flag;

  factory Country.fromJson(Map<String, dynamic> json) {
    final code = json['code']?.toString().trim().toUpperCase() ?? '';
    final name = json['name']?.toString().trim();
    final flag = json['flag']?.toString().trim() ?? '';
    return Country(
      code: code,
      name: (name != null && name.isNotEmpty) ? name : code,
      flag: flag,
    );
  }

  String get label => flag.isNotEmpty ? '$flag $name' : name;
}
