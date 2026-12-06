import 'dart:convert';

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/sponsor_block_api.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/models_new/sponsor_block/user_info.dart';
import 'package:PiliPlus/utils/accounts/account.dart' show NoAccount;
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kDebugMode;

/// https://github.com/hanydd/BilibiliSponsorBlock/wiki/API
abstract final class SponsorBlock {
  static final _options = Options(
    followRedirects: true,
    extra: const {'account': NoAccount()},
    // https://github.com/hanydd/BilibiliSponsorBlock/wiki/API#1-%E5%85%AC%E7%94%A8%E5%8F%82%E6%95%B0
    headers: kDebugMode
        ? null
        : {
            'origin': Constants.appName,
            'x-ext-version': BuildConfig.versionName,
          },
    validateStatus: (status) => true,
  );

  static Error _getErrMsg(Response res) {
    String statusMessage = switch (res.statusCode) {
      200 => '意料之外的响应',
      400 => '参数错误',
      403 => '被自动审核机制拒绝',
      404 => '未找到数据',
      409 => '重复提交',
      429 => '提交太快（触发速率控制）',
      500 => '服务器无法获取信息',
      -1 => res.data['message'].toString(), // DioException
      _ => res.statusMessage ?? res.statusCode.toString(),
    };
    if (res.statusCode != null && res.statusCode != -1) {
      final data = res.data;
      if (res.statusCode == 200 ||
          (data is String && data.isNotEmpty && data.length < 200)) {
        statusMessage = '$statusMessage：$data';
      }
    }
    return Error(statusMessage, code: res.statusCode);
  }

  static final _trailingSlashes = RegExp(r'/+$');

  static Future<LoadingState<T>> _request<T>(
    String path,
    LoadingState<T>? Function(Object?) decode, {
    String method = 'GET',
    Map<String, dynamic>? queryParameters,
    Object? data,
  }) async {
    final urls = {
      for (final server in [Pref.blockServer, ...Pref.blockFallbackServers])
        '${server.replaceFirst(_trailingSlashes, '')}/api/$path',
    };
    LoadingState<T> result = const Error('服务器地址为空');
    for (final url in urls) {
      final response = await Request().request(
        url,
        queryParameters: queryParameters,
        data: data,
        options: _options.copyWith(method: method),
      );
      if (response.statusCode == 200) {
        try {
          final decoded = decode(response.data);
          if (decoded != null) return decoded;
        } on TypeError {
          // A server may respond with data that does not match the API schema.
        } on FormatException {
          // Try the next address if the response cannot be decoded.
        }
      }
      result = _getErrMsg(response);
    }
    return result;
  }

  static LoadingState<List<SegmentItemModel>>? _decodeSegments(Object? data) =>
      data is List
      ? Success(data.map((item) => SegmentItemModel.fromJson(item)).toList())
      : null;

  static LoadingState<void> _emptySuccess(Object? _) => const Success(null);

  static Future<LoadingState<List<SegmentItemModel>>> getSkipSegments({
    required String bvid,
    required int cid,
  }) => _request(
    SponsorBlockApi.skipSegments,
    _decodeSegments,
    queryParameters: {'videoID': bvid, 'cid': cid},
  );

  static Future<LoadingState<void>> voteOnSponsorTime({
    required String uuid,
    int? type,
    SegmentType? category,
  }) {
    assert((type == null) != (category == null));
    return _request(
      SponsorBlockApi.voteOnSponsorTime,
      _emptySuccess,
      method: 'POST',
      queryParameters: {
        'UUID': uuid,
        'type': ?type,
        'category': ?category?.name,
        'userID': Pref.blockUserID,
      },
    );
  }

  static Future<LoadingState<void>> viewedVideoSponsorTime(String uuid) =>
      _request(
        SponsorBlockApi.viewedVideoSponsorTime,
        _emptySuccess,
        method: 'POST',
        data: {'UUID': uuid},
      );

  static Future<LoadingState<void>> uptimeStatus() => _request(
    SponsorBlockApi.uptimeStatus,
    (data) => data is String && Utils.isStringNumeric(data)
        ? const Success(null)
        : null,
  );

  static Future<LoadingState<UserInfo>> userInfo(
    List<String> query, {
    String? userId,
  }) => _request(
    SponsorBlockApi.userInfo,
    (data) =>
        data is Map<String, dynamic> ? Success(UserInfo.fromJson(data)) : null,
    queryParameters: {
      'userID': userId ?? Pref.blockUserID,
      'values': jsonEncode(query),
    },
  );

  static Future<LoadingState<List<SegmentItemModel>>> postSkipSegments({
    required String bvid,
    required int cid,
    required double videoDuration,
    required List<PostSegmentModel> segments,
  }) => _request(
    SponsorBlockApi.skipSegments,
    _decodeSegments,
    method: 'POST',
    data: {
      'videoID': bvid,
      'cid': cid.toString(),
      'userID': Pref.blockUserID,
      'userAgent': kDebugMode
          ? Constants.userAgent
          : '${Constants.appName}/${BuildConfig.versionName}',
      'videoDuration': videoDuration,
      'segments': segments
          .map(
            (item) => {
              'segment': [item.segment.first, item.segment.second],
              'category': item.category.name,
              'actionType': item.actionType.name,
            },
          )
          .toList(),
    },
  );

  static LoadingState<String>? _decodePortVideo(Object? data) {
    if (data case {'ytbID': final String ytbId}) return Success(ytbId);
    return null;
  }

  /// {
  ///   "bvID": string,     // B站视频BVID
  ///   "cid": string,      // 视频CID
  ///   "ytbID": string,    // YouTube视频ID
  ///   "UUID": string,     // 绑定记录的UUID（不是视频中片段的UUID，是绑定记录本身的UUID）
  ///   "votes": int,       // 绑定记录的投票数
  ///   "locked": int,      // 绑定记录是否锁定
  /// }
  /// TODO: show port video info dialog
  static Future<LoadingState<String>> getPortVideo({
    required String bvid,
    required int cid,
  }) => _request(
    SponsorBlockApi.portVideo,
    _decodePortVideo,
    queryParameters: {'videoID': bvid, 'cid': cid.toString()},
  );

  static Future<LoadingState<String>> postPortVideo({
    required String bvid,
    required int cid,
    required String ytbId,
    required int videoDuration,
  }) => _request(
    SponsorBlockApi.portVideo,
    _decodePortVideo,
    method: 'POST',
    data: {
      'bvID': bvid,
      'cid': cid.toString(),
      'ytbID': ytbId,
      'userID': Pref.blockUserID,
      'biliDuration': videoDuration,
    },
  );
}
