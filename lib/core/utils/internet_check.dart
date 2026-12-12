import 'dart:io';

/// Checks that the app can reach the internet, rather than only checking for
/// a connected Wi-Fi or mobile network.
class InternetCheck {
  static Future<bool> hasInternetConnection() async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 4);

    try {
      final request = await client
          .getUrl(Uri.https('www.google.com', '/generate_204'))
          .timeout(const Duration(seconds: 4));
      request.followRedirects = false;
      final response = await request.close().timeout(
            const Duration(seconds: 4),
          );
      await response.drain<void>();
      // This endpoint returns 204 when reachable. A redirect or HTML response
      // can be a captive portal, which does not provide working internet yet.
      return response.statusCode == HttpStatus.noContent;
    } catch (_) {
      return false;
    } finally {
      client.close(force: true);
    }
  }
}
