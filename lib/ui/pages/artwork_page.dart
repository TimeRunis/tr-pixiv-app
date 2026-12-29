import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart'
    show compute, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:tr_flutter_ui/tr_flutter_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../app.dart';
import '../../core/controllers/artwork_viewer_controller.dart';
import '../../core/utils/pixiv_link.dart';
import '../../data/artwork_image_exporter.dart';
import '../../data/models.dart';
import '../../data/pixiv_client.dart';
import '../../data/ugoira_codec.dart';
import '../components/business/artwork_hero.dart';
import '../components/business/artwork_info_panel.dart';
import '../components/business/artwork_viewer_stage.dart';
import '../components/business/author_row.dart';
import '../components/business/page_preview_strip.dart';
import '../components/common/viewer_message.dart';
import '../sheets/login_sheet.dart';
import '../sheets/ugoira_export_sheet.dart';
import '../shell/window_chrome.dart';
import 'search_page.dart';

class ArtworkPage extends StatefulWidget {
  const ArtworkPage({super.key, required this.artworkId, this.preview});

  final String artworkId;
  final Artwork? preview;

  @override
  State<ArtworkPage> createState() => _ArtworkPageState();
}

class _ArtworkPageState extends State<ArtworkPage> {
  /// 查看器交互状态（翻页/手势/全屏/播放）由控制器持有；页面只保留
  /// 数据加载与业务动作。
  late final ArtworkViewerController _viewer = ArtworkViewerController(
    animationDuration: () => context.feedbackTime,
  );

  ArtworkDetail? _detail;
  List<ArtworkPageImage> _pages = const [];
  Set<int> _cachedOriginalPageIndexes = <int>{};
  Set<int> _cachedRegularPageIndexes = <int>{};
  UgoiraMeta? _meta;
  UgoiraPackage? _ugoira;

  bool _started = false;
  bool _loading = true;
  String? _error;
  bool _mediaLoading = false;
  String? _mediaError;

  bool _ugoiraLoading = false;
  String? _ugoiraError;
  double? _downloadProgress;
  bool _ugoiraFromCache = false;
  bool _ugoiraComplete = false;
  bool _imageBusy = false;
  bool _originalQuality = true;
  final _viewerKey = GlobalKey();

