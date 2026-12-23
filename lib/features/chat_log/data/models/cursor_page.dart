/// Một trang, mới nhất trước. Lấy trang cũ hơn bằng `before` = ID cuối cùng.
class CursorPage<T> {
  const CursorPage({required this.items, required this.hasMore});

  static CursorPage<T> fromJson<T>(
    Object? json,
    T Function(Map<String, dynamic> json) parseItem,
  ) {
    if (json case {
      'items': final List<Object?> items,
      'hasMore': final bool hasMore,
    }) {
      return CursorPage(
        items: List.unmodifiable(
          items.map((item) {
            if (item is! Map<String, dynamic>) {
              throw const FormatException('Danh sách trả về không hợp lệ.');
            }
            return parseItem(item);
          }),
        ),
        hasMore: hasMore,
      );
    }
    throw const FormatException('Danh sách trả về không hợp lệ.');
  }

  final List<T> items;
  final bool hasMore;
}
