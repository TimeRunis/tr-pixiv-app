import 'package:material_ui/material_ui.dart';

import '../../../data/models.dart';

/// 与封面使用同一个卡片实例，避免同一画师的多张卡片共用 Hero 标签。
class ArtworkHero extends StatelessWidget {
  const ArtworkHero.title(this.artwork, {super.key, required this.child})
    : _part = 'title';
  const ArtworkHero.avatar(this.artwork, {super.key, required this.child})
    : _part = 'avatar';
  const ArtworkHero.name(this.artwork, {super.key, required this.child})
    : _part = 'name';

  final Artwork artwork;
  final String _part;
  final Widget child;

  @override
  Widget build(BuildContext context) => Hero(
    tag: (artwork, _part),
    child: DefaultTextStyle(
      style: DefaultTextStyle.of(context).style,
      child: child,
    ),
  );
}
