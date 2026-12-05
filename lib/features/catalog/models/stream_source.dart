class StreamSource {
  const StreamSource({
    required this.channel,
    required this.url,
    this.feed,
    this.httpReferrer,
    this.userAgent,
    this.timeshift,
  });

  final String channel;
  final String? feed;
  final String url;
  final String? httpReferrer;
  final String? userAgent;
  final String? timeshift;

  factory StreamSource.fromJson(Map<String, dynamic> json) {
    String? cleanString(dynamic value) {
      final str = value?.toString().trim();
      return (str != null && str.isNotEmpty) ? str : null;
    }

    return StreamSource(
      channel: json['channel']?.toString().trim() ?? '',
      feed: cleanString(json['feed']),
      url: json['url']?.toString().trim() ?? '',
      httpReferrer: cleanString(json['http_referrer']),
      userAgent: cleanString(json['user_agent']),
      timeshift: cleanString(json['timeshift']),
    );
  }

  /// HTTP headers to pass to `media_kit`'s `Media(url, httpHeaders: ...)`.
  Map<String, String>? get httpHeaders {
    final headers = <String, String>{};
    if (userAgent != null && userAgent!.isNotEmpty) {
      headers['User-Agent'] = userAgent!;
    }
    if (httpReferrer != null && httpReferrer!.isNotEmpty) {
      headers['Referer'] = httpReferrer!;
    }
    return headers.isEmpty ? null : headers;
  }

  bool get hasValidScheme {
    final lower = url.toLowerCase();
    return lower.startsWith('http://') || lower.startsWith('https://');
  }

  String get hostLabel {
    final uri = Uri.tryParse(url);
    if (uri != null && uri.host.isNotEmpty) {
      return uri.host;
    }
    return url;
  }

  String displayLabel(int index) {
    final parts = <String>[];
    if (feed != null && feed!.isNotEmpty) {
      parts.add(feed!);
    } else {
      parts.add('Feed ${index + 1}');
    }
    if (timeshift != null && timeshift!.isNotEmpty) {
      parts.add('Timeshift $timeshift');
    }
    return parts.join(' • ');
  }
}
