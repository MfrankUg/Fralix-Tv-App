class Language {
  const Language({
    required this.code,
    required this.name,
  });

  final String code;
  final String name;

  factory Language.fromJson(Map<String, dynamic> json) {
    final code = json['code']?.toString().trim().toLowerCase() ?? '';
    final name = json['name']?.toString().trim();
    return Language(
      code: code,
      name: (name != null && name.isNotEmpty) ? name : code.toUpperCase(),
    );
  }
}
