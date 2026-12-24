import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'weather_style.dart';
import 'interaction_juice.dart';

/// Only the visible face is built, so its sibling never receives focus or
/// contributes hidden readings to accessibility. Swipes remain scroll gestures.
class FlipWeatherCard extends StatefulWidget {
  const FlipWeatherCard({
    super.key,
    required this.id,
    required this.title,
    required this.front,
    required this.back,
    required this.frontChart,
    required this.backChart,
    required this.footer,
    required this.compact,
    this.height = 0,
    this.storageId,
    this.background,
    this.headerAction,
  });
  final String id, title;
  final Widget front, back, frontChart, backChart, footer;
  final double height;
  final bool compact;
  final String? storageId;
  final Color? background;
  final Widget? headerAction;
  @override
  State<FlipWeatherCard> createState() => _FlipWeatherCardState();
}

class _FlipWeatherCardState extends State<FlipWeatherCard>
    with SingleTickerProviderStateMixin, AutomaticKeepAliveClientMixin {
  late final AnimationController animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );
  bool back = false;
  bool restored = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!restored) {
      back =
          PageStorage.maybeOf(
            context,
          )?.readState(context, identifier: widget.storageId ?? widget.id) ==
          true;
      animation.value = back ? 1 : 0;
      restored = true;
    }
    if (MediaQuery.disableAnimationsOf(context) && animation.isAnimating) {
      animation.value = back ? 1 : 0;
    }
  }

  void showFace(bool showBack) {
    if (back == showBack) return;
    setState(() => back = showBack);
    PageStorage.maybeOf(
      context,
    )?.writeState(context, back, identifier: widget.storageId ?? widget.id);
    if (MediaQuery.disableAnimationsOf(context)) {
      animation.value = back ? 1 : 0;
    } else {
      animation.animateTo(back ? 1 : 0, curve: Curves.easeInOutCubic);
    }
  }

  @override
  void dispose() {
    animation.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  Widget faceButton(bool forBack, String label) => Semantics(
    selected: back == forBack,
    child: TextButton(
      key: ValueKey('face-${forBack ? 'rain' : 'temperature'}'),
      onPressed: () => showFace(forBack),
      style: TextButton.styleFrom(
        foregroundColor: back == forBack ? Colors.white : ink,
        backgroundColor: back == forBack ? ink : Colors.transparent,
        minimumSize: const Size.square(48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      child: Text(label, textAlign: TextAlign.center),
    ),
  );

  Widget controls(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) {
      final stacked =
          bounds.maxWidth < MediaQuery.textScalerOf(context).scale(14) * 13;
      return Flex(
        direction: stacked ? Axis.vertical : Axis.horizontal,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment:
            stacked ? CrossAxisAlignment.stretch : CrossAxisAlignment.center,
        children: [
          for (final button in [
            faceButton(false, 'Temperature'),
            faceButton(true, 'Rain & wind'),
          ])
            if (stacked) button else Expanded(child: button),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: widget.height),
      child: ElasticInteraction(
        depth: .035,
        tilt: .012,
        travel: 0,
        builder:
            (context, pose) => AnimatedBuilder(
              animation: animation,
              builder: (context, _) {
                final angle = animation.value * math.pi;
                final showingBack = animation.value >= .5;
                final shape = RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(24),
                );
                return Transform(
                  alignment: Alignment.center,
                  transformHitTests: false,
                  transform:
                      Matrix4.identity()
                        ..setEntry(3, 2, .001)
                        ..rotateY(angle - (showingBack ? math.pi : 0))
                        ..rotateZ(pose.energy * .012),
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: IgnorePointer(
                          child: pose.deform(
                            AnimatedContainer(
                              duration:
                                  MediaQuery.disableAnimationsOf(context)
                                      ? Duration.zero
                                      : const Duration(milliseconds: 260),
                              curve: Curves.easeOutCubic,
                              decoration: ShapeDecoration(
                                shape: shape,
                                color:
                                    widget.background ??
                                    const Color(0xffb5dffa),
                              ),
                            ),
                            position: false,
                          ),
                        ),
                      ),
                      Material(
                        color: Colors.transparent,
                        shape: shape,
                        clipBehavior: Clip.antiAlias,
                        child: Padding(
                          padding:
                              widget.compact
                                  ? const EdgeInsets.fromLTRB(12, 9, 12, 9)
                                  : const EdgeInsets.all(16),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.title,
                                      style: const TextStyle(
                                        color: ink,
                                        fontSize: 12,
                                        height: 1.2,
                                        letterSpacing: .6,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  if (widget.headerAction != null)
                                    widget.headerAction!,
                                ],
                              ),
                              KeyedSubtree(
                                key: ValueKey(
                                  '${widget.id}-${showingBack ? 'back' : 'front'}',
                                ),
                                child: showingBack ? widget.back : widget.front,
                              ),
                              const SizedBox(height: 4),
                              controls(context),
                              SizedBox(height: widget.compact ? 2 : 6),
                              const Text(
                                'Next 24 hours',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: ink,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              showingBack
                                  ? widget.backChart
                                  : widget.frontChart,
                              SizedBox(height: widget.compact ? 4 : 8),
                              widget.footer,
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }
}
