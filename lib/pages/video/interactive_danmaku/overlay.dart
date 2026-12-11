import 'dart:math' as math;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/widgets/custom_arc.dart';
import 'package:PiliPlus/common/widgets/image/network_img_layer.dart';
import 'package:PiliPlus/http/danmaku.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/user.dart';
import 'package:PiliPlus/models/common/video/interactive_danmaku_display_mode.dart';
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/interactive_danmaku/model.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/widgets/action_item.dart';
import 'package:PiliPlus/pages/video/widgets/player_notice.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/app_scheme.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/string_ext.dart';
import 'package:PiliPlus/utils/id_utils.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/request_utils.dart';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart' show VideoController;

const _cardTextStyle = TextStyle(color: Colors.white, fontSize: 12);

class InteractiveDanmakuOverlay extends StatefulWidget {
  const InteractiveDanmakuOverlay({
    required this.detail,
    required this.player,
    required this.video,
    required this.transformation,
    required this.alignment,
    required this.cards,
    required this.selection,
    required this.hidden,
    required this.displayMode,
    this.controlInsets,
    this.segmentNotices,
    this.noticeBottom = PlayerNotice.bottomInset,
    super.key,
  });

  final VideoDetailController detail;
  final PlPlayerController player;
  final VideoController video;
  final TransformationController transformation;
  final Alignment alignment;
  final List<InteractiveDanmaku> cards;
  final int selection;
  final bool hidden;
  final InteractiveDanmakuDisplayMode displayMode;
  final ValueListenable<EdgeInsets?>? controlInsets;
  final Widget? segmentNotices;
  final double noticeBottom;

  @override
  State<InteractiveDanmakuOverlay> createState() =>
      _InteractiveDanmakuOverlayState();
}

