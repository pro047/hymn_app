import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hymn_app/models/score_item.dart';
import 'package:hymn_app/services/screen_awake.dart';
import 'package:hymn_app/theme/app_theme.dart';
import 'package:hymn_app/widgets/score_cached_image.dart';
import 'package:hymn_app/widgets/score_row.dart';

/// Its own type so that the update check can tell a score is open.
class ScorePagerRoute extends MaterialPageRoute<void> {
  ScorePagerRoute({
    required List<ScoreItem> items,
    required int initialIndex,
    Future<List<ScoreItem>?> Function()? onReload,
  }) : super(
          builder: (_) => ScorePagerScreen(
            items: items,
            initialIndex: initialIndex,
            onReload: onReload,
          ),
        );
}

class ScorePagerScreen extends StatefulWidget {
  final List<ScoreItem> items;
  final int initialIndex;

  /// Loads the list again for new image urls. Null when that failed.
  final Future<List<ScoreItem>?> Function()? onReload;

  const ScorePagerScreen({
    super.key,
    required this.items,
    required this.initialIndex,
    this.onReload,
  });

  @override
  State<ScorePagerScreen> createState() => _ScorePagerScreenState();
}

class _ScorePagerScreenState extends State<ScorePagerScreen> {
  late final PageController _pageController = PageController(
    initialPage: widget.initialIndex,
  );

  final ValueNotifier<bool> _zooming = ValueNotifier(false);

  late List<ScoreItem> _items = widget.items;

  /// Bumped to load the image again even when its url stays the same.
  int _attempt = 0;
  bool _reloading = false;

  int _currentIndex = 0;
  bool _uiHidden = false;
  double _dragDy = 0;

  @override
  void initState() {
    _currentIndex = widget.initialIndex;
    super.initState();
    unawaited(ScreenAwake.keepOn(true));
  }

  @override
  void dispose() {
    unawaited(ScreenAwake.keepOn(false));
    _pageController.dispose();
    _zooming.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  /// Draws the same scores again from a new list, whose urls are signed anew.
  Future<void> _retry() async {
    if (_reloading) return;
    setState(() => _reloading = true);
    final fresh = await widget.onReload?.call();
    if (!mounted) return;
    setState(() {
      if (fresh != null) {
        final byId = {for (final item in fresh) item.id: item};
        _items = [for (final item in _items) byId[item.id] ?? item];
      }
      _attempt++;
      _reloading = false;
    });
  }

  void uiToggle() {
    setState(() {
      _uiHidden = !_uiHidden;
    });

    if (_uiHidden) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _uiHidden
          ? null
          : AppBar(
              title: Text(_items[_currentIndex].title),
              backgroundColor: AppColors.card,
              elevation: 0,
            ),
      body: ValueListenableBuilder<bool>(
        valueListenable: _zooming,
        builder: (_, zooming, __) {
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: uiToggle,
            // While zoomed the drag must reach the sheet instead.
            onVerticalDragStart: zooming ? null : (_) => _dragDy = 0,
            onVerticalDragUpdate:
                zooming ? null : (details) => _dragDy += details.delta.dy,
            onVerticalDragEnd: zooming ? null : _closeOnDragDown,
            child: Container(
              color: Colors.black,
              child: PageView.builder(
                controller: _pageController,
                physics: zooming ? const NeverScrollableScrollPhysics() : null,
                itemCount: _items.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentIndex = index;
                  });
                },
                itemBuilder: (_, index) {
                  return _ZoomableScoreImage(
                    item: _items[index],
                    attempt: _attempt,
                    zooming: zooming,
                    onZoomChanged: (z) => _zooming.value = z,
                    onRetry: _reloading ? null : _retry,
                  );
                },
              ),
            ),
          );
        },
      ),
    );
  }

  void _closeOnDragDown(DragEndDetails details) {
    final velocity = details.primaryVelocity ?? 0;
    final passedDistance = _dragDy > 100;
    final passedVelocity = velocity > 500;

    if (passedDistance || passedVelocity) {
      Navigator.of(context).maybePop();
    }
  }
}

class _ZoomableScoreImage extends StatefulWidget {
  final ScoreItem item;
  final int attempt;
  final bool zooming;
  final void Function(bool zooming) onZoomChanged;
  final VoidCallback? onRetry;

  const _ZoomableScoreImage({
    required this.item,
    required this.attempt,
    required this.zooming,
    required this.onZoomChanged,
    required this.onRetry,
  });

  @override
  State<_ZoomableScoreImage> createState() => __ZoomableScoreImageState();
}

class __ZoomableScoreImageState extends State<_ZoomableScoreImage> {
  static const double _doubleTapScale = 2.5;

  final TransformationController _tc = TransformationController();
  Offset _doubleTapAt = Offset.zero;

  // A pinch back can end a rounding error above 1.
  bool get _isZoomed => _tc.value.storage[0] > 1.01;

  @override
  void initState() {
    super.initState();
    _tc.addListener(_handleZoomChange);
  }

  @override
  void dispose() {
    _tc.removeListener(_handleZoomChange);
    _tc.dispose();
    super.dispose();
  }

  void _handleZoomChange() {
    widget.onZoomChanged(_isZoomed);
  }

  void _handleDoubleTap() {
    if (_isZoomed) {
      _tc.value = Matrix4.identity();
    } else {
      // Keeps the tapped point where it is.
      final shift = _doubleTapAt * (1 - _doubleTapScale);
      _tc.value = Matrix4.identity()
        ..setEntry(0, 0, _doubleTapScale)
        ..setEntry(1, 1, _doubleTapScale)
        ..setEntry(0, 3, shift.dx)
        ..setEntry(1, 3, shift.dy);
    }
  }

  Widget _error() {
    // Scaled down so that it also fits the small box of the opening animation.
    return Center(
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('이미지 로딩 실패', style: TextStyle(color: Colors.white)),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: widget.onRetry,
              child: const Text('다시 시도'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.item.imageUrl;
    if (imageUrl == null) {
      return const Center(
        child: Text(blankScoreLabel, style: TextStyle(color: Colors.white)),
      );
    }

    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        return Center(
          child: GestureDetector(
            onDoubleTapDown: (details) => _doubleTapAt = details.localPosition,
            onDoubleTap: _handleDoubleTap,
            // InteractiveViewer competes for a one-finger drag even when it may
            // not pan, and wins when one event passes both slops. Without a pan
            // slop to pass, only a pinch starts it while not zoomed.
            child: MediaQuery(
              data: widget.zooming
                  ? media
                  : media.copyWith(
                      gestureSettings: const DeviceGestureSettings(
                        touchSlop: double.infinity,
                      ),
                    ),
              child: InteractiveViewer(
                clipBehavior: Clip.none,
                transformationController: _tc,
                minScale: 1,
                maxScale: 4,
                panEnabled: widget.zooming,
                // The retry button keeps the normal slop.
                child: MediaQuery(
                  data: media,
                  child: Hero(
                    tag: 'score-${widget.item.id}',
                    transitionOnUserGestures: true,
                    child: ScoreCachedImage(
                      key: ValueKey(widget.attempt),
                      imageUrl: imageUrl,
                      width: constraints.maxWidth,
                      height: constraints.maxHeight,
                      fit: BoxFit.contain,
                      error: _error(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
