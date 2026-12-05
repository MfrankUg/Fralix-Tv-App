class Category {
  const Category({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;

  factory Category.fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString().trim() ?? '';
    final name = json['name']?.toString().trim();
    return Category(
      id: id,
      name: (name != null && name.isNotEmpty) ? name : id,
    );
  }
}
