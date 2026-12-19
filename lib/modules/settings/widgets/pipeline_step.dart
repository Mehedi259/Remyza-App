import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

const _purple = Color(0xFF7C3AED);
const _grey = Color(0xFFE2E8F0);

/// One row of the Auto-Capture pipeline timeline.
///
/// When [isDone] flips to true the circle pops (scale bounce), the icon
/// swaps to a check mark and the text fades to its active colours. While
/// [isRunning] the circle pulses; [isNextDone] fills the connector line.
class PipelineStep extends StatefulWidget {
  const PipelineStep({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    required this.isDone,
    required this.isRunning,
    required this.isNextDone,
    this.isLast = false,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool isDone;
  final bool isRunning;
  final bool isNextDone;
  final bool isLast;

  @override
  State<PipelineStep> createState() => _PipelineStepState();
}

class _PipelineStepState extends State<PipelineStep>
    with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 550),
  );
  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.3,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.3,
        end: 0.92,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 30,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 0.92,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
  ]).animate(_pop);

  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  @override
  void initState() {
    super.initState();
    if (widget.isRunning) _pulse.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(PipelineStep old) {
    super.didUpdateWidget(old);
    if (widget.isDone && !old.isDone) _pop.forward(from: 0);
    if (widget.isRunning && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!widget.isRunning && _pulse.isAnimating) {
      _pulse.stop();
      _pulse.value = 0;
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.isDone;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            AnimatedBuilder(
              animation: Listenable.merge([_pop, _pulse]),
              builder: (context, child) => Transform.scale(
                scale: _scale.value,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      if (widget.isRunning)
                        BoxShadow(
                          color: _purple.withValues(alpha: 0.35 * _pulse.value),
                          blurRadius: 12,
                          spreadRadius: 4 * _pulse.value,
                        ),
                    ],
                  ),
                  child: child,
                ),
              ),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: 40.r,
                height: 40.r,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? _purple : const Color(0xFFF8F9FC),
                  border: Border.all(
                    width: 2,
                    color: done
                        ? const Color(0xFFE9D5FF)
                        : widget.isRunning
                        ? const Color(0xFFD8B4FE)
                        : _grey,
                  ),
                ),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  transitionBuilder: (child, animation) => ScaleTransition(
                    scale: CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutBack,
                    ),
                    child: FadeTransition(opacity: animation, child: child),
                  ),
                  child: Icon(
                    done ? Icons.check_rounded : widget.icon,
                    key: ValueKey(done),
                    color: done
                        ? Colors.white
                        : widget.isRunning
                        ? _purple
                        : const Color(0xFFCBD5E1),
                    size: 18.r,
                  ),
                ),
              ),
            ),
            if (!widget.isLast)
              SizedBox(
                width: 2.w,
                height: 16.h,
                child: Stack(
                  children: [
                    const Positioned.fill(child: ColoredBox(color: _grey)),
                    TweenAnimationBuilder<double>(
                      tween: Tween(end: widget.isNextDone ? 1 : 0),
                      duration: const Duration(milliseconds: 400),
                      curve: Curves.easeInOut,
                      builder: (context, fill, _) => Align(
                        alignment: Alignment.topCenter,
                        heightFactor: 1,
                        child: FractionallySizedBox(
                          heightFactor: fill,
                          widthFactor: 1,
                          child: const ColoredBox(color: _purple),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        SizedBox(width: 12.w),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(top: 1.h),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 300),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: done || widget.isRunning
                        ? const Color(0xFF0F172A)
                        : const Color(0xFF94A3B8),
                    fontSize: 13.sp,
                    fontWeight: FontWeight.w700,
                    height: 1.50,
                  ),
                  child: Text(widget.title),
                ),
                SizedBox(height: 1.h),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 300),
                  style: TextStyle(
                    fontFamily: 'Inter',
                    color: done
                        ? const Color(0xFF64748B)
                        : const Color(0xFFCBD5E1),
                    fontSize: 11.sp,
                    fontWeight: FontWeight.w400,
                    height: 1.50,
                  ),
                  child: Text(widget.description),
                ),
                if (!widget.isLast) SizedBox(height: 16.h),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
