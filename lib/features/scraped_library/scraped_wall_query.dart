import 'dart:convert';

import 'package:drift/drift.dart';

import 'scraped_library_models.dart';
import 'scraped_library_store.dart';

enum ScrapedWallSort {
  added('添加时间'),
  year('年份'),
  rating('评分'),
  title('标题');

  const ScrapedWallSort(this.label);
  final String label;
}

class ScrapedWallQuery {
  static const pageSize = 54;

  const ScrapedWallQuery({
    this.libraryId,
    this.term = '',
    this.kind,
    this.sort = ScrapedWallSort.added,
  });

  final String? libraryId;
  final String term;
  final ScrapedKind? kind;
  final ScrapedWallSort sort;
}

typedef ScrapedWallPage = ({List<ScrapedWork> works, bool hasMore});

extension ScrapedWallStore on ScrapedLibraryStore {
  Future<ScrapedWallPage> wallPage(
    ScrapedWallQuery query, {
    required int offset,
    int limit = ScrapedWallQuery.pageSize,
  }) async {
    RangeError.checkNotNegative(offset, 'offset');
    if (limit < 1) throw ArgumentError.value(limit, 'limit');
    final term = query.term.trim();
    final conditions = [
      if (query.libraryId != null) 'library_id = ?',
      if (query.kind != null) "json_extract(payload,'\$.kind') = ?",
      // Drift 注册的 contains 使用 Dart 的大小写规则，且不会把 %、_ 当通配符。
      if (term.isNotEmpty)
        "moor_contains(json_extract(payload,'\$.title') || ' ' || "
            "coalesce(json_extract(payload,'\$.originalTitle'), ''), ?)",
    ];
    final order = switch (query.sort) {
      ScrapedWallSort.added => "json_extract(payload,'\$.addedAt') DESC",
      ScrapedWallSort.year =>
        "coalesce(json_extract(payload,'\$.year'),0) DESC",
      ScrapedWallSort.rating =>
        "coalesce(json_extract(payload,'\$.rating'),0) DESC",
      ScrapedWallSort.title => "json_extract(payload,'\$.title') ASC",
    };
    final where = conditions.isEmpty ? '' : 'WHERE ${conditions.join(' AND ')}';
    final rows = await db
        .customSelect(
          'SELECT payload FROM scraped_works $where ORDER BY $order, id LIMIT ? OFFSET ?',
          variables: [
            if (query.libraryId case final id?) Variable(id),
            if (query.kind case final kind?) Variable(kind.name),
            if (term.isNotEmpty) Variable(term),
            Variable(limit + 1),
            Variable(offset),
          ],
        )
        .get();
    return (
      works: [
        for (final row in rows.take(limit))
          ScrapedWork.fromJson(jsonDecode(row.read<String>('payload')) as Json),
      ],
      hasMore: rows.length > limit,
    );
  }
}
