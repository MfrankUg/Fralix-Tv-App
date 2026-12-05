# Fralix-Tv-App

An offline-first Flutter IPTV live-streaming app powered by the public [`iptv-org`](https://iptv-org.github.io/api/) JSON API and [`media_kit`](https://pub.dev/packages/media_kit).

## Features
- **Offline-First Catalog:** Fetches and caches `channels.json`, `streams.json`, `categories.json`, `countries.json`, `blocklist.json`, `feeds.json`, and `languages.json` locally for instant repeat launches and offline browsing/favorites.
- **Fast Search & Filtering:** Search by channel, country, or language, with English channels sorted first and horizontal filter chips for Language, Country, and Category.
- **Resilient Live Playback (`media_kit`):** Supports custom `User-Agent` / `Referer` HTTP headers, 15-second connection/buffering timeout, automatic fallback across multiple stream feeds, session-based stream health prioritization, and a manual **Switch Feed** sheet.
- **Favorites & Recents:** Persisted bookmarks tab and a Recently Watched rail at the top of the home screen.

## Getting Started

```bash
flutter pub get
flutter run
```

## Building a Release APK

```bash
flutter build apk --release
```

The release APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.
