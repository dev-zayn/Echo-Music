import 'dart:io';

import 'package:dio/dio.dart';
import 'package:echo_music/core/errors.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _dio(
  DioExceptionType type, {
  Object? error,
  int? status,
}) {
  final options = RequestOptions(path: '/youtubei/v1/browse');
  return DioException(
    requestOptions: options,
    type: type,
    error: error,
    response: status == null
        ? null
        : Response(requestOptions: options, statusCode: status),
  );
}

void main() {
  test('a reset connection says the network may be blocking YouTube', () {
    final msg = describeError(
      _dio(
        DioExceptionType.connectionError,
        error: const SocketException(
          'Connection reset by peer',
          osError: OSError('Connection reset by peer', 54),
        ),
      ),
    );
    expect(msg, contains('connection was reset'));
    expect(msg, isNot(contains('DioException')));
    expect(msg, isNot(contains('SocketException')));
  });

  test('a failed DNS lookup says there is no internet', () {
    final msg = describeError(
      _dio(
        DioExceptionType.connectionError,
        error: const SocketException(
          "Failed host lookup: 'music.youtube.com'",
        ),
      ),
    );
    expect(msg, startsWith('No internet connection'));
  });

  test('timeouts and HTTP errors', () {
    expect(
      describeError(_dio(DioExceptionType.receiveTimeout)),
      contains("didn't respond in time"),
    );
    expect(
      describeError(_dio(DioExceptionType.badResponse, status: 429)),
      contains('limiting requests'),
    );
    expect(
      describeError(_dio(DioExceptionType.badResponse, status: 500)),
      contains('HTTP 500'),
    );
  });

  test('other errors keep their text without the Exception prefix', () {
    expect(describeError(Exception('Album not found')), 'Album not found');
    expect(describeError(StateError('bad')), 'Bad state: bad');
  });
}
