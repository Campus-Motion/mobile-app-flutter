import 'dart:io';

/// Returns true when [error] is a `dart:io` network or transport failure.
bool isIoNetworkError(Object error) =>
    error is SocketException || error is HttpException || error is TlsException;
