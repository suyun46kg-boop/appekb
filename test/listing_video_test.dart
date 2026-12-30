import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ekbkyrgyzdar/components/ekb_play_badge.dart';
import 'package:ekbkyrgyzdar/services/ekb_image_url.dart';
import 'package:ekbkyrgyzdar/services/listing_photos.dart';
import 'package:ekbkyrgyzdar/services/listing_video.dart';

void main() {
  test('no video keeps photo order', () {
    expect(
      listingMediaSequence(photos: ['a', 'b'], video: '  '),
      [
        (url: 'a', isVideo: false),
        (url: 'b', isVideo: false),
      ],
    );
  });

  test('video goes first', () {
    expect(
      listingMediaSequence(photos: ['cover', 'b'], video: 'clip'),
      [
        (url: 'clip', isVideo: true),
        (url: 'cover', isVideo: false),
        (url: 'b', isVideo: false),
      ],
    );
  });

  test('video alone when there are no photos', () {
    expect(
      listingMediaSequence(photos: const [], video: 'clip'),
      [(url: 'clip', isVideo: true)],
    );
  });

  test('poster is recognised by its name, also as a thumbnail', () {
    const video = 'https://ekbkyrgyz.site/storage/v1/object/public/images/a/1.mp4';
    final poster = listingVideoPosterUrl(video);
    expect(poster, '$video.jpg');
    expect(isListingVideoPoster(poster), isTrue);
    expect(isListingVideoPoster(ekbStorageThumbUrl(poster)), isTrue);
    expect(isListingVideoPoster('https://x/a.jpg'), isFalse);
    expect(isListingVideoPoster(null), isFalse);
    expect(listingVideoPosterUrl(' '), '');
  });

  test('poster is not one of the seller photos', () {
    expect(listingPhotoUrls('x/1.mp4.jpg', ['a', 'b']), ['a', 'b']);
    expect(listingPhotoUrls('x/1.mov.jpg', null), isEmpty);
  });

  testWidgets('play badge only over a video cover', (tester) async {
    Future<void> show(String url) => tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: EkbVideoCover(imageUrl: url, child: const SizedBox()),
          ),
        );
    await show('x/1.mp4.jpg');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await show('x/1.jpg');
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  test('small 720p mp4 is not compressed again', () {
    expect(
      listingVideoShouldCompress(
        bytes: 6 * 1024 * 1024,
        path: 'clip.mp4',
        width: 1280,
        height: 720,
      ),
      isFalse,
    );
  });

  test('mov, large file or 4K need compression', () {
    expect(
      listingVideoShouldCompress(
        bytes: 4 * 1024 * 1024,
        path: 'clip.mov',
        width: 1280,
        height: 720,
      ),
      isTrue,
    );
    expect(
      listingVideoShouldCompress(
        bytes: 20 * 1024 * 1024,
        path: 'clip.mp4',
        width: 1280,
        height: 720,
      ),
      isTrue,
    );
    expect(
      listingVideoShouldCompress(
        bytes: 6 * 1024 * 1024,
        path: 'clip.mp4',
        width: 3840,
        height: 2160,
      ),
      isTrue,
    );
  });
}
