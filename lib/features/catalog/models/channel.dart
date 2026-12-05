class Channel {
  const Channel({
    required this.id,
    required this.name,
    required this.country,
    required this.categories,
    this.languages = const <String>[],
    this.logo,
    this.isNsfw = false,
  });

  final String id;
  final String name;
  final String country;
  final List<String> categories;
  final List<String> languages;
  final String? logo;
  final bool isNsfw;

  Channel copyWith({
    List<String>? languages,
  }) {
    return Channel(
      id: id,
      name: name,
      country: country,
      categories: categories,
      languages: languages ?? this.languages,
      logo: logo,
      isNsfw: isNsfw,
    );
  }

  factory Channel.fromJson(Map<String, dynamic> json) {
    final rawLogo = json['logo']?.toString().trim();
    final rawCategories = json['categories'];
    final categories = rawCategories is List
        ? rawCategories
            .map((e) => e?.toString().trim() ?? '')
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    final rawLanguages = json['languages'];
    final languages = rawLanguages is List
        ? rawLanguages
            .map((e) => e?.toString().trim().toLowerCase() ?? '')
            .where((e) => e.isNotEmpty)
            .toList(growable: false)
        : const <String>[];

    return Channel(
      id: json['id']?.toString().trim() ?? '',
      name: json['name']?.toString().trim() ?? '',
      country: json['country']?.toString().trim().toUpperCase() ?? '',
      categories: categories,
      languages: languages,
      logo: (rawLogo != null && rawLogo.isNotEmpty) ? rawLogo : null,
      isNsfw: json['is_nsfw'] == true,
    );
  }
}
