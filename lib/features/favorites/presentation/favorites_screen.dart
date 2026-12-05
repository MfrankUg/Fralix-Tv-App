import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../catalog/presentation/widgets/channel_tile.dart';
import '../../catalog/providers/catalog_providers.dart';
import '../../player/presentation/player_screen.dart';
import '../providers/favorites_providers.dart';

class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogAsync = ref.watch(catalogProvider);
    final favoriteChannels = ref.watch(favoriteChannelsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          favoriteChannels.isEmpty
              ? 'Favorites'
              : 'Favorites (${favoriteChannels.length})',
        ),
      ),
      body: catalogAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'Sync the catalog once to view your saved favorites.\n$error',
              textAlign: TextAlign.center,
            ),
          ),
        ),
        data: (catalog) {
          if (favoriteChannels.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.favorite_border_rounded,
                      size: 56,
                      color: Colors.white.withValues(alpha: 0.25),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'No favorite channels yet',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Tap the heart icon on any channel to bookmark it for instant offline access.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
            itemCount: favoriteChannels.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (context, index) {
              final channel = favoriteChannels[index];
              final streams = catalog.streamsFor(channel.id);
              final primaryCategory = channel.categories.isNotEmpty
                  ? catalog.categoryFor(channel.categories.first)?.name
                  : null;

              return ChannelTile(
                channel: channel,
                streamCount: streams.length,
                isFavorite: true,
                country: catalog.countryFor(channel.country),
                primaryCategoryName: primaryCategory,
                onTap: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PlayerScreen(
                        channel: channel,
                        streams: streams,
                      ),
                    ),
                  );
                },
                onToggleFavorite: () =>
                    ref.read(favoritesProvider.notifier).remove(channel.id),
              );
            },
          );
        },
      ),
    );
  }
}
