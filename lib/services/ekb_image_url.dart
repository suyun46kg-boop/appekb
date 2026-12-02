/// Builds a Supabase Storage image-transform URL for listing card thumbs.
///
/// Converts
/// `https://ekbkyrgyz.site/storage/v1/object/public/<path>`
/// to
/// `https://ekbkyrgyz.site/storage/v1/render/image/public/<path>?width=…`
///
/// Non-storage URLs (external hosts, empty, already transformed) are returned
/// unchanged — except an existing render URL gets `width` applied/replaced.
String ekbStorageThumbUrl(String? url, {int width = 400}) {
  if (url == null) return '';
  final trimmed = url.trim();
  if (trimmed.isEmpty) return '';

  final uri = Uri.tryParse(trimmed);
  if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
    return trimmed;
  }

  final host = uri.host.toLowerCase();
  if (host != 'ekbkyrgyz.site' && host != 'www.ekbkyrgyz.site') {
    return trimmed;
  }

  final segments = uri.pathSegments;
  // Expect: storage / v1 / object|render / … / public / …
  if (segments.length < 5 || segments[0] != 'storage' || segments[1] != 'v1') {
    return trimmed;
  }

  final kind = segments[2];
  if (kind != 'object' && kind != 'render') {
    return trimmed;
  }

  // object/public/<path>  or  render/image/public/<path>
  late final List<String> newSegments;
  if (kind == 'object') {
    if (segments[3] != 'public') return trimmed;
    newSegments = [
      'storage',
      'v1',
      'render',
      'image',
      'public',
      ...segments.skip(4),
    ];
  } else {
    // render/image/public/<path>
    if (segments.length < 5 ||
        segments[3] != 'image' ||
        segments[4] != 'public') {
      return trimmed;
    }
    newSegments = segments;
  }

  final params = Map<String, String>.from(uri.queryParameters);
  params['width'] = '$width';

  return uri.replace(
    pathSegments: newSegments,
    queryParameters: params,
  ).toString();
}
