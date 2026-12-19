import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

const avatarSide = 512;

/// A picked photo as an upright square PNG. The server drops the photo's
/// rotation tag, so the rotation has to be applied to the pixels here.
/// Throws if the bytes are not a picture.
Future<Uint8List> prepareAvatar(Uint8List original) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(original);
  // Decode only as large as needed: camera photos are huge.
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) => w <= h
        ? ui.TargetImageSize(width: min(w, avatarSide))
        : ui.TargetImageSize(height: min(h, avatarSide)),
  );
  final source = (await codec.getNextFrame()).image;
  final side = min(source.width, source.height).toDouble();
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    source,
    ui.Rect.fromLTWH(
        (source.width - side) / 2, (source.height - side) / 2, side, side),
    ui.Rect.fromLTWH(0, 0, side, side),
    ui.Paint(),
  );
  final square =
      await recorder.endRecording().toImage(side.toInt(), side.toInt());
  final png = await square.toByteData(format: ui.ImageByteFormat.png);
  source.dispose();
  square.dispose();
  codec.dispose();
  return png!.buffer.asUint8List();
}
