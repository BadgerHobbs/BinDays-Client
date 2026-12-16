import 'dart:convert';
import 'dart:io';

import 'package:bindays_client/client.dart';
import 'package:dio/io.dart';
import 'package:test/test.dart';

/// Covers the fallback to the standard `dart:io` transport when the
/// libcurl-impersonate native library can't be loaded, as on an Android ABI
/// the library isn't built for.
void main() {
  late Directory tempDir;
  late String unloadableLibrary;
  late HttpServer server;

  setUp(() async {
    // An existing file that isn't a shared library, so resolveLibraryPath
    // accepts it but DynamicLibrary.open fails, whatever is installed locally.
    tempDir = await Directory.systemTemp.createTemp('bindays_client_test');
    unloadableLibrary = '${tempDir.path}${Platform.pathSeparator}not-a-library';
    await File(unloadableLibrary).writeAsString('not a shared library');

    // A local stand-in for the BinDays API's /collectors endpoint.
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode([
          {
            'name': 'Test Council',
            'websiteUrl': 'https://www.example.gov.uk',
            'govUkId': 'test-council',
            'govUkUrl': 'https://www.gov.uk/find-local-council/test-council',
            'version': 1,
          },
        ]))
        ..close();
    });
  });

  tearDown(() async {
    await server.close(force: true);
    await tempDir.delete(recursive: true);
  });

  Uri serverUrl() => Uri.parse('http://${server.address.host}:${server.port}');

  test('falls back to the standard transport when the library fails to load',
      () {
    final client = Client(
      serverUrl(),
      impersonateLibraryPath: unloadableLibrary,
    );

    expect(client.isUsingFallbackTransport, isTrue);
    expect(client.impersonateLoadError, isA<ArgumentError>());
    expect(client.httpClient.httpClientAdapter, isA<IOHttpClientAdapter>());
  });

  test('requests still reach the API over the fallback transport', () async {
    final client = Client(
      serverUrl(),
      impersonateLibraryPath: unloadableLibrary,
    );

    final collectors = await client.getCollectors();

    expect(client.isUsingFallbackTransport, isTrue);
    expect(collectors.single.name, 'Test Council');
  });

  test('does not report a fallback when impersonation is turned off', () {
    final client = Client(serverUrl(), impersonate: false);

    expect(client.isUsingFallbackTransport, isFalse);
    expect(client.impersonateLoadError, isNull);
    expect(client.httpClient.httpClientAdapter, isA<IOHttpClientAdapter>());
  });
}
