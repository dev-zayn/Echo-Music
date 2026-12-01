import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// A short, readable message for an error shown on a screen, instead of the
/// raw `DioException [connection error]: … SocketException: …` text. The
/// full error still goes to the debug log.
String describeError(Object error) {
  debugPrint('Load error: $error');
  if (error is DioException) {
    final status = error.response?.statusCode;
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return "YouTube Music didn't respond in time. Check your connection "
            'and try again.';
      case DioExceptionType.badResponse:
        if (status == 429) {
          return 'YouTube Music is limiting requests right now. Try again in '
              'a minute.';
        }
        return 'YouTube Music returned an error'
            '${status != null ? ' (HTTP $status)' : ''}. Try again.';
      case DioExceptionType.badCertificate:
        return "Couldn't make a secure connection to YouTube Music. Something "
            'on this network is intercepting it.';
      case DioExceptionType.cancel:
        return 'The request was cancelled.';
      case DioExceptionType.connectionError:
      case DioExceptionType.unknown:
        final inner = error.error;
        if (inner is SocketException || inner is HandshakeException) {
          return _describeSocket(inner.toString());
        }
        return _describeSocket(error.message ?? '$error');
    }
  }
  if (error is SocketException || error is HandshakeException) {
    return _describeSocket(error.toString());
  }
  final text = '$error';
  return text.startsWith('Exception: ') ? text.substring(11) : text;
}

String _describeSocket(String raw) {
  final lower = raw.toLowerCase();
  if (lower.contains('failed host lookup') ||
      lower.contains('nodename nor servname') ||
      lower.contains('network is unreachable') ||
      lower.contains('no address associated')) {
    return 'No internet connection. Check your network and try again.';
  }
  if (lower.contains('connection reset') ||
      lower.contains('handshake') ||
      lower.contains('connection terminated')) {
    return "Couldn't reach YouTube Music: the connection was reset. This "
        'network may be blocking YouTube; try another network or a VPN.';
  }
  if (lower.contains('connection refused') || lower.contains('timed out')) {
    return "Couldn't reach YouTube Music. Check your connection and try "
        'again.';
  }
  return "Couldn't reach YouTube Music. Check your connection and try again.";
}
