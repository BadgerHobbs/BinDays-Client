// External Imports
import 'dart:io';
import 'package:dio/io.dart';
import 'package:dio/dio.dart' as dio;
import 'package:bindays_client/extensions/dio_response_extension.dart';

// Internal Imports
import 'package:bindays_client/src/transport/impersonate_adapter.dart';
import 'package:bindays_client/src/transport/profiles.dart';
import 'package:bindays_client/extensions/uri_extension.dart';
import 'package:bindays_client/models/address.dart';
import 'package:bindays_client/models/bin_day.dart';
import 'package:bindays_client/models/bin_days_result.dart';
import 'package:bindays_client/models/client_side_request.dart';
import 'package:bindays_client/models/client_side_response.dart';
import 'package:bindays_client/models/collector.dart';
import 'package:bindays_client/models/get_addresses_response.dart';
import 'package:bindays_client/models/get_bin_days_response.dart';
import 'package:bindays_client/models/get_collector_response.dart';

/// A client for interacting with the BinDays API.
///
/// This class provides methods for retrieving collectors, addresses, and bin days
/// from the BinDays API. It handles multi-step requests indicated by the API.
class Client {
  /// The base URL of the BinDays API.
  final Uri baseUrl;

  /// The HTTP client used for making requests.
  late dio.Dio httpClient;

  /// Creates a new BinDays API client.
  ///
  /// Requires the API [baseUrl] (e.g. "http://localhost:5042/api").
  ///
  /// By default ([impersonate] true) requests go through [ImpersonateAdapter]
  /// (libcurl-impersonate via dart:ffi), reproducing a real Chrome ([target],
  /// default chrome146) TLS ClientHello (JA3/JA4) and HTTP/2 fingerprint. This
  /// is required for councils behind a Cloudflare TLS-fingerprint challenge
  /// (e.g. Sunderland) and — with certificate validation disabled — also
  /// tolerates the incomplete certificate chains some councils and the BinDays
  /// API serve (e.g. West Devon). It is the same transport the BinDays-API
  /// integration tests use, so the client and tests share one code path.
  ///
  /// If the native library can't be loaded (for example on a device whose CPU
  /// architecture it isn't built for), the client falls back to the standard
  /// `dart:io` transport rather than failing every request, and records why in
  /// [impersonateLoadError]. Councils that check the TLS fingerprint will be
  /// blocked, but the BinDays API and most councils still work.
  /// [impersonateLibraryPath] overrides where the library is loaded from (see
  /// [ImpersonateAdapter]).
  ///
  /// Set [impersonate] to false to fall back to the standard `dart:io`
  /// transport (with certificate validation disabled) — used by the test
  /// harness for hosts that must not be impersonated.
  ///
  /// An optional [httpClient] instance can be provided. If not provided, a
  /// default [dio.Dio] instance will be created. The caller is responsible
  /// for managing the lifecycle of the [httpClient] (including closing it)
  /// if they provide it.
  Client(
    this.baseUrl, {
    dio.Dio? httpClient,
    bool impersonate = true,
    ImpersonateTarget target = ImpersonateTarget.chrome146,
    String? impersonateLibraryPath,
  }) {
    this.httpClient = httpClient ?? dio.Dio();

    this.httpClient.httpClientAdapter = impersonate
        ? _impersonateAdapterOrFallback(target, impersonateLibraryPath)
        : _certBypassAdapter();
  }

  /// Why the impersonate transport was requested but couldn't be loaded, or
  /// null if it is in use (or [impersonate] was false).
  ///
  /// When this is set, requests are going through the standard `dart:io`
  /// transport instead, so councils that check the TLS fingerprint will fail.
  Object? impersonateLoadError;

  /// Whether the client fell back to the standard `dart:io` transport because
  /// the impersonate transport couldn't be loaded. See [impersonateLoadError].
  bool get isUsingFallbackTransport => impersonateLoadError != null;

  /// Builds the [ImpersonateAdapter], or the standard adapter if the native
  /// library fails to load (the adapter opens it in its constructor).
  dio.HttpClientAdapter _impersonateAdapterOrFallback(
    ImpersonateTarget target,
    String? libraryPath,
  ) {
    try {
      return ImpersonateAdapter(
        target: target,
        libraryPath: libraryPath,
        validateCertificates: false,
      );
    } catch (error) {
      // DynamicLibrary.open and symbol lookups throw ArgumentError (an Error,
      // not an Exception), so catch everything: any failure here should leave
      // the client usable over the standard transport.
      impersonateLoadError = error;
      print(
        'bindays_client: libcurl-impersonate failed to load, so requests will '
        'use the standard dart:io transport (councils that check the TLS '
        'fingerprint will fail): $error',
      );
      return _certBypassAdapter();
    }
  }

