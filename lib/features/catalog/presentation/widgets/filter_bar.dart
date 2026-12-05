import 'package:flutter/material.dart';

import '../../models/category.dart';
import '../../models/country.dart';
import '../../models/language.dart';

class FilterBar extends StatelessWidget {
  const FilterBar({
    super.key,
    required this.languages,
    required this.countries,
    required this.categories,
    required this.selectedLanguageCode,
    required this.selectedCountryCode,
    required this.selectedCategoryId,
    required this.onLanguageChanged,
    required this.onCountryChanged,
    required this.onCategoryChanged,
    required this.onClearAll,
  });

  final List<Language> languages;
  final List<Country> countries;
  final List<Category> categories;
  final String? selectedLanguageCode;
  final String? selectedCountryCode;
  final String? selectedCategoryId;
  final ValueChanged<String?> onLanguageChanged;
  final ValueChanged<String?> onCountryChanged;
  final ValueChanged<String?> onCategoryChanged;
  final VoidCallback onClearAll;

  Country? get _selectedCountry {
    if (selectedCountryCode == null) return null;
    for (final c in countries) {
      if (c.code == selectedCountryCode) return c;
    }
    return null;
  }

  Language? get _selectedLanguage {
    if (selectedLanguageCode == null) return null;
    for (final l in languages) {
      if (l.code == selectedLanguageCode) return l;
    }
    return null;
  }