class _InteractiveDanmakuOverlayState extends State<InteractiveDanmakuOverlay>
    with SingleTickerProviderStateMixin {
  static const _fadeDuration = Duration(milliseconds: 180);
  static const _closeOutset = 13.0;
  static const _secondaryText = Color(0xb3ffffff);
  static const _resultDurationMs = 4000;
  late final _resultAnimation = AnimationController.unbounded(vsync: this);
  ({InteractiveDanmaku card, int startMs, int endMs, bool submitted})? _result;
  late final _position = ValueNotifier(widget.player.positionInMilliseconds);
  InteractiveDanmaku? _active;
  UgcIntroController? _triplePress;

  Color get _accent {
    final colors = ColorScheme.of(context);
    return colors.brightness == Brightness.light
        ? colors.inversePrimary
        : colors.primary;
  }

  Color get _onAccent {
    final colors = ColorScheme.of(context);
    return colors.brightness == Brightness.light
        ? colors.onSurface
        : colors.onPrimary;
  }

  final _minimized = <(String, int), bool>{};
  final _votes = <String, int>{};
  final _scores = <String, int>{};
  final _reservations = <String, bool>{};
  final _watchLater = <int>{};
  final _following = <int>{};
  final _busy = <String>{};

  UgcIntroController? get _intro =>
      widget.detail.isUgc ? widget.detail.ugcIntroCtr : null;
  int get _owner => _intro?.videoDetail.value.owner?.mid ?? 0;

  @override
  void initState() {
    super.initState();
    widget.player.addPositionListener(_onPosition);
    _active = _cardAt(_position.value);
  }

  @override
  void didUpdateWidget(covariant InteractiveDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.player != widget.player) {
      _result = null;
      _minimized.clear();
      oldWidget.player.removePositionListener(_onPosition);
      widget.player.addPositionListener(_onPosition);
    }
    if (_result case final result?
        when result.submitted && oldWidget.cards != widget.cards) {
      for (final card in widget.cards) {
        if (_isResultCard(card)) {
          _result = (
            card: card,
            startMs: result.startMs,
            endMs: result.endMs,
            submitted: result.submitted,
          );
          break;
        }
      }
    }
    _position.value = widget.player.positionInMilliseconds;
    _expireResult(_position.value);
    _updateActive(_cardAt(_position.value));
  }

  @override
  void dispose() {
    widget.player.removePositionListener(_onPosition);
    _cancelTriple();
    _position.dispose();
    _resultAnimation.dispose();
    super.dispose();
  }

  InteractiveDanmaku? _cardAt(int position) {
    if (widget.hidden) return null;
    if (_result case final result?) {
      final card = result.card;
      if (position >= result.startMs &&
          position < result.endMs &&
          card.kind.type.isEnabled(widget.selection)) {
        return card;
      }
    }
    // Prefer the newest card when two display windows overlap.
    for (var i = widget.cards.length - 1; i >= 0; i--) {
      final card = widget.cards[i];
      if (position >= card.startMs &&
          position < card.endMs &&
          card.kind.type.isEnabled(widget.selection) &&
          !_isResultCard(card)) {
        return card;
      }
    }
    return null;
  }

  bool _isResultCard(InteractiveDanmaku card) =>
      _result?.card.id == card.id && _result?.card.startMs == card.startMs;

  // Keep an expired result marked until the original card would also disappear.
  void _expireResult(int position) {
    if (_result case final result?
        when position < result.startMs ||
            position >= math.max(result.endMs, result.card.endMs)) {
      _result = null;
    }
  }

  void _onPosition(Duration position) {
    _expireResult(position.inMilliseconds);
    _position.value = position.inMilliseconds;
    final card = _cardAt(_position.value);
    if (card != _active && mounted) setState(() => _updateActive(card));
  }

  void _updateActive(InteractiveDanmaku? card) {
    if (card?.id != _active?.id || card?.startMs != _active?.startMs) {
      _cancelTriple();
    }
    _active = card;
  }

  void _cancelTriple([bool tapped = false]) {
    final controller = _triplePress;
    _triplePress = null;
    if (controller != null && !controller.isClosed) {
      controller.onCancelTriple(tapped);
    }
  }

  Future<void> _run(
    String key,
    Future<void> Function() operation, {
    bool login = true,
  }) async {
    if (_busy.contains(key)) return;
    if (login && !Accounts.main.isLogin) {
      SmartDialog.showToast('账号未登录');
      return;
    }
    setState(() => _busy.add(key));
    try {
      await operation();
    } catch (error) {
      if (mounted) SmartDialog.showToast(error.toString());
    } finally {
      if (mounted) setState(() => _busy.remove(key));
    }
  }

  void _setMinimized(InteractiveDanmaku card, bool minimized) {
    if (!identical(card, _active)) return;
    if (minimized) _cancelTriple();
    setState(() => _minimized[(card.id, card.startMs)] = minimized);
  }

  Widget _fadeCard(Widget? child) => AnimatedSwitcher(
    duration: _fadeDuration,
    transitionBuilder: (child, animation) => AnimatedBuilder(
      animation: animation,
      child: FadeTransition(opacity: animation, child: child),
      builder: (context, child) => IgnorePointer(
        ignoring: animation.status == AnimationStatus.reverse,
        child: child,
      ),
    ),
    child: child,
  );

  @override
  Widget build(BuildContext context) => Obx(() {
    final isFullScreen = widget.player.isFullScreen.value;
    final card = _active;
    final minimized =
        card != null &&
        (_minimized[(card.id, card.startMs)] ??
            widget.displayMode.shouldMinimize(isFullScreen: isFullScreen));
    return Stack(
      fit: StackFit.expand,
      children: [
        // Full card layout and text use the same scale when fitted to the video.
        MediaQuery.withNoTextScaling(
          child: _fadeCard(
            card == null || minimized ? null : _positionedCard(card),
          ),
        ),
        Positioned.fill(
          left: 16,
          right: 16,
          child: Padding(
            padding: EdgeInsets.only(bottom: widget.noticeBottom),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedPlayerNotice(
                    notice: minimized
                        ? PlayerNotice(
                            key: ValueKey((card.id, card.startMs)),
                            text: card.kind.type.label,
                            icon: card.kind.type.icon,
                            onTap: () => _setMinimized(card, false),
                          )
                        : null,
                  ),
                  if (widget.segmentNotices case final notices?)
                    Flexible(child: notices),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  });

  Widget _positionedCard(InteractiveDanmaku card) {
    return LayoutBuilder(
      key: ValueKey((card.id, card.startMs)),
      builder: (context, constraints) {
        final viewport = Offset.zero & constraints.biggest;
        return Obx(() {
          final fit = widget.player.videoFit.value;
          return ListenableBuilder(
            listenable: Listenable.merge([
              widget.video.rect,
              widget.transformation,
              widget.controlInsets,
            ]),
            builder: (context, _) {
              final texture = widget.video.rect.value;
              if (texture == null ||
                  texture.width <= 1 ||
                  texture.height <= 1 ||
                  viewport.isEmpty) {
                return const SizedBox.shrink();
              }
              final pixelRatio = MediaQuery.devicePixelRatioOf(context);
              final height = texture.height / pixelRatio;
              final size = Size(
                fit.aspectRatio == null
                    ? texture.width / pixelRatio
                    : height * fit.aspectRatio!,
                height,
              );
              final fitted = applyBoxFit(fit.boxFit, size, viewport.size);
              final painted = widget.alignment.inscribe(
                fitted.destination,
                viewport,
              );
              final cropped = widget.alignment.inscribe(
                fitted.source,
                Offset.zero & size,
              );
              final scaleX = painted.width / cropped.width;
              final scaleY = painted.height / cropped.height;
              final frame = MatrixUtils.transformRect(
                widget.transformation.value,
                Rect.fromLTWH(
                  painted.left - cropped.left * scaleX,
                  painted.top - cropped.top * scaleY,
                  size.width * scaleX,
                  size.height * scaleY,
                ),
              );
              final insets = widget.controlInsets?.value;
              if (widget.controlInsets != null && insets == null) {
                return const SizedBox.shrink();
              }
              final safeViewport = (insets ?? EdgeInsets.zero).deflateRect(
                viewport,
              );
              final bounds = MatrixUtils.transformRect(
                widget.transformation.value,
                painted,
              ).intersect(safeViewport).deflate(5);
              if (bounds.width < 110 || bounds.height < 58) {
                return const SizedBox.shrink();
              }
              final anchor = Offset(
                frame.left + frame.width * card.position.dx,
                frame.top + frame.height * card.position.dy,
              );
              final isGrade = card.kind == .grade;
              final topOutset = isGrade
                  ? _GradeCard.previewOutset
                  : _closeOutset;
              final cardWidget = _buildCard(
                card,
                bounds.width - _closeOutset,
                topOutset,
              );
              return CustomSingleChildLayout(
                delegate: _CardPosition(
                  bounds,
                  anchor,
                  Offset(_closeOutset / 2, -topOutset / 2),
                  unscaledWidth: isGrade
                      ? _GradeCard.width + _closeOutset
                      : null,
                ),
                child: isGrade
                    ? FittedBox(fit: BoxFit.scaleDown, child: cardWidget)
                    : cardWidget,
              );
            },
          );
        });
      },
    );
  }

  Widget _buildCard(
    InteractiveDanmaku card,
    double width,
    double topOutset,
  ) {
    final theme = ThemeData.dark(useMaterial3: true);
    return Theme(
      data: theme.copyWith(
        colorScheme: theme.colorScheme.copyWith(
          primary: _accent,
          onPrimary: _onAccent,
        ),
      ),
      child: Stack(
        children: [
          if (card.kind == .grade)
            Padding(
              padding: const EdgeInsets.only(right: _closeOutset),
              child: _grade(card),
            )
          else
            Padding(
              padding: EdgeInsets.only(top: topOutset, right: _closeOutset),
              child: Material(
                borderRadius: card.kind == .link
                    ? const BorderRadius.horizontal(
                        left: Radius.circular(10),
                        right: Radius.circular(8),
                      )
                    : BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                color: switch (card.kind) {
                  .attention => const Color(0x99212121),
                  .vote => const Color(0xcc18191c),
                  _ => const Color(0xcc212121),
                },
                child: DefaultTextStyle(
                  style: _cardTextStyle,
                  child: SingleChildScrollView(
                    primary: false,
                    child: switch (card.kind) {
                      .attention => _attention(card),
                      .uploader => _uploader(card),
                      .link => _link(card, width),
                      .vote => _vote(card),
                      .reserve => _reserve(card),
                      .gradeSummary => _gradeSummary(card),
                      .grade => const SizedBox.shrink(),
                    },
                  ),
                ),
              ),
            ),
          Positioned(
            top: topOutset - _closeOutset,
            right: 0,
            child: Material(
              color: Colors.black.withValues(alpha: .3),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: () => _setMinimized(card, true),
                child: SizedBox.square(
                  dimension: 16,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      ValueListenableBuilder(
                        valueListenable: _position,
                        builder: (context, position, _) {
                          final result = _isResultCard(card) ? _result : null;
                          final start = result?.submitted == true
                              ? result!.startMs
                              : card.startMs;
                          final end = result?.endMs ?? card.endMs;
                          return Arc(
                            size: 15,
                            color: _secondaryText,
                            progress:
                                1 -
                                ((position - start) / (end - start)).clamp(
                                  0.0,
                                  1.0,
                                ),
                            strokeWidth: .75,
                          );
                        },
                      ),
                      const Icon(
                        Icons.close,
                        color: _secondaryText,
                        size: 11,
                        semanticLabel: '最小化互动卡片',
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(
    String label,
    IconData? icon,
    VoidCallback? onPressed, {
    bool selected = false,
    double minWidth = 60,
    double iconSize = 16,
  }) {
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: selected ? Colors.white : _onAccent,
        backgroundColor: selected ? Colors.white24 : _accent,
        disabledBackgroundColor: Colors.white24,
        disabledForegroundColor: _secondaryText,
        visualDensity: VisualDensity.standard,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        minimumSize: Size(minWidth, 24),
        textStyle: const TextStyle(fontSize: 12),
      ),
      onPressed: onPressed,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: iconSize),
            const SizedBox(width: 2),
          ],
          Text(label, maxLines: 1),
        ],
      ),
    );
  }

  Widget _attention(InteractiveDanmaku card) {
    final intro = _intro;
    return intro == null
        ? _buildAttention(card, null)
        : Obx(() => _buildAttention(card, intro));
  }

  Widget _buildAttention(InteractiveDanmaku card, UgcIntroController? intro) {
    final type = card.intValue('type');
    final mid = card.mid > 0 ? card.mid : _owner;
    final ownVideo =
        mid == _owner && intro?.videoDetail.value.staff?.isNotEmpty != true;
    final followed =
        _following.contains(mid) ||
        (ownVideo &&
            ((intro?.followStatus.value.attribute ?? 0) & 2 != 0 ||
                intro?.followStatus.value.attribute == -10));
    final triple = intro != null && (type == 1 || type == 2 || type == 4);
    final follow = mid > 0 && type != 1 && type != 3 && type != 4;
    if (!follow && !triple) return _uploader(card);
    return Wrap(
      alignment: WrapAlignment.center,
      runSpacing: 0,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (triple) ...[
          ActionItem(
            expand: false,
            hitSize: const Size(45, 36),
            iconSize: 20,
            animation: intro.tripleAnimation,
            icon: const Icon(FontAwesomeIcons.thumbsUp, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.solidThumbsUp),
            selectStatus: intro.hasLike.value,
            semanticsLabel: '点赞',
            onStartTriple: () {
              _triplePress = intro;
              intro.onStartTriple();
            },
            onCancelTriple: _cancelTriple,
          ),
          ActionItem(
            expand: false,
            hitSize: const Size(45, 36),
            iconSize: 20,
            animation: intro.tripleAnimation,
            icon: const Icon(FontAwesomeIcons.b, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.b),
            iconAsset: Assets.coin0,
            selectIconAsset: Assets.coin1,
            selectStatus: intro.hasCoin,
            semanticsLabel: '投币',
            onTap: intro.actionCoinVideo,
          ),
          ActionItem(
            expand: false,
            hitSize: const Size(45, 36),
            iconSize: 20,
            animation: intro.tripleAnimation,
            icon: const Icon(FontAwesomeIcons.star, color: Colors.white),
            selectIcon: const Icon(FontAwesomeIcons.solidStar),
            selectStatus: intro.hasFav.value,
            semanticsLabel: '收藏',
            onTap: () => intro.showFavBottomSheet(context),
          ),
        ],
        if (follow)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
            child: _button(
              followed ? '已关注' : '关注',
              followed ? null : Icons.add,
              followed || _busy.contains(card.id)
                  ? null
                  : () => _run(card.id, () async {
                      if (mid == Accounts.main.mid) {
                        SmartDialog.showToast('不能关注自己');
                        return;
                      }
                      await RequestUtils.actionRelationMod(
                        context: context,
                        mid: mid,
                        isFollow: false,
                        afterMod: (attribute) {
                          if (!mounted) return;
                          setState(() => _following.add(mid));
                          if (ownVideo && intro != null) {
                            intro.followStatus.value.attribute = attribute;
                            intro.followStatus.refresh();
                          }
                        },
                      );
                    }),
              selected: followed,
              minWidth: 66,
              iconSize: 12,
            ),
          ),
      ],
    );
  }

  Widget _uploader(InteractiveDanmaku card) {
    final intro = _intro;
    return intro == null
        ? _buildUploader(card, null)
        : Obx(() => _buildUploader(card, intro));
  }

  Widget _buildUploader(InteractiveDanmaku card, UgcIntroController? intro) {
    final owner = intro?.videoDetail.value.owner;
    final mid = card.mid > 0 ? card.mid : owner?.mid;
    final face = [
      card.textValue('face'),
      card.textValue('icon'),
      if (mid == owner?.mid) owner?.face ?? '',
    ].firstWhere((url) => url.isNotEmpty, orElse: () => '');
    return InkWell(
      onTap: mid == null || mid <= 0
          ? null
          : () => Get.toNamed(
              '/member?mid=$mid&from_view_aid=${widget.detail.aid}',
            ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (face.isNotEmpty)
              NetworkImgLayer(
                src: face.http2https,
                width: 29,
                height: 29,
                type: .avatar,
              )
            else
              const Icon(Icons.account_circle, size: 28),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                card.title.isEmpty ? owner?.name ?? 'UP 主' : card.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _link(InteractiveDanmaku card, double width) {
    final rawAid = card.intValue('aid');
    final bvid = card.textValue('bvid');
    final epid = card.intValue('epid');
    final jump = card.textValue('jump_url');
    final validBvid =
        IdUtils.bvRegexExact.hasMatch(bvid) &&
        bvid.codeUnits.skip(3).every(IdUtils.invData.containsKey);
    final aid = rawAid > 0 ? rawAid : (validBvid ? IdUtils.bv2av(bvid) : null);
    final saved = _watchLater.contains(aid);
    final cover = card.textValue('arc_pic');
    final duration = card.intValue('arc_duration');
    final busy = _busy.contains(card.id);
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: InkWell(
            hoverColor: Colors.white12,
            onTap: busy || (aid == null && epid <= 0 && jump.isEmpty)
                ? null
                : () => _run(card.id, () async {
                    if (epid > 0) {
                      await PageUtils.viewPgc(epId: epid);
                    } else if (aid != null) {
                      await PiliScheme.videoPush(
                        aid,
                        validBvid ? bvid : null,
                      );
                    } else {
                      await _openUrl(jump);
                    }
                  }, login: false),
            child: Row(
              children: [
                if (width >= 170 && cover.isNotEmpty)
                  Stack(
                    alignment: Alignment.bottomRight,
                    children: [
                      NetworkImgLayer(
                        src: cover.http2https,
                        width: 90,
                        height: 50,
                        borderRadius: BorderRadius.zero,
                      ),
                      if (duration > 0)
                        DecoratedBox(
                          decoration: const BoxDecoration(
                            color: Colors.black54,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: Text(
                              DurationUtils.formatDuration(duration),
                              style: const TextStyle(fontSize: 11),
                            ),
                          ),
                        ),
                    ],
                  ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 9,
                    ),
                    child: Text(
                      card.title.isEmpty ? '关联视频' : card.title,
                      strutStyle: const StrutStyle(
                        fontSize: 12,
                        height: 17 / 12,
                        leadingDistribution: TextLeadingDistribution.even,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (aid != null) ...[
          Container(
            width: 1,
            margin: const EdgeInsets.symmetric(vertical: 7),
            color: Colors.white38,
          ),
          SizedBox(
            width: 50,
            child: Semantics(
              toggled: saved,
              child: InkWell(
                hoverColor: Colors.white12,
                onTap: busy
                    ? null
                    : () => _run(card.id, () async {
                        final result = await (saved
                            ? UserHttp.toViewDel(aids: aid)
                            : UserHttp.toViewLater(aid: aid));
                        if (mounted && result.isSuccess) {
                          setState(() {
                            if (saved) {
                              _watchLater.remove(aid);
                            } else {
                              _watchLater.add(aid);
                            }
                          });
                        }
                      }),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 5),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        saved ? Icons.check : Icons.watch_later_outlined,
                        color: Colors.white,
                        size: 26,
                      ),
                      const Text('稍后再看', style: TextStyle(fontSize: 10)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 290,
        maxWidth: 290,
        minHeight: 50,
      ),
      child: IntrinsicHeight(child: row),
    );
  }

  Future<void> _openUrl(String url) async {
    final uri = Uri.tryParse(url.http2https);
    if (uri == null || !{'https', 'bilibili'}.contains(uri.scheme)) return;
    if (!await PiliScheme.routePush(uri, selfHandle: true) &&
        uri.scheme == 'https') {
      await PageUtils.handleWebview(uri.toString());
    }
  }

  Widget _vote(InteractiveDanmaku card) {
    final options = card.extra['options'];
    final initial = card.intValue('my_vote');
    final selected = _votes[card.id] ?? initial;
    final addedVote = initial == 0 && selected > 0;
    final total = card.intValue('cnt') + (addedVote ? 1 : 0);
    final animation = _isResultCard(card) && _result!.submitted
        ? _resultAnimation
        : null;
    return SizedBox(
      width: 177,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              card.title.isEmpty ? '投票弹幕' : card.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (options is List)
              for (final option in options.whereType<Map>())
                if (InteractiveDanmaku.integer(option['idx']) case final id?)
                  _voteOption(
                    card,
                    option,
                    id,
                    selected,
                    total,
                    addedVote,
                    animation,
                  ),
          ],
        ),
      ),
    );
  }

  Widget _voteOption(
    InteractiveDanmaku card,
    Map option,
    int id,
    int selected,
    int total,
    bool addedVote,
    Animation<double>? animation,
  ) {
    final count =
        math.max(0, InteractiveDanmaku.integer(option['cnt']) ?? 0) +
        (addedVote && selected == id ? 1 : 0);
    final share = total > 0 ? (count / total).clamp(0.0, 1.0) : 0.0;
    final voted = selected > 0;
    final fill = selected == id
        ? _accent.withValues(alpha: .6)
        : Colors.white.withValues(alpha: .2);
    final label = InteractiveDanmaku.text(option['desc']);
    final onTap =
        voted || card.intValue('vote_id') <= 0 || _busy.contains(card.id)
        ? null
        : () => _submitVote(card, option, id);
    Widget buildOption(double elapsed) {
      final styleProgress = _animationPhase(elapsed, 0, 350, Curves.ease);
      final textProgress = _animationPhase(elapsed, 350 * .65, 350 * .35);
      final countProgress = _animationPhase(elapsed, 0, 1000);
      return Material(
        color: Color.lerp(
          Colors.white24,
          const Color(0x66000000),
          voted ? styleProgress : 0,
        ),
        borderRadius: const BorderRadius.all(Radius.circular(4)),
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (voted)
              Positioned.fill(
                child: FractionallySizedBox(
                  widthFactor: countProgress * share,
                  alignment: Alignment.centerLeft,
                  child: ColoredBox(color: fill),
                ),
              ),
            Material(
              type: MaterialType.transparency,
              textStyle: _cardTextStyle,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 26),
                  child: Padding(
                    padding: const EdgeInsets.only(left: 10, right: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: voted
                                  ? Color.lerp(
                                      Colors.black,
                                      Colors.white,
                                      textProgress,
                                    )
                                  : Colors.white,
                            ),
                          ),
                        ),
                        if (voted) ...[
                          const SizedBox(width: 4),
                          _VoteNumbers(
                            count: (count * countProgress).round(),
                            percent: (share * 100).round(),
                            elapsed: elapsed,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: animation == null
          ? buildOption(_VoteNumbers.endMs)
          : AnimatedBuilder(
              animation: animation,
              builder: (_, _) => buildOption(animation.value),
            ),
    );
  }

  void _submitVote(InteractiveDanmaku card, Map option, int id) =>
      _submitResult(
        card,
        (progress) => DanmakuHttp.voteCommand(
          aid: widget.detail.aid,
          cid: widget.detail.cid.value,
          progress: progress,
          voteId: card.intValue('vote_id'),
          voteType: card.intValue('vote_type'),
          commandId: card.id,
          optionId: id,
          selfDefined: InteractiveDanmaku.boolean(option['has_self_def']),
        ),
        onSuccess: () => _votes[card.id] = id,
        message: '投票成功',
      );

  Widget _grade(InteractiveDanmaku card) {
    final local = _scores[card.id];
    final stored = card.intValue('mid_score');
    final score = stored > 0 ? stored : local ?? 0;
    final count = card.intValue('count');
    final average = card.numberValue('avg_score');
    final pending = local != null && stored == 0;
    return _GradeCard(
      title: card.title.isEmpty ? '评分弹幕' : card.title,
      skin: _GradeSkin.fromCard(card),
      score: score,
      count: count + (pending ? 1 : 0),
      average: pending ? (average * count + local) / (count + 1) : average,
      resultAnimation: _isResultCard(card) && _result!.submitted
          ? _resultAnimation
          : null,
      onRate: card.intValue('grade_id') > 0 && !_busy.contains(card.id)
          ? (rating) => _submitGrade(card, rating * 2)
          : null,
    );
  }

  Future<void> _submitGrade(InteractiveDanmaku card, int score) async {
    await _submitResult(
      card,
      (progress) => DanmakuHttp.gradeCommand(
        aid: widget.detail.aid,
        cid: widget.detail.cid.value,
        progress: progress,
        gradeId: card.intValue('grade_id'),
        score: score,
      ),
      onSuccess: () => _scores[card.id] = score,
      message: '评分成功',
    );
    if (mounted && _scores[card.id] == score) {
      await widget.detail.loadInteractiveCards(refresh: true);
    }
  }

  Future<void> _submitResult(
    InteractiveDanmaku card,
    Future<LoadingState<void>> Function(int progress) submit, {
    required VoidCallback onSuccess,
    required String message,
  }) => _run(card.id, () async {
    final position = widget.player.positionInMilliseconds;
    final pending = (
      card: card,
      startMs: card.startMs,
      endMs: math.max(card.endMs, position + _resultDurationMs),
      submitted: false,
    );
    _result = pending;
    try {
      final response = await submit(
        position.clamp(card.startMs, card.endMs - 1),
      );
      if (!mounted) return;
      if (!response.isSuccess) {
        response.toast();
        return;
      }
      setState(() {
        onSuccess();
        if (_result == pending) {
          final start = widget.player.positionInMilliseconds;
          _result = (
            card: card,
            startMs: start,
            endMs: start + _resultDurationMs,
            submitted: true,
          );
          final end = card.kind == .grade
              ? _GradeCard.animationEndMs
              : _VoteNumbers.endMs;
          if (MediaQuery.disableAnimationsOf(context)) {
            _resultAnimation.value = end;
          } else {
            _resultAnimation.value = 0;
            _resultAnimation.animateTo(
              end,
              duration: Duration(milliseconds: end.toInt()),
            );
          }
          _updateActive(_cardAt(start));
        }
      });
      SmartDialog.showToast(message);
    } finally {
      if (mounted && _result == pending) {
        setState(() {
          _result = null;
          _updateActive(_cardAt(widget.player.positionInMilliseconds));
        });
      }
    }
  });

  Widget _gradeSummary(InteractiveDanmaku card) {
    final grades = card.extra['grades'];
    return _panel(card.title.isEmpty ? '评分结果' : card.title, [
      if (grades is List)
        for (final grade in grades.whereType<Map>())
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              [
                InteractiveDanmaku.text(grade['msg']),
                if (InteractiveDanmaku.number(grade['avg_score'])
                    case final score?)
                  '${score.toStringAsFixed(1)} 分',
              ].where((text) => text.isNotEmpty).join('  '),
            ),
          ),
    ]);
  }

  Widget _reserve(InteractiveDanmaku card) {
    final initial = card.boolValue('user_state');
    final reserved = _reservations[card.id] ?? initial;
    final count = math.max(
      0,
      card.intValue('reserve_count') + (reserved ? 1 : 0) - (initial ? 1 : 0),
    );
    final live =
        card.intValue('reserve_type') == 2 || card.intValue('live_stime') > 0;
    final jump = card.textValue('jump_url');
    final liveState = card.intValue('live_state');
    final reserveState = card.intValue('reserve_state');
    final ready =
        jump.isNotEmpty &&
        (reserveState != 0 ||
            liveState > 0 ||
            card.intValue('premiere_state') >= 2);
    final expired = !ready && (reserveState > 0 || liveState > 0);
    final time = _reserveTime(card, live: live);
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: 290,
        maxWidth: 290,
        minHeight: 50,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.title.isEmpty ? (live ? '直播预约' : '下期预告') : card.title,
                    style: const TextStyle(fontSize: 14),
                    strutStyle: const StrutStyle(
                      fontSize: 14,
                      height: 20 / 14,
                      leadingDistribution: TextLeadingDistribution.even,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    [if (time.isNotEmpty) time, '$count人预约'].join('  '),
                    style: const TextStyle(color: _secondaryText),
                    strutStyle: const StrutStyle(
                      fontSize: 12,
                      height: 17 / 12,
                      leadingDistribution: TextLeadingDistribution.even,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 2),
            _button(
              ready
                  ? (liveState == 2 ? '看回放' : '去观看')
                  : (expired
                        ? '预约已结束'
                        : reserved
                        ? '已预约'
                        : '预约'),
              ready
                  ? Icons.play_arrow
                  : (reserved ? Icons.check : Icons.notifications_none),
              expired ||
                      _busy.contains(card.id) ||
                      (!ready && card.intValue('reserve_id') <= 0)
                  ? null
                  : () => _run(card.id, () async {
                      if (ready) {
                        await _openUrl(jump);
                        return;
                      }
                      if (card.mid == Accounts.main.mid) {
                        SmartDialog.showToast('不能预约自己的视频或直播');
                        return;
                      }
                      final result = await DanmakuHttp.reserveCommand(
                        reserveId: card.intValue('reserve_id'),
                        cancel: reserved,
                      );
                      if (result.isSuccess) {
                        if (mounted) {
                          setState(() => _reservations[card.id] = !reserved);
                        }
                        SmartDialog.showToast(reserved ? '已取消预约' : '预约成功');
                      } else {
                        result.toast();
                      }
                    }, login: !ready),
              selected: reserved,
            ),
          ],
        ),
      ),
    );
  }

  String _reserveTime(InteractiveDanmaku card, {required bool live}) {
    if (live && card.intValue('live_state') == 1) return '直播中';
    var label = card.textValue(live ? 'live_stime_format' : 'stime_format');
    if (label.isEmpty && !live) label = card.textValue('arc_stime_format');
    if (label.isEmpty) {
      var time = card.intValue(live ? 'live_stime' : 'stime');
      if (time <= 0 && !live) time = card.intValue('arc_stime');
      if (time > 0) {
        final date = DateTime.fromMillisecondsSinceEpoch(time * 1000);
        final now = DateTime.now();
        final today = DateTime(now.year, now.month, now.day);
        final day = DateTime(date.year, date.month, date.day);
        final clock =
            '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}';
        label = day == today
            ? '今天$clock'
            : day == DateTime(now.year, now.month, now.day + 1)
            ? '明天$clock'
            : '${date.month}月${date.day}日 $clock';
      }
    }
    return label.isEmpty
        ? card.textValue('desc')
        : '$label${live ? '开播' : '发布'}';
  }

  Widget _panel(String title, List<Widget> children, {String? trailing}) {
    return SizedBox(
      width: 255,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 4),
                  Text(
                    trailing,
                    style: const TextStyle(color: Colors.white70, fontSize: 11),
                  ),
                ],
              ],
            ),
            ...children,
          ],
        ),
      ),
    );
  }
}

