import '../../data/models.dart';

class SearchOptions {
  const SearchOptions({
    this.order = SearchOrder.newest,
    this.match = SearchMatch.tag,
    this.type = SearchType.all,
    this.rating = ContentRating.safe,
  });

  final SearchOrder order;
  final SearchMatch match;
  final SearchType type;
  final ContentRating rating;

  SearchOptions copyWith({
    SearchOrder? order,
    SearchMatch? match,
    SearchType? type,
    ContentRating? rating,
  }) => SearchOptions(
    order: order ?? this.order,
    match: match ?? this.match,
    type: type ?? this.type,
    rating: rating ?? this.rating,
  );

  bool sameAs(SearchOptions other) =>
      order == other.order &&
      match == other.match &&
      type == other.type &&
      rating == other.rating;

  @override
  bool operator ==(Object other) => other is SearchOptions && sameAs(other);

  @override
  int get hashCode => Object.hash(order, match, type, rating);

  String get summary =>
      '${match.label} · ${order.label} · ${type.label} · ${rating.label}';
}