  void _openCountryPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CountryPickerSheet(
        countries: countries,
        selectedCode: selectedCountryCode,
        onSelected: (code) {
          Navigator.of(context).pop();
          onCountryChanged(code);
        },
      ),
    );
  }

  void _openLanguagePicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LanguagePickerSheet(
        languages: languages,
        selectedCode: selectedLanguageCode,
        onSelected: (code) {
          Navigator.of(context).pop();
          onLanguageChanged(code);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasActiveFilter = selectedLanguageCode != null ||
        selectedCountryCode != null ||
        selectedCategoryId != null;
    final selectedCountry = _selectedCountry;
    final selectedLanguage = _selectedLanguage;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Language filter row (English pinned first)
        if (languages.isNotEmpty) ...[
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                ActionChip(
                  avatar: Icon(
                    Icons.translate_rounded,
                    size: 16,
                    color: selectedLanguage != null
                        ? Theme.of(context).colorScheme.primary
                        : Colors.white70,
                  ),
                  label: Text(
                    selectedLanguage != null
                        ? selectedLanguage.name
                        : 'All Languages',
                  ),
                  backgroundColor: selectedLanguage != null
                      ? Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.2)
                      : null,
                  onPressed: () => _openLanguagePicker(context),
                ),
                const SizedBox(width: 8),
                ...languages.take(10).map((lang) {
                  final isSelected = lang.code == selectedLanguageCode;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      selected: isSelected,
                      label: Text(lang.name),
                      onSelected: (selected) =>
                          onLanguageChanged(selected ? lang.code : null),
                    ),
                  );
                }),
                if (languages.length > 10)
                  ActionChip(
                    label: Text('+${languages.length - 10} more'),
                    onPressed: () => _openLanguagePicker(context),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],

        // Country filter row
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              ActionChip(
                avatar: Icon(
                  Icons.public_rounded,
                  size: 16,
                  color: selectedCountry != null
                      ? Theme.of(context).colorScheme.primary
                      : Colors.white70,
                ),
                label: Text(
                  selectedCountry != null
                      ? selectedCountry.label
                      : 'All Countries',
                ),
                backgroundColor: selectedCountry != null
                    ? Theme.of(context)
                        .colorScheme
                        .primary
                        .withValues(alpha: 0.2)
                    : null,
                onPressed: () => _openCountryPicker(context),
              ),
              if (selectedCountry != null) ...[
                const SizedBox(width: 8),
                ActionChip(
                  avatar: const Icon(Icons.close_rounded, size: 15),
                  label: const Text('Clear Country'),
                  onPressed: () => onCountryChanged(null),
                ),
              ],
              const SizedBox(width: 8),
              ...countries.take(12).map((country) {
                final isSelected = country.code == selectedCountryCode;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSelected,
                    label: Text(country.label),
                    onSelected: (selected) =>
                        onCountryChanged(selected ? country.code : null),
                  ),
                );
              }),
              if (countries.length > 12)
                ActionChip(
                  label: Text('+${countries.length - 12} more'),
                  onPressed: () => _openCountryPicker(context),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),

        // Category filter row
        SizedBox(
          height: 38,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  selected: selectedCategoryId == null,
                  label: const Text('All Categories'),
                  onSelected: (_) => onCategoryChanged(null),
                ),
              ),
              ...categories.map((category) {
                final isSelected = category.id == selectedCategoryId;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    selected: isSelected,
                    label: Text(category.name),
                    onSelected: (selected) =>
                        onCategoryChanged(selected ? category.id : null),
                  ),
                );
              }),
              if (hasActiveFilter)
                ActionChip(
                  avatar: const Icon(Icons.filter_alt_off_rounded, size: 16),
                  label: const Text('Reset'),
                  onPressed: onClearAll,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LanguagePickerSheet extends StatefulWidget {
  const _LanguagePickerSheet({
    required this.languages,
    required this.selectedCode,
    required this.onSelected,
  });

  final List<Language> languages;
  final String? selectedCode;
  final ValueChanged<String?> onSelected;

  @override
  State<_LanguagePickerSheet> createState() => _LanguagePickerSheetState();
}

class _LanguagePickerSheetState extends State<_LanguagePickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? widget.languages
        : widget.languages
            .where(
              (l) =>
                  l.name.toLowerCase().contains(trimmed) ||
                  l.code.toLowerCase().contains(trimmed),
            )
            .toList(growable: false);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              TextField(
                autofocus: false,
                decoration: const InputDecoration(
                  hintText: 'Search language...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: filtered.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return ListTile(
                        leading: const Icon(Icons.translate_rounded),
                        title: const Text('All Languages'),
                        trailing: widget.selectedCode == null
                            ? Icon(
                                Icons.check_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () => widget.onSelected(null),
                      );
                    }
                    final lang = filtered[index - 1];
                    final isSelected = lang.code == widget.selectedCode;
                    return ListTile(
                      title: Text(lang.name),
                      subtitle: Text(lang.code.toUpperCase()),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      onTap: () => widget.onSelected(lang.code),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CountryPickerSheet extends StatefulWidget {
  const _CountryPickerSheet({
    required this.countries,
    required this.selectedCode,
    required this.onSelected,
  });

  final List<Country> countries;
  final String? selectedCode;
  final ValueChanged<String?> onSelected;

  @override
  State<_CountryPickerSheet> createState() => _CountryPickerSheetState();
}

class _CountryPickerSheetState extends State<_CountryPickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final trimmed = _query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? widget.countries
        : widget.countries
            .where(
              (c) =>
                  c.name.toLowerCase().contains(trimmed) ||
                  c.code.toLowerCase().contains(trimmed),
            )
            .toList(growable: false);

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      minChildSize: 0.4,
      maxChildSize: 0.9,
      builder: (context, scrollController) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              TextField(
                autofocus: false,
                decoration: const InputDecoration(
                  hintText: 'Search country...',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
                onChanged: (value) => setState(() => _query = value),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: filtered.length + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return ListTile(
                        leading: const Icon(Icons.public_rounded),
                        title: const Text('All Countries'),
                        trailing: widget.selectedCode == null
                            ? Icon(
                                Icons.check_rounded,
                                color: Theme.of(context).colorScheme.primary,
                              )
                            : null,
                        onTap: () => widget.onSelected(null),
                      );
                    }
                    final country = filtered[index - 1];
                    final isSelected = country.code == widget.selectedCode;
                    return ListTile(
                      leading: Text(
                        country.flag.isNotEmpty ? country.flag : country.code,
                        style: const TextStyle(fontSize: 20),
                      ),
                      title: Text(country.name),
                      subtitle: Text(country.code),
                      trailing: isSelected
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      onTap: () => widget.onSelected(country.code),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