enum _GradeSkin {
  star('星', Color(0xffffb112)),
  heart('颗心', Color(0xfffa5555)),
  lemon('个柠檬', Color(0xffffec73));

  const _GradeSkin(this.unit, this.color);

  final String unit;
  final Color color;

  static _GradeSkin fromCard(InteractiveDanmaku card) {
    for (final field in ['skin_unselected', 'skin_selected']) {
      final url = Uri.tryParse(card.textValue(field));
      if (url == null || url.pathSegments.isEmpty) continue;
      final skin = switch (url.pathSegments.last) {
        '1d8fc3daf9201d70189a3778e605d2acf9cae7e9.png' ||
        'ee3aca3dbc22087341cf312d71a1354af527e444.png' => star,
        'a00a37f4a1f419a42f04f535147d21ac96f27a79.png' ||
        'c7d3e7d452e4ff5caf719a8e422eca10e5caad1f.png' => heart,
        'fb3a5e0990083328c9961b284888044b3614ac4d.png' ||
        'a526ea4efb7d0010ffa20f7f00ffa99992e67c04.png' => lemon,
        _ => null,
      };
      if (skin != null) return skin;
    }
    return switch (card.textValue('skin_font_color').toUpperCase()) {
      '#FFB112' => star,
      '#FA5555' => heart,
      '#FFEC73' => lemon,
      _ => switch (card.intValue('skin')) {
        2 => heart,
        3 => lemon,
        _ => star,
      },
    };
  }