  /// The standard `dart:io` adapter with certificate validation disabled.
  ///
  /// Bypasses SSL validation to tolerate "CERTIFICATE_VERIFY_FAILED" from
  /// servers with a misconfigured (missing intermediate) certificate chain,
  /// which breaks the handshake on mobile devices that don't perform AIA
  /// fetching.
  static IOHttpClientAdapter _certBypassAdapter() => IOHttpClientAdapter(
        createHttpClient: () {
          final HttpClient client = HttpClient();
          client.badCertificateCallback =
              ((X509Certificate cert, String host, int port) => true);

          return client;
        },
      );

  /// Retrieves a list of all [Collector]s.
  ///
  /// Returns a list of [Collector] objects.
  /// Throws an [Exception] if the request fails or no collectors are found.
  Future<List<Collector>> getCollectors() async {
    final url = baseUrl.add('/collectors');

    // Get collectors from API endpoint
    final response = await httpClient.getUri(url);

    // Validate response status, throws if not successful
    response.isSuccessStatusCode();

    // Parse and return response
    final responseJson = response.data;

    List<Collector> collectors = [];
    for (dynamic collectorJson in responseJson) {
      collectors.add(Collector.fromJson(collectorJson));
    }

    return collectors;
  }

  /// Retrieves a [Collector] for a given postcode.
  ///
  /// [postcode] The postcode to search for.
  ///
  /// Returns a [Collector] object.
  /// Throws an [Exception] if the request fails or no collector is found.
  Future<Collector> getCollector(String postcode) async {
    final url = baseUrl
        .add('/collector')
        .replace(queryParameters: {"postcode": postcode});

    return await _fetchData<Collector, GetCollectorResponse>(
      url: url,
      responseParser: (json) => GetCollectorResponse.fromJson(json),
      dataExtractor: (response) => response.collector,
      nextRequestExtractor: (response) => response.nextClientSideRequest,
      errorMessage: "No collector found for postcode '$postcode'.",
    );
  }

  /// Retrieves a list of [Address] for a given postcode.
  ///
  /// [postcode] The postcode to search for.
  /// [collector] The collector for the postcode.
  ///
  /// Returns a list of [Address] objects.
  /// Throws an [Exception] if the request fails or no addresses are found.
  Future<List<Address>> getAddresses(
    Collector collector,
    String postcode,
  ) async {
    final url = baseUrl
        .add('${collector.govUkId}/addresses')
        .replace(queryParameters: {"postcode": postcode});

    return await _fetchData<List<Address>, GetAddressesResponse>(
      url: url,
      responseParser: (json) => GetAddressesResponse.fromJson(json),
      dataExtractor: (response) => response.addresses,
      nextRequestExtractor: (response) => response.nextClientSideRequest,
      errorMessage: "No addresses found for postcode '$postcode'.",
    );
  }

  /// Retrieves a list of [BinDay] for a given [Collector] and [Address].
  ///
  /// [collector] The collector for the address.
  /// [address] The address to search for.
  ///
  /// Returns a list of [BinDay] objects.
  /// Throws an [Exception] if the request fails or no bin days are found.
  Future<List<BinDay>> getBinDays(Collector collector, Address address) async {
    final result = await getBinDaysResult(collector, address);
    return result.binDays;
  }

  /// Retrieves the bin days for a given address, with any notices the council
  /// publishes about its collections (e.g. Christmas and New Year changes) and
  /// the collector's current preview date.
  ///
  /// [collector] The collector for the address.
  /// [address] The address to search for.
  ///
  /// Returns a [BinDaysResult] with the bin days, notices and preview date.
  /// Throws an [Exception] if the request fails or no bin days are found.
  Future<BinDaysResult> getBinDaysResult(
    Collector collector,
    Address address,
  ) async {
    final url = baseUrl
        .add("/${collector.govUkId}/bin-days")
        .replace(
          queryParameters: {
            "postcode": address.postcode!,
            "uid": address.uid!,
            "version": collector.version.toString(),
          },
        );

    // For verbose error message
    final addressString = _formatAddress(address);

    return await _fetchData<BinDaysResult, GetBinDaysResponse>(
      url: url,
      responseParser: (json) => GetBinDaysResponse.fromJson(json),
      dataExtractor:
          (response) =>
              response.binDays == null
                  ? null
                  : BinDaysResult(
                    binDays: response.binDays!,
                    notices: response.notices ?? const [],
                    previewUntil: response.previewUntil,
                  ),
      nextRequestExtractor: (response) => response.nextClientSideRequest,
      errorMessage:
          "No bin days found for collector '${collector.name}' and address '$addressString'.",
    );
  }

