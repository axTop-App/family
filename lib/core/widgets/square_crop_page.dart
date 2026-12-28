import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../images/square_photo.dart';

/// Lets the person choose the square part of [image] that becomes a
/// photo: they move the picture and enlarge it, with two fingers or with
/// the slider. A circle shows what is seen of the photo where it stands
/// round.
///
/// Closes with the part, in pixels of [image], or with nothing where the
/// person goes back.
class SquareCropPage extends StatefulWidget {
  const SquareCropPage({super.key, required this.image});

  final ui.Image image;

  @override
  State<SquareCropPage> createState() => _SquareCropPageState();
}

class _SquareCropPageState extends State<SquareCropPage> {
  /// A handle of its own: the page still draws while it closes, when
  /// whoever opened it may have disposed of theirs.
  late final ui.Image _image = widget.image.clone();

  late double _zoom = 1;

  /// The point of the picture in the middle of the square.
  late Offset _center = Offset(_width / 2, _height / 2);

  /// The zoom at which the gesture at work began.
  double _zoomBefore = 1;

  double get _width => _image.width.toDouble();
  double get _height => _image.height.toDouble();

  Rect get _crop => squareCropOf(
    width: _width,
    height: _height,
    zoom: _zoom,
    center: _center,
  );

  @override
  void dispose() {
    _image.dispose();
    super.dispose();
  }

  void _show({required double zoom, required Offset center}) {
    final fitted = zoom.clamp(1.0, squareCropMaxZoom).toDouble();
    final crop = squareCropOf(
      width: _width,
      height: _height,
      zoom: fitted,
      center: center,
    );
    setState(() {
      _zoom = fitted;
      _center = crop.center;
    });
  }

  void _move(ScaleUpdateDetails details, double side) {
    final before = _crop;
    final zoom = (_zoomBefore * details.scale)
        .clamp(1.0, squareCropMaxZoom)
        .toDouble();
    final shown = math.min(_width, _height) / zoom;
    // What was under the fingers a moment ago stays under them. Step by
    // step, because a gesture only tells where it is once it has moved.
    final held =
        before.topLeft +
        (details.localFocalPoint - details.focalPointDelta) *
            (before.width / side);
    final corner = held - details.localFocalPoint * (shown / side);
    _show(zoom: zoom, center: corner + Offset(shown / 2, shown / 2));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l.photoCropTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(_crop),
            child: Text(l.photoCropConfirm),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final side = math.min(box.maxWidth, box.maxHeight);
                  if (side <= 0) return const SizedBox.shrink();
                  return Center(
                    child: SizedBox.square(
                      dimension: side,
                      child: Semantics(
                        image: true,
                        label: l.photoCropTitle,
                        child: GestureDetector(
                          key: const Key('crop-area'),
                          behavior: HitTestBehavior.opaque,
                          onScaleStart: (_) => _zoomBefore = _zoom,
                          onScaleUpdate: (details) => _move(details, side),
                          child: ClipRect(
                            child: CustomPaint(
                              painter: _CropPainter(_image, _crop),
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                l.photoCropHint,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
              child: Row(
                children: [
                  Text(l.photoCropZoom, style: theme.textTheme.bodyMedium),
                  Expanded(
                    child: Slider(
                      min: 1,
                      max: squareCropMaxZoom,
                      value: _zoom,
                      label: l.photoCropZoom,
                      onChanged: (zoom) => _show(zoom: zoom, center: _center),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropPainter extends CustomPainter {
  const _CropPainter(this.image, this.crop);

  final ui.Image image;
  final Rect crop;

  @override
  void paint(Canvas canvas, Size size) {
    final whole = Offset.zero & size;
    canvas
      ..drawRect(whole, Paint()..color = const Color(0xFFFFFFFF))
      ..drawImageRect(
        image,
        crop,
        whole,
        Paint()..filterQuality = FilterQuality.medium,
      )
      // Darker outside the circle the photo is later seen in.
      ..drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(whole)
          ..addOval(whole),
        Paint()..color = const Color(0x8A000000),
      );
  }

  @override
  bool shouldRepaint(_CropPainter old) =>
      old.crop != crop || !identical(old.image, image);
}