  Widget icon(double size, {required bool filled}) => Image.asset(
    'assets/images/grade/${name}_${filled ? 'filled' : 'outline'}.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
    gaplessPlayback: true,
  );
}

class _ParticipationHeader extends StatelessWidget {
  const _ParticipationHeader({required this.title, required this.count});

  final String title;
  final int count;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(width: 4),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: constraints.maxWidth * .55),
          child: Text(
            '$count人参与',
            textAlign: TextAlign.end,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _InteractiveDanmakuOverlayState._secondaryText,
            ),
          ),
        ),
      ],
    ),
  );
}

class _GradeCard extends StatefulWidget {
  const _GradeCard({
    required this.title,
    required this.skin,
    required this.score,
    required this.count,
    required this.average,
    required this.resultAnimation,
    required this.onRate,
  });

  static const width = 206.0;
  static const previewOutset = 39.0;
  static const averageStartMs = 600.0;
  static const animationEndMs = 770.0;

  final String title;
  final _GradeSkin skin;
  final int score;
  final int count;
  final double average;
  final Animation<double>? resultAnimation;
  final ValueChanged<int>? onRate;

  @override
  State<_GradeCard> createState() => _GradeCardState();
}

class _GradeCardState extends State<_GradeCard> {
  int _preview = 0;

