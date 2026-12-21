import 'models.dart';

class CuratedCategory {
  const CuratedCategory(this.id, this.title, this.subtitle);

  final String id;
  final String title;
  final String subtitle;
}

const curatedCategories = <CuratedCategory>[
  CuratedCategory('quality', '口碑精选', '用收藏数门槛，快速找到经得起时间检验的作品'),
  CuratedCategory('style', '画风与技法', '厚涂、水彩、赛璐璐、像素画，总有一种表达方式'),
  CuratedCategory('light', '光影与氛围', '逆光、星空、透明感，让画面先声夺人'),
  CuratedCategory('theme', '场景与题材', '风景、少女、奇幻、日常，从喜欢的母题出发'),
  CuratedCategory('ip', '热门作品与角色', '同人创作最活跃的作品与角色标签'),
];

/// 编辑精选标签。它们都是 pixiv 上真实可用的搜索标签。
///
/// 精选标签先出现在标签补全里，即使网络较慢也能立即使用。
const curatedTags = <TagSuggestion>[
  // 口碑精选
  TagSuggestion(
    tag: '1000users入り',
    label: '1,000+ 收藏',
    note: '入门口碑线，有稳定人气的作品',
    category: 'quality',
    curated: true,
  ),
  TagSuggestion(
    tag: '5000users入り',
    label: '5,000+ 收藏',
    note: '口碑进阶，完成度普遍更高',
    category: 'quality',
    curated: true,
  ),
  TagSuggestion(
    tag: '10000users入り',
    label: '10,000+ 收藏',
    note: '人气精选，兼顾质量与传播度',
    category: 'quality',
    curated: true,
  ),
  TagSuggestion(
    tag: '50000users入り',
    label: '50,000+ 收藏',
    note: '殿堂级人气，适合集中补课',
    category: 'quality',
    curated: true,
  ),
  TagSuggestion(
    tag: '100000users入り',
    label: '100,000+ 收藏',
    note: '现象级作品，最严格的收藏筛选',
    category: 'quality',
    curated: true,
  ),

  // 画风与技法
  TagSuggestion(
    tag: '厚塗り',
    label: '厚涂',
    note: '体积感强、笔触凝练的厚涂画风',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '水彩',
    label: '水彩',
    note: '通透晕染与纸面质感',
    category: 'style',
    curated: true,
    translation: '水彩',
  ),
  TagSuggestion(
    tag: 'アニメ塗り',
    label: '赛璐璐',
    note: '干净的动画式平涂与清晰阴影',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '透明水彩',
    label: '透明水彩',
    note: '轻盈、清透的水彩层次',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ドット絵',
    label: '像素画',
    note: '像素颗粒与复古游戏感',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: 'モノクロ',
    label: '黑白',
    note: '单色构图，突出线条与光比',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '線画',
    label: '线稿',
    note: '以线条表现造型和结构',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '背景',
    label: '背景',
    note: '重视环境叙事与场景塑造',
    category: 'style',
    curated: true,
    translation: '背景',
  ),
  TagSuggestion(
    tag: '横構図',
    label: '横构图',
    note: '宽幅取景，适合作为壁纸',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '縦構図',
    label: '竖构图',
    note: '纵向视点，强调纵深与人物',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: 'メイキング',
    label: '创作过程',
    note: '从草稿到成图的技法拆解',
    category: 'style',
    curated: true,
  ),
  TagSuggestion(
    tag: '和風',
    label: '和风',
    note: '传统日式纹样、服饰与意境',
    category: 'style',
    curated: true,
  ),

  // 光影与氛围
  TagSuggestion(
    tag: '光と影',
    label: '光影',
    note: '明暗对比与光线氛围',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '逆光',
    label: '逆光',
    note: '轮廓光与空气透视',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '夕暮れ',
    label: '黄昏',
    note: '暖色天光与傍晚情绪',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '星空',
    label: '星空',
    note: '银河、夜空与童话氛围',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '幻想的',
    label: '幻想',
    note: '超现实场景与梦境感',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '透明感',
    label: '透明感',
    note: '清透色彩与空气感',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ノスタルジック',
    label: '怀旧',
    note: '旧时光氛围与柔和色调',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: 'サイバーパンク',
    label: '赛博朋克',
    note: '霓虹、都市与未来科技',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '耽美',
    label: '唯美',
    note: '精致华丽、富于情绪的画面',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '癒し',
    label: '治愈',
    note: '柔和、放松的日常氛围',
    category: 'light',
    curated: true,
  ),
  TagSuggestion(
    tag: '中華風',
    label: '中华风',
    note: '中式服饰、建筑与纹样',
    category: 'light',
    curated: true,
  ),

  // 场景与题材
  TagSuggestion(
    tag: 'オリジナル',
    label: '原创',
    note: '原创角色与个人世界观',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '風景',
    label: '风景',
    note: '自然景色与广阔空间',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '女の子',
    label: '少女',
    note: '女性角色与人物魅力',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ファンタジー',
    label: '奇幻',
    note: '魔法、异世界与传说',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '猫',
    label: '猫',
    note: '猫咪与柔软日常',
    category: 'theme',
    curated: true,
    translation: '猫',
  ),
  TagSuggestion(
    tag: '花',
    label: '花',
    note: '花卉、花海与植物意象',
    category: 'theme',
    curated: true,
    translation: '花',
  ),
  TagSuggestion(
    tag: '空',
    label: '天空',
    note: '云层、蓝天与辽阔感',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '海',
    label: '海',
    note: '海岸、浪花与夏日气息',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '桜',
    label: '樱花',
    note: '春日、花瓣与瞬间之美',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '夏',
    label: '夏天',
    note: '盛夏、蝉鸣与青春感',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '冬',
    label: '冬天',
    note: '雪景、寒意与暖意对照',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '魔法少女',
    label: '魔法少女',
    note: '变身、魔法与少女心',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ロボット',
    label: '机甲',
    note: '机械结构与未来工业感',
    category: 'theme',
    curated: true,
  ),
  TagSuggestion(
    tag: '食べ物',
    label: '美食',
    note: '诱人的食物与温暖餐桌',
    category: 'theme',
    curated: true,
  ),

  // 热门作品与角色
  TagSuggestion(
    tag: '初音ミク',
    label: '初音未来',
    note: 'VOCALOID 标志性角色',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '東方Project',
    label: '东方 Project',
    note: '幻想乡与同人创作宝库',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ブルーアーカイブ',
    label: '蔚蓝档案',
    note: '青春日常与少女群像',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '原神',
    label: '原神',
    note: '提瓦特大陆的角色与风景',
    category: 'ip',
    curated: true,
    translation: '原神',
  ),
  TagSuggestion(
    tag: '崩壊：スターレイル',
    label: '崩坏：星穹铁道',
    note: '星际旅途与角色群像',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'アークナイツ',
    label: '明日方舟',
    note: '冷静克制的科幻战术美学',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'Fate/GrandOrder',
    label: 'FGO',
    note: '英灵群像与宏大叙事',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ウマ娘',
    label: '赛马娘',
    note: '奔跑、羁绊与青春热血',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ゼルダの伝説',
    label: '塞尔达传说',
    note: '海拉鲁的冒险与传说',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '葬送のフリーレン',
    label: '葬送的芙莉莲',
    note: '温柔克制的奇幻旅程',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '薬屋のひとりごと',
    label: '药屋少女的呢喃',
    note: '宫廷谜案与东方美学',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '鬼滅の刃',
    label: '鬼灭之刃',
    note: '大正剑戟与鲜明角色',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: '呪術廻戦',
    label: '咒术回战',
    note: '现代咒术与高燃战斗',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'エヴァンゲリオン',
    label: 'EVA',
    note: '机甲、少年与哲思',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ラブライブ！',
    label: 'Love Live!',
    note: '校园偶像与闪亮舞台',
    category: 'ip',
    curated: true,
  ),
  TagSuggestion(
    tag: 'ポケットモンスター',
    label: '宝可梦',
    note: '经典伙伴与冒险',
    category: 'ip',
    curated: true,
  ),
];

