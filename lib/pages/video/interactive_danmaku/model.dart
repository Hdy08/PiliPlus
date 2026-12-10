import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart'
    show CommandDm;
import 'package:material_ui/material_ui.dart' show IconData, Icons;

enum InteractiveDanmakuType {
  guide('互动引导', 1, Icons.thumb_up_outlined),
  link('关联视频', 2, Icons.video_library_outlined),
  vote('投票弹幕', 4, Icons.poll_outlined),
  reserve('下期预告', 8, Icons.notifications_outlined),
  grade('评分弹幕', 16, Icons.star_outline_rounded);

  const InteractiveDanmakuType(this.label, this.flag, this.icon);

  final String label;
  final int flag;
  final IconData icon;

  bool isEnabled(int selection) => selection & flag != 0;
}

enum InteractiveDanmakuKind {
  attention(InteractiveDanmakuType.guide),
  uploader(InteractiveDanmakuType.guide),
  link(InteractiveDanmakuType.link),
  vote(InteractiveDanmakuType.vote),
  reserve(InteractiveDanmakuType.reserve),
  grade(InteractiveDanmakuType.grade),
  gradeSummary(InteractiveDanmakuType.grade);

  const InteractiveDanmakuKind(this.type);

  final InteractiveDanmakuType type;
}

class InteractiveDanmaku {
  const InteractiveDanmaku._({
    required this.kind,
    required this.id,
    required this.mid,
    required this.title,
    required this.startMs,
    required this.durationMs,
    required this.position,
    required this.extra,
  });

  final InteractiveDanmakuKind kind;
  final String id;
  final int mid;
  final String title;
  final int startMs;
  final int durationMs;
  final Offset position;
  final Map<String, Object?> extra;
  int get endMs => startMs + durationMs;

  static List<InteractiveDanmaku> parse(Iterable<CommandDm> commands) {
    final cards = [
      for (final command in commands) ?_parse(command),
    ];
    return cards..sort((a, b) => a.startMs.compareTo(b.startMs));
  }

  static InteractiveDanmaku? _parse(CommandDm command) {
    final kind = switch (command.command.trim().toUpperCase()) {
      '#ATTENTION#' => InteractiveDanmakuKind.attention,
      '#UP#' => InteractiveDanmakuKind.uploader,
      '#LINK#' => InteractiveDanmakuKind.link,
      '#VOTE#' || 'VIDEO_VOTE_MSG' => InteractiveDanmakuKind.vote,
      '#RESERVE#' => InteractiveDanmakuKind.reserve,
      '#GRADE#' || 'GRADE_MSG' => InteractiveDanmakuKind.grade,
      '#GRADESUMMARY#' => InteractiveDanmakuKind.gradeSummary,
      _ => null,
    };
    if (kind == null || command.progress < 0) return null;

    Map<String, Object?> extra = const {};
    if (command.extra.isNotEmpty) {
      try {
        final decoded = jsonDecode(command.extra);
        if (decoded is Map<String, Object?>) extra = decoded;
      } on FormatException {
        return null;
      }
    }
    final id = command.idstr.isNotEmpty ? command.idstr : '${command.id}';
    final title = switch (kind) {
      .vote => text(extra['question']),
      .reserve || .grade || .gradeSummary => text(extra['msg']),
      .link when command.content.trim().isEmpty => text(extra['title']),
      _ => '',
    };
    final duration = integer(extra['duration']);
    final fallback = switch (kind) {
      .attention || .uploader => const Offset(.5, .72),
      _ => const Offset(.72, .72),
    };
    return InteractiveDanmaku._(
      kind: kind,
      id: id,
      mid: integer(extra['mid']) ?? command.mid.toInt(),
      title: title.isEmpty ? command.content.trim() : title,
      startMs: command.progress,
      durationMs: duration != null && duration > 0
          ? duration
          : kind == .vote
          ? 10000
          : 5000,
      position: Offset(
        _coordinate(extra['posX_2'], extra['posX'], 667) ?? fallback.dx,
        _coordinate(extra['posY_2'], extra['posY'], 375) ?? fallback.dy,
      ),
      extra: extra,
    );
  }

  static double? _coordinate(Object? percent, Object? legacy, int extent) {
    final normalized = number(percent);
    if (normalized != null && normalized >= 0 && normalized <= 100) {
      return normalized / 100;
    }
    final raw = number(legacy);
    if (raw != null && raw >= 0 && raw <= extent) return raw / extent;
    return null;
  }

  static double? number(Object? value) {
    final result = switch (value) {
      num value => value.toDouble(),
      String value => double.tryParse(value),
      _ => null,
    };
    return result?.isFinite == true ? result : null;
  }

  static int? integer(Object? value) => switch (value) {
    int value => value,
    num value when value.isFinite => value.toInt(),
    String value => int.tryParse(value),
    _ => null,
  };

  static String text(Object? value) => value is String ? value.trim() : '';

  static bool boolean(Object? value) => value == true || integer(value) == 1;

  int intValue(String key) => integer(extra[key]) ?? 0;
  double numberValue(String key) => number(extra[key]) ?? 0;
  String textValue(String key) => text(extra[key]);
  bool boolValue(String key) => boolean(extra[key]);
}