  static final _averageJump = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 13, end: 0), weight: 41),
    TweenSequenceItem(tween: Tween(begin: 0, end: -3), weight: 20.5),
    TweenSequenceItem(tween: Tween(begin: -3, end: 0), weight: 38.5),
  ]);

  Widget _buildResult(double elapsed) {
    final skin = widget.skin;
    final shrink = _animationPhase(elapsed, 200, 100, Curves.ease);
    final jump = _animationPhase(
      elapsed,
      _GradeCard.averageStartMs,
      170,
      Curves.ease,
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < 5; i++)
          Positioned(
            left:
                (_GradeCard.width / 5 * (i + .5) - 9) -
                (20 * i + 1.3) *
                    _animationPhase(elapsed, 200 + 100.0 * i, 100, Curves.ease),
            top: 7,
            child: Transform.scale(
              scale: i + 1 == _preview ? 1.3 - .6 * shrink : 1 - .3 * shrink,
              alignment: Alignment.centerLeft,
              child: Opacity(
                opacity: (i + 1) * 2 <= widget.score ? 1 : 1 - .5 * shrink,
                child: skin.icon(18, filled: (i + 1) * 2 <= widget.score),
              ),
            ),
          ),
        if (elapsed >= _GradeCard.averageStartMs)
          Positioned(
            right: 10,
            top: 0,
            bottom: 0,
            width: 85,
            child: FittedBox(
              alignment: Alignment.centerRight,
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    '平均',
                    style: TextStyle(
                      color: _InteractiveDanmakuOverlayState._secondaryText,
                    ),
                  ),
                  const SizedBox(width: 5),
                  Transform.translate(
                    offset: Offset(0, _averageJump.transform(jump)),
                    child: Text(
                      widget.average.toStringAsFixed(1),
                      style: TextStyle(fontSize: 20, color: skin.color),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final rated = widget.score > 0;
    final skin = widget.skin;
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 14),
            child: _ParticipationHeader(
              title: widget.title,
              count: widget.count,
            ),
          ),
        ),
        SizedBox(
          height: 32,
          child: rated
              ? widget.resultAnimation == null
                    ? _buildResult(_GradeCard.animationEndMs)
                    : AnimatedBuilder(
                        animation: widget.resultAnimation!,
                        builder: (_, _) =>
                            _buildResult(widget.resultAnimation!.value),
                      )
              : MouseRegion(
                  onExit: (_) => setState(() => _preview = 0),
                  child: Row(
                    children: [
                      for (var rating = 1; rating <= 5; rating++)
                        Expanded(
                          child: Semantics(
                            button: true,
                            label: '$rating${skin.unit}',
                            child: InkWell(
                              onHover: (hovered) {
                                if (hovered) {
                                  setState(() => _preview = rating);
                                }
                              },
                              onTap: widget.onRate == null
                                  ? null
                                  : () => widget.onRate!(rating),
                              hoverColor: Colors.transparent,
                              child: Center(
                                child: AnimatedScale(
                                  scale: rating == _preview ? 1.3 : 1,
                                  duration: const Duration(milliseconds: 200),
                                  curve: Curves.ease,
                                  child: skin.icon(
                                    18,
                                    filled: rating <= _preview,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 2),
      ],
    );
    return DefaultTextStyle(
      style: _cardTextStyle,
      child: SizedBox(
        width: _GradeCard.width,
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: _GradeCard.previewOutset),
              child: Material(
                color: const Color(0xcc212121),
                // Material installs its own text style for the card body.
                textStyle: _cardTextStyle,
                borderRadius: BorderRadius.circular(8),
                clipBehavior: Clip.antiAlias,
                child: body,
              ),
            ),
            if (!rated && _preview > 0)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: Row(
                      children: [
                        for (var rating = 1; rating <= 5; rating++)
                          Expanded(
                            child: rating == _preview
                                ? Center(
                                    child: _GradePreview(rating, skin.color),
                                  )
                                : const SizedBox.shrink(),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// The result controller reports elapsed milliseconds so both cards can reuse it.
double _animationPhase(
  double elapsed,
  double start,
  double duration, [
  Curve curve = Curves.linear,
]) => curve.transform(((elapsed - start) / duration).clamp(0.0, 1.0));

class _VoteNumbers extends StatelessWidget {
  const _VoteNumbers({
    required this.count,
    required this.percent,
    required this.elapsed,
  });

  static const switchMs = 2500.0;
  static const endMs = 2670.0;
  static const _style = TextStyle(
    color: _InteractiveDanmakuOverlayState._secondaryText,
  );
  static final _percentSlide = TweenSequence<double>([
    TweenSequenceItem(tween: Tween(begin: 15, end: 0), weight: 41),
    TweenSequenceItem(tween: Tween(begin: 0, end: -5), weight: 20.5),
    TweenSequenceItem(tween: Tween(begin: -5, end: 0), weight: 38.5),
  ]);

  final int count;
  final int percent;
  final double elapsed;

  @override
  Widget build(BuildContext context) {
    final percentage = Text('$percent%', style: _style);
    if (elapsed >= endMs) return percentage;
    if (elapsed < switchMs) return Text('$count', style: _style);

    final slide = _animationPhase(
      elapsed,
      switchMs,
      endMs - switchMs,
      Curves.ease,
    );
    final blend = (slide / .41).clamp(0.0, 1.0);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 26),
      child: ClipRect(
        child: Stack(
          alignment: Alignment.centerRight,
          children: [
            if (blend < 1)
              Transform.translate(
                offset: Offset(0, -15 * blend),
                child: Opacity(
                  opacity: 1 - blend,
                  child: Text('$count', style: _style),
                ),
              ),
            Transform.translate(
              offset: Offset(0, _percentSlide.transform(slide)),
              child: Opacity(opacity: blend, child: percentage),
            ),
          ],
        ),
      ),
    );
  }
}

class _GradePreview extends StatelessWidget {
  const _GradePreview(this.rating, this.color);

  static const background = Color(0x99000000);
  final int rating;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 33,
        height: 33,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(2),
        ),
        child: Text('$rating', style: TextStyle(color: color, fontSize: 20)),
      ),
      const ClipPath(
        clipper: _GradePreviewPointer(),
        child: ColoredBox(
          color: background,
          child: SizedBox(width: 6, height: 3),
        ),
      ),
    ],
  );
}

class _GradePreviewPointer extends CustomClipper<Path> {
  const _GradePreviewPointer();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width / 2, size.height)
    ..close();

  @override
  bool shouldReclip(_GradePreviewPointer oldClipper) => false;
}

class _CardPosition extends SingleChildLayoutDelegate {
  const _CardPosition(
    this.bounds,
    this.anchor,
    this.anchorOffset, {
    this.unscaledWidth,
  });

  final Rect bounds;
  final Offset anchor;
  final Offset anchorOffset;
  final double? unscaledWidth;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: bounds.width, maxHeight: bounds.height);

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    // Use the fitted size so the offset follows the card's actual font metrics.
    final scale = unscaledWidth == null
        ? 1.0
        : childSize.width / unscaledWidth!;
    final center = anchor + anchorOffset * scale;
    return Offset(
      (center.dx - childSize.width / 2).clamp(
        bounds.left,
        bounds.right - childSize.width,
      ),
      (center.dy - childSize.height / 2).clamp(
        bounds.top,
        bounds.bottom - childSize.height,
      ),
    );
  }

  @override
  bool shouldRelayout(_CardPosition oldDelegate) =>
      oldDelegate.bounds != bounds ||
      oldDelegate.anchor != anchor ||
      oldDelegate.anchorOffset != anchorOffset ||
      oldDelegate.unscaledWidth != unscaledWidth;
}
