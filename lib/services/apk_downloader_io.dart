
import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

Future<void> downloadAndOpenApk(String url) async {
  final uri = Uri.parse(url);

  if (uri.scheme != 'https') {
    throw Exception('The APK download link must use HTTPS.');
  }

  final directory = await getTemporaryDirectory();
  final file = File(
    '${directory.path}/statistics_attendance_update.apk',
  );

  final client = HttpClient();

  try {
    var currentUri = uri;
    HttpClientResponse? response;
    var completed = false;

    // Follow GitHub download redirects.
    for (var i = 0; i < 5; i++) {
      final request = await client.getUrl(currentUri);
      request.followRedirects = false;

      final currentResponse = await request.close();

      if ([301, 302, 303, 307, 308]
          .contains(currentResponse.statusCode)) {
        final location = currentResponse.headers.value(
          HttpHeaders.locationHeader,
        );

        await currentResponse.drain();

        if (location == null || location.isEmpty) {
          throw Exception('APK redirect URL is missing.');
        }

        currentUri = currentUri.resolve(location);

        if (currentUri.scheme != 'https') {
          throw Exception('APK redirect must use HTTPS.');
        }

        continue;
      }

      response = currentResponse;
      completed = true;
      break;
    }

    if (!completed || response == null) {
      throw Exception('Too many APK download redirects.');
    }

    if (response.statusCode != 200) {
      await response.drain();
      throw Exception(
        'APK download failed. HTTP ${response.statusCode}',
      );
    }

    await file.writeAsBytes(
      await response.fold<List<int>>(
        <int>[],
        (bytes, chunk) => bytes..addAll(chunk),
      ),
      flush: true,
    );

    if (!await file.exists() || await file.length() == 0) {
      throw Exception('The downloaded APK is empty.');
    }

    final result = await OpenFilex.open(
      file.path,
      type: 'application/vnd.android.package-archive',
    );

    if (result.type != ResultType.done) {
      throw Exception(
        'Could not open the APK installer: ${result.message}',
      );
    }
  } finally {
    client.close(force: true);
  }
}

