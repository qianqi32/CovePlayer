import 'package:xml/xml.dart';

import 'scraped_library_models.dart';

class ScrapedNfoParser {
  static Json parse(String text) {
    try {
      final root = XmlDocument.parse(text).rootElement;
      String? field(String key) {
        final value = root.getElement(key)?.innerText.trim();
        return value == null || value.isEmpty ? null : value;
      }

      String? unique(String type) => root
          .findElements('uniqueid')
          .where((node) => node.getAttribute('type')?.toLowerCase() == type)
          .firstOrNull
          ?.innerText
          .trim();
      final rating = double.tryParse(field('rating') ?? '');
      return {
        'tag': root.name.local,
        'title': ?field('title'),
        'originalTitle': ?field('originaltitle'),
        'year': ?int.tryParse(field('year') ?? ''),
        'overview': ?field('plot'),
        if (rating != null && rating.isFinite) 'rating': rating,
        'genres': [
          for (final g in root.findElements('genre'))
            if (g.innerText.trim().isNotEmpty) g.innerText.trim(),
        ],
        'tmdbId': ?int.tryParse(field('tmdbid') ?? unique('tmdb') ?? ''),
        'imdbId': ?(field('imdbid') ?? unique('imdb')),
        'season': ?int.tryParse(field('season') ?? ''),
        'episode': ?int.tryParse(field('episode') ?? ''),
      };
    } on XmlException {
      return {};
    }
  }
}