List<TagSuggestion> tagsInCategory(String category) => curatedTags
    .where((tag) => tag.category == category)
    .toList(growable: false);

CuratedCategory categoryById(String? id) => curatedCategories.firstWhere(
  (category) => category.id == id,
  orElse: () => curatedCategories.first,
);

/// 当前光标前正在输入的标签片段，支持用空格分隔多个标签。
String activeTagToken(String input) {
  final trimmedEnd = input.trimRight();
  if (trimmedEnd.isEmpty) return '';
  final lastSpace = trimmedEnd.lastIndexOf(RegExp(r'\s'));
  return trimmedEnd.substring(lastSpace + 1);
}

/// 用候选标签替换当前正在输入的片段，保留之前的标签。
String applyTagSuggestion(String input, String tag) {
  final trimmedEnd = input.trimRight();
  if (trimmedEnd.isEmpty) return tag;
  final lastSpace = trimmedEnd.lastIndexOf(RegExp(r'\s'));
  if (lastSpace < 0) return tag;
  return '${trimmedEnd.substring(0, lastSpace + 1)}$tag';
}

/// 本地即时补全。前缀命中排在包含命中之前，结果顺序稳定。
List<TagSuggestion> localTagSuggestions(String input, {int limit = 8}) {
  final token = activeTagToken(input).trim().toLowerCase();
  if (token.isEmpty) return const [];
  final prefix = <TagSuggestion>[];
  final contains = <TagSuggestion>[];
  for (final item in curatedTags) {
    final tag = item.tag.toLowerCase();
    final label = (item.label ?? '').toLowerCase();
    if (tag.startsWith(token) || label.startsWith(token)) {
      prefix.add(item);
    } else if (tag.contains(token)) {
      contains.add(item);
    }
  }
  return [...prefix, ...contains].take(limit).toList(growable: false);
}

/// 合并本地和在线候选，内置标签排在前面，同标签只保留一次。
List<TagSuggestion> mergeTagSuggestions(
  List<TagSuggestion> local,
  List<TagSuggestion> remote, {
  int limit = 10,
}) {
  final byTag = <String, TagSuggestion>{};
  final order = <String>[];
  void add(TagSuggestion suggestion) {
    final existing = byTag[suggestion.tag];
    if (existing == null) {
      order.add(suggestion.tag);
      byTag[suggestion.tag] = suggestion;
    } else {
      byTag[suggestion.tag] = existing.merge(suggestion);
    }
  }

  for (final suggestion in local) {
    add(suggestion);
  }
  for (final suggestion in remote) {
    add(suggestion);
  }
  return order.take(limit).map((tag) => byTag[tag]!).toList(growable: false);
}
