import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../favorites/providers/favorites_providers.dart';
import '../../player/presentation/player_screen.dart';
import '../models/catalog_data.dart';
import '../models/channel.dart';
import '../providers/catalog_providers.dart';
import 'widgets/channel_tile.dart';
import 'widgets/filter_bar.dart';
import 'widgets/recents_rail.dart';

class CatalogScreen extends ConsumerStatefulWidget {
  const CatalogScreen({super.key});

  @override
  ConsumerState<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends ConsumerState<CatalogScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _isGridView = false;
  bool _isRefreshing = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    if (_isRefreshing) return;
    setState(() => _isRefreshing = true);
    final errorMessage =
        await ref.read(catalogProvider.notifier).refreshCatalog();
    if (!mounted) return;
    setState(() => _isRefreshing = false);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    if (errorMessage != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Offline / Refresh failed: $errorMessage'),
        ),
      );
    } else {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Channel catalog synced from iptv-org'),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  void _openPlayer(CatalogData catalog, Channel channel) {
    final streams = catalog.streamsFor(channel.id);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlayerScreen(
          channel: channel,
          streams: streams,
        ),
      ),
    );
  }

  String _formatSyncLabel(CatalogData catalog) {
    final diff = DateTime.now().difference(catalog.lastSyncedAt);
    final relative = switch (diff) {
      Duration(inMinutes: < 1) => 'just now',
      Duration(inHours: < 1) => '${diff.inMinutes}m ago',
      Duration(inDays: < 1) => '${diff.inHours}h ago',
      _ => '${diff.inDays}d ago',
    };
    return '${catalog.channels.length} channels • Synced $relative';
  }

  @override
  Widget build(BuildContext context) {
    final catalogAsync = ref.watch(catalogProvider);
    final filteredChannels = ref.watch(filteredChannelsProvider);
    final recentChannels = ref.watch(recentChannelsProvider);
    final favoriteIds = ref.watch(favoritesProvider);
    final searchQuery = ref.watch(searchQueryProvider);
    final selectedLanguage = ref.watch(selectedLanguageProvider);
    final selectedCountry = ref.watch(selectedCountryProvider);
    final selectedCategory = ref.watch(selectedCategoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'IPTV Stream',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (catalogAsync.valueOrNull case final catalog?)
              Text(
                _formatSyncLabel(catalog),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: Colors.white.withValues(alpha: 0.55),
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _isGridView ? 'List view' : 'Grid view',
            onPressed: () => setState(() => _isGridView = !_isGridView),
            icon: Icon(
              _isGridView
                  ? Icons.view_list_rounded
                  : Icons.grid_view_rounded,
            ),
          ),
          IconButton(
            tooltip: 'Refresh Catalog',
            onPressed: _isRefreshing ? null : _handleRefresh,
            icon: _isRefreshing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync_rounded),
          ),
        ],
      ),
      body: catalogAsync.when(
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('Syncing iptv-org channel catalog...'),
            ],
          ),
        ),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.cloud_off_rounded,
                  size: 48,
                  color: Colors.white54,
                ),
                const SizedBox(height: 12),
                Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _handleRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Retry Sync'),
                ),
              ],
            ),
          ),
        ),
        data: (catalog) {
          final showRecents = recentChannels.isNotEmpty &&
              searchQuery.isEmpty &&
              selectedLanguage == null &&
              selectedCountry == null &&
              selectedCategory == null;

          return RefreshIndicator(
            onRefresh: _handleRefresh,
            child: Column(
              children: [
                // Search bar
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search ${catalog.channels.length} live channels...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                _searchController.clear();
                                ref.read(searchQueryProvider.notifier).state =
                                    '';
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                    ),
                    onChanged: (value) =>
                        ref.read(searchQueryProvider.notifier).state = value,
                  ),
                ),

                // Language, Country & Category filter chips
                FilterBar(
                  languages: catalog.languages,
                  countries: catalog.countries,
                  categories: catalog.categories,
                  selectedLanguageCode: selectedLanguage,
                  selectedCountryCode: selectedCountry,
                  selectedCategoryId: selectedCategory,
                  onLanguageChanged: (code) => ref
                      .read(selectedLanguageProvider.notifier)
                      .state = code,
                  onCountryChanged: (code) => ref
                      .read(selectedCountryProvider.notifier)
                      .state = code,
                  onCategoryChanged: (id) => ref
                      .read(selectedCategoryProvider.notifier)
                      .state = id,
                  onClearAll: () {
                    ref.read(selectedLanguageProvider.notifier).state = null;
                    ref.read(selectedCountryProvider.notifier).state = null;
                    ref.read(selectedCategoryProvider.notifier).state = null;
                  },
                ),

                const SizedBox(height: 6),

                // Recently watched rail
                if (showRecents)
                  RecentsRail(
                    channels: recentChannels,
                    onSelect: (channel) => _openPlayer(catalog, channel),
                    onClear: () => ref.read(recentsProvider.notifier).clear(),
                  ),

                // Channel results list/grid
                Expanded(
                  child: filteredChannels.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.tv_off_rounded,
                                size: 44,
                                color: Colors.white38,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'No channels match your filters',
                                style: TextStyle(fontWeight: FontWeight.w600),
                              ),
                              const SizedBox(height: 10),
                              TextButton(
                                onPressed: () {
                                  _searchController.clear();
                                  ref.read(searchQueryProvider.notifier).state =
                                      '';
                                  ref
                                      .read(selectedLanguageProvider.notifier)
                                      .state = null;
                                  ref
                                      .read(selectedCountryProvider.notifier)
                                      .state = null;
                                  ref
                                      .read(selectedCategoryProvider.notifier)
                                      .state = null;
                                },
                                child: const Text('Clear all filters'),
                              ),
                            ],
                          ),
                        )
                      : _isGridView
                          ? _buildGrid(
                              catalog,
                              filteredChannels,
                              favoriteIds,
                            )
                          : _buildList(
                              catalog,
                              filteredChannels,
                              favoriteIds,
                            ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildList(
    CatalogData catalog,
    List<Channel> channels,
    List<String> favoriteIds,
  ) {
    final favoriteSet = favoriteIds.toSet();
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
      itemCount: channels.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final channel = channels[index];
        final streams = catalog.streamsFor(channel.id);
        final primaryCategory = channel.categories.isNotEmpty
            ? catalog.categoryFor(channel.categories.first)?.name
            : null;

        return ChannelTile(
          channel: channel,
          streamCount: streams.length,
          isFavorite: favoriteSet.contains(channel.id),
          country: catalog.countryFor(channel.country),
          primaryCategoryName: primaryCategory,
          onTap: () => _openPlayer(catalog, channel),
          onToggleFavorite: () =>
              ref.read(favoritesProvider.notifier).toggle(channel.id),
        );
      },
    );
  }

  Widget _buildGrid(
    CatalogData catalog,
    List<Channel> channels,
    List<String> favoriteIds,
  ) {
    final favoriteSet = favoriteIds.toSet();
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = (constraints.maxWidth / 185).floor().clamp(2, 6);
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.08,
          ),
          itemCount: channels.length,
          itemBuilder: (context, index) {
            final channel = channels[index];
            final streams = catalog.streamsFor(channel.id);
            final primaryCategory = channel.categories.isNotEmpty
                ? catalog.categoryFor(channel.categories.first)?.name
                : null;

            return ChannelGridCard(
              channel: channel,
              streamCount: streams.length,
              isFavorite: favoriteSet.contains(channel.id),
              country: catalog.countryFor(channel.country),
              primaryCategoryName: primaryCategory,
              onTap: () => _openPlayer(catalog, channel),
              onToggleFavorite: () =>
                  ref.read(favoritesProvider.notifier).toggle(channel.id),
            );
          },
        );
      },
    );
  }
}
