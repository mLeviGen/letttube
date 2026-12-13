import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'motion.dart';

class LettTubeBackdrop extends StatefulWidget {
  const LettTubeBackdrop({
    required this.background,
    required this.glow,
    super.key,
  });

  final Color background;
  final Color glow;

  @override
  State<LettTubeBackdrop> createState() => _LettTubeBackdropState();
}

class _LettTubeBackdropState extends State<LettTubeBackdrop> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _loadShader();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(
        'shaders/tab_glow.frag',
      );
      if (!mounted) return;
      setState(() => _shader = program.fragmentShader());
    } on Exception catch (error) {
      debugPrint('Unable to load LettTube backdrop shader: $error');
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final shader = _shader;
    if (shader == null) return ColoredBox(color: widget.background);

    final devicePixelRatio = MediaQuery.devicePixelRatioOf(context);
    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: widget.glow),
      duration: LettTubeMotion.durationOf(context, LettTubeMotion.normal),
      curve: LettTubeMotion.curve,
      builder: (context, glow, _) => CustomPaint(
        painter: _BackdropPainter(
          shader,
          widget.background,
          glow!,
          devicePixelRatio,
        ),
      ),
    );
  }
}

class _BackdropPainter extends CustomPainter {
  const _BackdropPainter(
    this.shader,
    this.background,
    this.glow,
    this.devicePixelRatio,
  );

  final ui.FragmentShader shader;
  final Color background;
  final Color glow;
  final double devicePixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    shader
      ..setFloat(0, size.width)
      ..setFloat(1, size.height)
      ..setFloat(2, devicePixelRatio)
      ..setFloat(3, background.r)
      ..setFloat(4, background.g)
      ..setFloat(5, background.b)
      ..setFloat(6, glow.r)
      ..setFloat(7, glow.g)
      ..setFloat(8, glow.b);
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  @override
  bool shouldRepaint(_BackdropPainter oldDelegate) =>
      shader != oldDelegate.shader ||
      background != oldDelegate.background ||
      glow != oldDelegate.glow ||
      devicePixelRatio != oldDelegate.devicePixelRatio;
}
