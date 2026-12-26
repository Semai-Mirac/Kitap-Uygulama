class BooksApiException implements Exception {
  final String message;
  final int? statusCode;

  const BooksApiException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class SocialException implements Exception {
  final String message;
  const SocialException(this.message);

  @override
  String toString() => message;
}

class AccountDeletionException implements Exception {
  final String message;
  final bool cancelled;

  const AccountDeletionException(this.message, {this.cancelled = false});

  @override
  String toString() => message;
}

String truncateText(String input, int maxLen) {
  if (input.length <= maxLen) return input;
  return input.substring(0, maxLen);
}