  bool _isBookmarked = false;
  bool _isLiked = false;
  bool _bookmarkBusy = false;
  bool _likeBusy = false;
  UserProfile? _authorProfile;
  bool _authorProfileLoading = false;
  bool _authorFollowBusy = false;
  String? _authorProfileError;
  String? _bookmarkId;
  int _bookmarkCount = 0;
  int _likeCount = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _load();
  }

  @override
  void dispose() {
    _viewer.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    _viewer.resetForLoad();
    final controller = AppScope.read(context);
    if (mounted) {
      setState(() {
        _loading = true;
        _error = null;
        _mediaError = null;
        _detail = null;
        _isBookmarked = false;
        _isLiked = false;
        _authorProfile = null;
        _authorProfileLoading = false;
        _authorFollowBusy = false;
        _authorProfileError = null;
        _bookmarkId = null;
        _bookmarkCount = 0;
        _likeCount = 0;
        _pages = const [];
        _cachedOriginalPageIndexes = <int>{};
        _cachedRegularPageIndexes = <int>{};
        _meta = null;
        _ugoira = null;
        _ugoiraLoading = false;
        _ugoiraError = null;
        _downloadProgress = null;
        _ugoiraFromCache = false;
        _ugoiraComplete = false;
        _imageBusy = false;
        _originalQuality = controller.defaultOriginalImage;
      });
    }
    try {
      final detail = await controller.api.fetchArtwork(widget.artworkId);
      if (!mounted) return;
      setState(() {
        _detail = detail;
        _isBookmarked = detail.isBookmarked;
        _isLiked = detail.isLiked;
        _bookmarkId = detail.bookmarkId;
        _bookmarkCount = detail.artwork.bookmarkCount;
        _likeCount = detail.artwork.likeCount;
        _loading = false;
      });
      unawaited(controller.addRecent(detail.artwork));
      if (detail.artwork.authorId.isNotEmpty) {
        unawaited(_loadAuthorProfile(detail.artwork.authorId));
      }
      await _loadMedia(detail);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = errorMessage(error);
      });
    }
  }

  Future<void> _loadMedia(ArtworkDetail detail) async {
    if (_mediaLoading) return;
    setState(() {
      _mediaLoading = true;
      _mediaError = null;
      _ugoiraError = null;
    });
    final api = AppScope.read(context).api;
    try {
      final futures = <Future<Object>>[
        api.fetchPages(detail.artwork.id),
        if (detail.artwork.isUgoira) api.fetchUgoiraMeta(detail.artwork.id),
      ];
      final results = await Future.wait<Object>(futures);
      if (!mounted) return;
      final pages = results[0] as List<ArtworkPageImage>;
      final meta = detail.artwork.isUgoira ? results[1] as UgoiraMeta : null;
      final cachedOriginalPageIndexes = <int>{};
      final cachedRegularPageIndexes = <int>{};
      final imageService = AppScope.read(context).imageService;
      if (AppScope.read(context).cache.enabled) {
        await Future.wait(
          pages.asMap().entries.map((entry) async {
            final page = entry.value;
            final original = page.original.trim();
            final regular = page.regular.trim();
            if (regular.isNotEmpty &&
                await imageService.hasCachedImage(regular)) {
              cachedRegularPageIndexes.add(entry.key);
            }
            if (!page.hasOriginal || original == regular) return;
            if (await imageService.hasCachedImage(original)) {
              cachedOriginalPageIndexes.add(entry.key);
            }
          }),
        );
      }
      if (!mounted) return;
      setState(() {
        _pages = pages;
        _cachedOriginalPageIndexes = cachedOriginalPageIndexes;
        _cachedRegularPageIndexes = cachedRegularPageIndexes;
        _meta = meta;
        _mediaLoading = false;
      });
      _viewer.setPages(pages.length);
      if (meta != null) unawaited(_loadUgoira(meta));
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _mediaLoading = false;
        _mediaError = errorMessage(error);
      });
    }
  }

  Future<void> _loadUgoira(UgoiraMeta meta) async {
    if (_ugoiraLoading) return;
    _viewer.resetPlayback();
    setState(() {
      _ugoiraLoading = true;
      _ugoiraError = null;
      _downloadProgress = 0;
      _ugoira = null;
      _ugoiraFromCache = false;
      _ugoiraComplete = false;
    });
    try {
      final controller = AppScope.read(context);
      final api = controller.api;
      final cache = controller.cache;
      var zipBytes = await cache.readUgoira(widget.artworkId, meta);
      var fromCache = zipBytes != null;
      final decoder = UgoiraStreamDecoder(
        artworkId: widget.artworkId,
        frames: meta.frames,
      );
      var playbackStarted = false;

      void publishStreamFrames() {
        if (!mounted || decoder.loadedFrameCount == 0) return;
        final partial = UgoiraPackage(
          artworkId: widget.artworkId,
          frames: decoder.frames,
          width: decoder.width,
          height: decoder.height,
        );
        final shouldPlay = !MediaQuery.disableAnimationsOf(context);
        setState(() => _ugoira = partial);
        _viewer.publishUgoira(
          partial,
          autoPlay: shouldPlay,
          reset: !playbackStarted,
        );
        playbackStarted = true;
      }

      void feedChunk(Uint8List chunk) {
        if (decoder.needsFallback) return;
        final before = decoder.loadedFrameCount;
        decoder.addChunk(chunk);
        if (decoder.loadedFrameCount > before) publishStreamFrames();
      }

      if (zipBytes != null) {
        // 本地缓存也分块喂给流式解析器，避免再等待后台 isolate 解码整包。
        for (var start = 0; start < zipBytes.length; start += 64 * 1024) {
          final end = start + 64 * 1024 < zipBytes.length
              ? start + 64 * 1024
              : zipBytes.length;
          feedChunk(Uint8List.sublistView(zipBytes, start, end));
        }
      } else {
        zipBytes = await api.downloadBytes(
          meta.zipUrl,
          maxBytes: 128 * 1024 * 1024,
          onProgress: (received, total) {
            if (!mounted) return;
            if (total != null && total > 0) {
              final progress = (received / total).clamp(0.0, 1.0);
              if (progress != _downloadProgress) {
                setState(() => _downloadProgress = progress);
              }
            }
          },
          onChunk: (chunk, received, total) {
            if (!mounted) return;
            feedChunk(chunk);
          },
        );
        await cache.writeUgoira(widget.artworkId, meta, zipBytes);
        fromCache = false;
      }
      UgoiraPackage package;
      if (decoder.isComplete) {
        package = decoder.toPackage();
      } else {
        // 少见结构（数据描述符、ZIP64 等）或帧缺失时由完整解码器校验。
        package = await compute(
          decodeUgoiraArchive,
          UgoiraArchiveRequest(
            artworkId: widget.artworkId,
            zipBytes: zipBytes,
            frames: meta.frames,
          ),
        );
      }
      if (!mounted) return;
      final shouldPlay = !MediaQuery.disableAnimationsOf(context);
      setState(() {
        _ugoira = package;
        _ugoiraLoading = false;
        _downloadProgress = null;
        _ugoiraFromCache = fromCache;
        _ugoiraComplete = true;
      });
      _viewer.publishUgoira(
        package,
        autoPlay: shouldPlay,
        reset: !playbackStarted,
      );
    } catch (error) {
      if (!mounted) return;
      _viewer.resetPlayback();
      setState(() {
        _ugoiraLoading = false;
        _downloadProgress = null;
        _ugoiraComplete = false;
        _ugoira = null;
        _ugoiraError = error is UgoiraFormatException
            ? error.message
            : errorMessage(error);
      });
    }
  }

  Future<({String url, Uint8List bytes})> _loadBestCurrentImage() async {
    final pageIndex = _viewer.pageIndex;
    if (_pages.isEmpty || pageIndex < 0 || pageIndex >= _pages.length) {
      throw Exception('当前没有可用的图片页面。');
    }
    final page = _pages[pageIndex];
    final urls = <String>{
      page.original.trim(),
      page.regular.trim(),
    }.where((url) => url.isNotEmpty);
    Object? lastError;
    for (final url in urls) {
      try {
        return (
          url: url,
          bytes: await AppScope.read(context).imageService.load(url),
        );
      } catch (error) {
        lastError = error;
      }
    }
    if (lastError != null) throw lastError;
    throw Exception('当前没有可用的图片地址。');
  }

  String _currentImageFileName(String extension) {
    final title = _detail?.artwork.displayTitle ?? 'pixiv';
    final base = safeArtworkFileName(title, widget.artworkId);
    return '${base}_p${_viewer.pageIndex + 1}.$extension';
  }

  Future<void> _copyCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      await AppScope.read(context).imageExporter.copy(
        source.bytes,
        fileName: _currentImageFileName(imageExtensionFromUrl(source.url)),
      );
      if (mounted) showTrToast(context, '图片已复制到剪贴板。');
    } catch (error) {
      if (mounted) showTrToast(context, '复制图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  Future<void> _saveCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      final extension = imageExtensionFromUrl(source.url);
      final path = await AppScope.read(context).imageExporter.save(
        source.bytes,
        fileName: _currentImageFileName(extension),
        extension: extension,
      );
      if (mounted && path != null) {
        showTrToast(context, '图片已保存：$path');
      }
    } catch (error) {
      if (mounted) showTrToast(context, '保存图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  Future<void> _shareCurrentImage() async {
    if (_imageBusy) return;
    setState(() => _imageBusy = true);
    try {
      final source = await _loadBestCurrentImage();
      if (!mounted) return;
      final fileName = _currentImageFileName(imageExtensionFromUrl(source.url));
      await AppScope.read(context).imageExporter.share(
        source.bytes,
        fileName: fileName,
        text: 'https://www.pixiv.net/artworks/${widget.artworkId}',
      );
    } catch (error) {
      if (mounted) showTrToast(context, '转发图片失败：${errorMessage(error)}');
    } finally {
      if (mounted) setState(() => _imageBusy = false);
    }
  }

  Future<void> _openExport() async {
    final detail = _detail;
    final package = _ugoira;
    if (!_ugoiraComplete || detail == null || package == null) return;
    final wasPlaying = _viewer.playing;
    _viewer.pauseForNavigation();
    await showUgoiraExportSheet(
      context,
      artwork: detail.artwork,
      package: package,
      exporter: AppScope.read(context).exporter,
    );
    if (mounted && wasPlaying) _viewer.resumeAfterNavigation();
  }

  Future<void> _openTagSearch(String tag) async {
    final wasPlaying = _viewer.playing;
    _viewer.pauseForNavigation();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (ctx) => Scaffold(
          appBar: TrAppBar.adaptive(
            ctx,
            '标签：$tag',
            leading: TrToolButton(
              LucideIcons.arrowLeft,
              '返回',
              () => Navigator.of(ctx).pop(),
            ),
          ),
          body: SafeArea(child: SearchPage(initialQuery: tag)),
        ),
      ),
    );
    if (mounted && wasPlaying) _viewer.resumeAfterNavigation();
  }

  Future<void> _loadAuthorProfile(String authorId) async {
    if (authorId.isEmpty) return;
    if (mounted) {
      setState(() {
        _authorProfileLoading = true;
        _authorProfileError = null;
      });
    }
    try {
      final profile = await AppScope.read(context).api
          .fetchUserProfile(authorId);
      if (!mounted || _detail?.artwork.authorId != authorId) return;
      setState(() {
        _authorProfile = profile;
        _authorProfileLoading = false;
        _authorProfileError = null;
      });
    } catch (error) {
      if (!mounted || _detail?.artwork.authorId != authorId) return;
      setState(() {
        _authorProfileLoading = false;
        _authorProfileError = errorMessage(error);
      });
    }
  }

  Future<void> _openPixiv() async {
    try {
      final ok = await launchUrl(
        Uri.parse('https://www.pixiv.net/artworks/${widget.artworkId}'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok && mounted) showTrToast(context, '无法打开系统浏览器。');
    } catch (_) {
      if (mounted) showTrToast(context, '无法打开系统浏览器。');
    }
  }

  Future<void> _toggleAuthorFollow(String authorId) async {
    if (_authorFollowBusy || authorId.isEmpty) return;
    final controller = AppScope.read(context);
    var profile = _authorProfile;
    if (profile == null) {
      await _loadAuthorProfile(authorId);
      profile = _authorProfile;
      if (!mounted) return;
      if (profile == null) {
        showTrToast(context, _authorProfileError ?? '暂时无法读取画师关注状态。');
        return;
      }
    }

    if (!controller.signedIn) {
      final loggedIn = await showPixivLoginDialog(context);
      if (!loggedIn || !mounted) return;
      await _loadAuthorProfile(authorId);
      if (mounted) showTrToast(context, '已登录 pixiv，请再点一次关注。');
      return;
    }

    if (profile.isBlocking) {
      showTrToast(context, '已屏蔽该画师，无法关注。');
      return;
    }
    if (profile.isFollowed) {
      final confirmed = await showTrConfirm(
        context,
        '取消关注 ${profile.displayName}？',
        '取消关注后，这位画师的新作将不再出现在你的关注页。',
        '取消关注',
      );
      if (!confirmed || !mounted) return;
    }

    setState(() => _authorFollowBusy = true);
    try {
      if (profile.isFollowed) {
        await controller.unfollowUser(authorId);
      } else {
        await controller.followUser(authorId);
      }
      if (!mounted) return;
      final isFollowed = !profile.isFollowed;
      setState(() {
        _authorProfile = profile!.copyWith(isFollowed: isFollowed);
      });
      showTrToast(
        context,
        isFollowed
            ? '已关注 ${profile.displayName}。'
            : '已取消关注 ${profile.displayName}。',
      );
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _authorFollowBusy = false);
    }
  }

  Future<bool> _ensureArtworkActionLogin() async {
    final controller = AppScope.read(context);
    if (controller.signedIn) return true;
    final loggedIn = await showPixivLoginDialog(context);
    if (!loggedIn || !mounted) return false;
    try {
      final detail = await controller.api.fetchArtwork(widget.artworkId);
      if (!mounted) return false;
      setState(() {
        _detail = detail;
        _isBookmarked = detail.isBookmarked;
        _isLiked = detail.isLiked;
        _bookmarkId = detail.bookmarkId;
        _bookmarkCount = detail.artwork.bookmarkCount;
        _likeCount = detail.artwork.likeCount;
      });
      return true;
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
      return false;
    }
  }

  Future<void> _toggleBookmark() async {
    if (_bookmarkBusy || !await _ensureArtworkActionLogin() || !mounted) return;
    final controller = AppScope.read(context);
    final wasBookmarked = _isBookmarked;
    setState(() => _bookmarkBusy = true);
    try {
      if (wasBookmarked && (_bookmarkId == null || _bookmarkId!.isEmpty)) {
        try {
          final refreshed = await controller.api.fetchArtwork(widget.artworkId);
          if (refreshed.bookmarkId != null && mounted) {
            setState(() => _bookmarkId = refreshed.bookmarkId);
          }
        } catch (_) {
          // 保留当前状态，让 API 继续尝试按作品 ID 取消收藏。
        }
      }
      await controller.api.setArtworkBookmark(
        widget.artworkId,
        bookmarked: !wasBookmarked,
        bookmarkId: _bookmarkId,
      );
      ArtworkDetail? refreshed;
      if (!wasBookmarked) {
        try {
          refreshed = await controller.api.fetchArtwork(widget.artworkId);
        } catch (_) {
          // 收藏请求已成功，重新读取收藏编号失败时仍确认当前状态。
        }
      }
      if (!mounted) return;
      setState(() {
        _isBookmarked = !wasBookmarked;
        _bookmarkId =
            refreshed?.bookmarkId ?? (wasBookmarked ? null : _bookmarkId);
        _bookmarkCount = (_bookmarkCount + (wasBookmarked ? -1 : 1)).clamp(
          0,
          0x7fffffff,
        );
      });
      showTrToast(context, wasBookmarked ? '已取消收藏。' : '已收藏作品。');
    } catch (error) {
      if (mounted) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _bookmarkBusy = false);
    }
  }

  Future<void> _toggleLike() async {
    if (_likeBusy || !await _ensureArtworkActionLogin() || !mounted) return;
    final wasLiked = _isLiked;
    setState(() => _likeBusy = true);
    try {
      await AppScope.read(context).api
          .setArtworkLike(widget.artworkId, liked: !wasLiked);
      if (!mounted) return;
      setState(() {
        _isLiked = !wasLiked;
        _likeCount = (_likeCount + (wasLiked ? -1 : 1)).clamp(0, 0x7fffffff);
      });
      showTrToast(context, wasLiked ? '已取消喜欢。' : '已点赞。');
    } catch (error) {
      var recovered = false;
      try {
        final refreshed = await AppScope.read(context).api
            .fetchArtwork(widget.artworkId);
        if (refreshed.isLiked != wasLiked && mounted) {
          setState(() {
            _isLiked = refreshed.isLiked;
            _likeCount = refreshed.artwork.likeCount;
          });
          showTrToast(context, refreshed.isLiked ? '已点赞。' : '已取消喜欢。');
          recovered = true;
        }
      } catch (_) {
        // 保留原操作错误提示。
      }
      if (mounted && !recovered) showTrToast(context, errorMessage(error));
    } finally {
      if (mounted) setState(() => _likeBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _viewer,
    builder: (context, _) {
      if (_viewer.fullScreen) {
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.escape):
                _viewer.exitFullScreen,
          },
          child: Focus(
            autofocus: true,
            child: Scaffold(
              key: const ValueKey('artwork-fullscreen'),
              backgroundColor: viewerBackground,
              body: SafeArea(child: _buildViewer(context)),
            ),
          ),
        );
      }
      final ui = context.ui;
      final detail = _detail;
      final title =
          detail?.artwork.displayTitle ??
          widget.preview?.displayTitle ??
          '作品详情';
      final isWindows = defaultTargetPlatform == TargetPlatform.windows;
      final page = Scaffold(
        backgroundColor: ui.canvas,
        appBar: isWindows
            ? null
            : TrAppBar.adaptive(
                context,
                title,
                leading: TrToolButton(
                  LucideIcons.arrowLeft,
                  '返回',
                  () => Navigator.of(context).pop(),
                ),
              ),
        body: _error != null && detail == null
            ? TrEmptyView(
                '无法打开这个作品',
                hint: _error,
                icon: LucideIcons.circleAlert,
                action: TrButton(
                  '重试',
                  icon: LucideIcons.refreshCw,
                  onPressed: _load,
                ),
              )
            : LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 1040;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildViewer(context)),
                        Container(
                          width: 390,
                          decoration: BoxDecoration(
                            color: ui.canvas,
                            border: Border(left: BorderSide(color: ui.line)),
                          ),
                          child: _buildInfoPanel(context, scrollable: true),
                        ),
                      ],
                    );
                  }
                  final viewerHeight = (constraints.maxWidth * 1.04).clamp(
                    330.0,
                    620.0,
                  );
                  return CustomScrollView(
                    key: const PageStorageKey('artwork-detail'),
                    slivers: [
                      SliverToBoxAdapter(
                        child: SizedBox(
                          height: viewerHeight,
                          child: _buildViewer(context),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: _buildInfoPanel(context, scrollable: false),
                      ),
                    ],
                  );
                },
              ),
      );
      if (!isWindows) return page;
      return AppWindowChrome(
        section: title,
        onBack: () => Navigator.of(context).pop(),
        child: page,
      );
    },
  );

  Widget _buildViewer(BuildContext context) => ColoredBox(
    key: _viewerKey,
    color: viewerBackground,
    child: Stack(
      fit: StackFit.expand,
      children: [
        ArtworkViewerStage(
          viewer: _viewer,
          detail: _detail,
          preview: widget.preview,
          pages: _pages,
          loading: _loading,
          mediaLoading: _mediaLoading,
          mediaError: _mediaError,
          originalQuality: _originalQuality,
          cachedOriginalPageIndexes: _cachedOriginalPageIndexes,
          cachedRegularPageIndexes: _cachedRegularPageIndexes,
          imageBusy: _imageBusy,
          onRetryMedia: () {
            final detail = _detail;
            if (detail != null) _loadMedia(detail);
          },
          onToggleQuality: () {
            setState(() => _originalQuality = !_originalQuality);
            _viewer.clearZoom();
          },
          onCopy: _copyCurrentImage,
          onSave: _saveCurrentImage,
          onShare: _shareCurrentImage,
          onContextMenu: (position) {
            if (_imageBusy ||
                _detail == null ||
                _detail!.artwork.isUgoira ||
                _pages.isEmpty ||
                _mediaError != null) {
              return;
            }
            _viewer.showImageContextMenu(position);
          },
          onToggleFullScreen: () =>
              _viewer.toggleFullScreen(ModalRoute.of(context)!),
          meta: _meta,
          ugoira: _ugoira,
          ugoiraLoading: _ugoiraLoading,
          ugoiraError: _ugoiraError,
          downloadProgress: _downloadProgress,
          onRetryUgoira: _meta == null ? null : () => _loadUgoira(_meta!),
          onExport: _ugoiraComplete ? _openExport : null,
        ),
      ],
    ),
  );

  Widget _buildInfoPanel(BuildContext context, {required bool scrollable}) {
    final ui = context.ui;
    final adaptive = context.trAdaptive;
    final detail = _detail;
    final preview = detail?.artwork ?? widget.preview;
    final Widget content = ArtworkInfoPanel(
      preview: preview,
      detail: detail,
      isLiked: _isLiked,
      likeCount: _likeCount,
      likeBusy: _likeBusy,
      isBookmarked: _isBookmarked,
      bookmarkCount: _bookmarkCount,
      bookmarkBusy: _bookmarkBusy,
      ugoira: _ugoira,
      ugoiraLoading: _ugoiraLoading,
      ugoiraComplete: _ugoiraComplete,
      ugoiraFromCache: _ugoiraFromCache,
      ugoiraTotalFrames: _meta?.frames.length,
      onToggleLike: _toggleLike,
      onToggleBookmark: _toggleBookmark,
      onOpenExport: _openExport,
      onOpenTagSearch: _openTagSearch,
      onOpenPixiv: _openPixiv,
    );

    // 第一帧就用卡片数据提供 Hero 终点，加载完成后只更新内容。
    final panel = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (preview != null) ...[
          if (!preview.isUgoira &&
              (_pages.length > 1 ||
                  ((_loading || _mediaLoading) && preview.pageCount > 1))) ...[
            PagePreviewStrip(viewer: _viewer, pages: _pages),
            SizedBox(height: adaptive.space(20)),
          ],
          AuthorRow(
            artwork: preview,
            preview: widget.preview,
            authorProfile: _authorProfile,
            authorProfileLoading: _authorProfileLoading,
            authorFollowBusy: _authorFollowBusy,
            signedIn: AppScope.read(context).signedIn,
            detailLoaded: detail != null,
            onToggleFollow: _toggleAuthorFollow,
            onRetryProfile: _loadAuthorProfile,
          ),
          SizedBox(height: adaptive.space(18)),
          ArtworkHero.title(
            widget.preview ?? preview,
            child: TrText(
              preview.displayTitle,
              variant: TrTextVariant.h3,
              style: TextStyle(
                color: ui.ink,
                height: 1.35,
                letterSpacing: -0.3,
              ),
            ),
          ),
        ],
        content,
      ],
    );
    if (scrollable) {
      return SingleChildScrollView(
        key: const PageStorageKey('artwork-info'),
        padding: EdgeInsets.fromLTRB(
          adaptive.space(24),
          adaptive.space(24),
          adaptive.space(24),
          adaptive.space(36),
        ),
        child: panel,
      );
    }
    return Padding(
      padding: EdgeInsets.fromLTRB(
        adaptive.space(18),
        adaptive.space(20),
        adaptive.space(18),
        adaptive.space(32),
      ),
      child: panel,
    );
  }
}
