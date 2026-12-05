import 'category.dart';
import 'channel.dart';
import 'country.dart';
import 'language.dart';
import 'stream_source.dart';

class CatalogData {
  const CatalogData({
    required this.channels,
    required this.channelsById,
    required this.streamsByChannel,
    required this.categories,
    required this.categoriesById,
    required this.countries,
    required this.countriesByCode,
    required this.languages,
    required this.languagesByCode,
    required this.lastSyncedAt,
    required this.isFromCache,
  });

  final List<Channel> channels;
  final Map<String, Channel> channelsById;
  final Map<String, List<StreamSource>> streamsByChannel;
  final List<Category> categories;
  final Map<String, Category> categoriesById;
  final List<Country> countries;
  final Map<String, Country> countriesByCode;
  final List<Language> languages;
  final Map<String, Language> languagesByCode;
  final DateTime lastSyncedAt;
  final bool isFromCache;

  List<StreamSource> streamsFor(String channelId) =>
      streamsByChannel[channelId] ?? const <StreamSource>[];

  Channel? channelById(String channelId) => channelsById[channelId];

  Country? countryFor(String code) => countriesByCode[code.toUpperCase()];

  Category? categoryFor(String id) => categoriesById[id];

  Language? languageFor(String code) => languagesByCode[code.toLowerCase()];
}