  /// Generic function to fetch data from the API, handling multi-step requests.
  ///
  /// [url] The initial URL to fetch data from.
  /// [responseParser] Parses the JSON response into a response object [R].
  /// [dataExtractor] Extracts the desired data [T] from the response object [R].
  /// [nextRequestExtractor] Extracts the optional [ClientSideRequest] for the next step.
  /// [errorMessage] Base error message if no data or next step is provided by the API.
  ///
  /// Returns the extracted data of type [T].
  Future<T> _fetchData<T, R>({
    required Uri url,
    required R Function(dynamic json) responseParser,
    required T? Function(R response) dataExtractor,
    required ClientSideRequest? Function(R response) nextRequestExtractor,
    required String errorMessage,
  }) async {
    // Result from the previous client-side request, if any.
    ClientSideResponse? clientSideResponse;

    while (true) {
      // Prepare body for the main API request. It includes the result
      // of the previous client-side request, if one was performed.
      dynamic requestBody;
      if (clientSideResponse != null) {
        requestBody = clientSideResponse.toJson();
      }

      // Make the main POST request to our API endpoint
      final response = await httpClient.postUri(
        url,
        data: requestBody,
        options: dio.Options(contentType: 'application/json'),
      );

      // Validate response status, throws if not successful
      response.isSuccessStatusCode();

      // Parse the main response
      final parsedResponse = responseParser(response.data);

      // Try to extract the final data
      final data = dataExtractor(parsedResponse);
      if (data != null) {
        // Data successfully retrieved, return it.
        return data;
      }

      // If no data, check if there's a next step (client-side request)
      final nextRequest = nextRequestExtractor(parsedResponse);
      if (nextRequest != null) {
        // Perform the client-side request required by the API
        clientSideResponse = await sendClientSideRequest(
          nextRequest,
          validateStatus: false,
        );
        // Continue the loop to send the clientSideResponse back to the main API
      } else {
        // No data and no next step instruction, throw an error.
        throw Exception(errorMessage);
      }
    }
  }

  /// Sends a client-side request as instructed by the main API.
  ///
  /// [request] The client-side request details provided by the main API.
  /// [validateStatus] If true (default), throws on HTTP status codes > 399.
  ///
  /// Returns a [ClientSideResponse] parsed from the response.
  Future<ClientSideResponse> sendClientSideRequest(
    ClientSideRequest request, {
    bool validateStatus = true,
  }) async {
    // Send request
    var response = await httpClient.request(
      request.url,
      data: request.body,
      options: dio.Options(
        method: request.method,
        headers: request.headers,
        followRedirects: request.options.followRedirects,
        validateStatus: (status) => true,
        responseType: dio.ResponseType.plain,
      ),
    );

    // Handle any POST request redirects
    if (request.options.followRedirects) {
      response = await _handleRedirect(response, request);
    }

    // Validate response status, throws if not successful
    if (validateStatus) {
      response.isSuccessStatusCode();
    }

    // Create response object
    var clientSideResponse = ClientSideResponse(
      requestId: request.requestId,
      statusCode: response.statusCode ?? 0,
      headers: response.headers.map.map((key, value) {
        // Flatten the list of strings to a single string, comma-separated
        final headerValue = value.join(',');
        return MapEntry(key, headerValue);
      }),
      content: response.data.toString(),
      reasonPhrase: response.statusMessage ?? "",
      options: request.options,
    );

    return clientSideResponse;
  }

  /// Formats an [Address] into a string representation.
  ///
  /// [address] The address to format.
  ///
  /// Returns a string representation of the address, with non-null and
  /// non-empty parts joined by commas.
  String _formatAddress(Address address) {
    final addressParts = [
      address.property,
      address.street,
      address.town,
      address.postcode,
      address.uid,
    ];

    final filteredAddressParts = addressParts.where(
      (part) => part != null && part.trim().isNotEmpty,
    );

    return filteredAddressParts.join(", ");
  }

  /// Handles HTTP redirects (301 and 302) for POST requests to GET requests.
  ///
  /// This is necessary because Dio's `followRedirects` option does not
  /// automatically handle redirects for POST requests by performing a GET
  /// request to the new location.
  ///
  /// See documentation:
  /// https://api.flutter.dev/flutter/dart-io/HttpClientRequest/followRedirects.html
  ///
  /// [response] The original HTTP response.
  /// [request] The original client-side request that led to this response.
  ///
  /// Returns the response from the redirected request if a redirect occurred
  /// and was handled, otherwise returns the original response.
  Future<dio.Response<dynamic>> _handleRedirect(
    dio.Response<dynamic> response,
    ClientSideRequest request,
  ) async {
    // Return original response if not POST request
    if (response.requestOptions.method != 'POST') {
      return response;
    }

    // Return original response if status code is not redirect (301, 302)
    if (![301, 302].contains(response.statusCode)) {
      return response;
    }

    // Get location from response header, return if does not exist
    final location = response.headers.value('location');
    if (location == null) {
      return response;
    }

    // Parse location, converting to absolute if relative
    var redirectUri = Uri.tryParse(location);
    if (redirectUri == null) {
      return response;
    } else if (!redirectUri.isAbsolute) {
      redirectUri = response.requestOptions.uri.resolveUri(redirectUri);
    }

    // Send redirected GET request, using original request headers
    var redirectResponse = await httpClient.getUri(
      redirectUri,
      options: dio.Options(
        headers: request.headers,
        followRedirects: request.options.followRedirects,
        validateStatus: (status) => true,
      ),
    );

    return redirectResponse;
  }
}
