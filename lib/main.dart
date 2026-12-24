import 'package:flutter/material.dart';

import 'screens/dashboard_screen.dart';
import 'theme/app_theme.dart';
import 'services/device_key_storage.dart';

void main() {
  DeviceKeyStorage.initialize();
  runApp(const L200App());
}

class L200App extends StatelessWidget {
  const L200App({this.dashboardBuilder, super.key});

  final Widget Function(bool startServices)? dashboardBuilder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'L200 Sport',
      theme: AppTheme.dark,
      home: _LaunchScreen(dashboardBuilder: dashboardBuilder),
    );
  }
}

class _LaunchScreen extends StatefulWidget {
  const _LaunchScreen({this.dashboardBuilder});

  final Widget Function(bool startServices)? dashboardBuilder;

  @override
  State<_LaunchScreen> createState() => _LaunchScreenState();
}

class _LaunchScreenState extends State<_LaunchScreen>
    with SingleTickerProviderStateMixin {
  static final _logo = ResizeImage(
    const AssetImage('assets/Logos/l200 sport.png'),
    width: 1600,
  );
  late final AnimationController _animation;
  late final Animation<double> _scale;
  late final Animation<double> _opacity;
  bool _loadingLogo = false;
  bool _showLogo = true;

  @override
  void initState() {
    super.initState();
    _animation =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 1650),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed) {
            setState(() => _showLogo = false);
          }
        });
    _scale = Tween(begin: .53, end: 1.24).animate(
      CurvedAnimation(
        parent: _animation,
        curve: const Interval(.18, .90, curve: Curves.easeInCubic),
      ),
    );
    _opacity = Tween(begin: 1.0, end: 0.0).animate(
      CurvedAnimation(parent: _animation, curve: const Interval(.69, .96)),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadingLogo) return;
    _loadingLogo = true;
    precacheImage(_logo, context).then((_) {
      if (mounted) _animation.forward();
    });
  }

  @override
  void dispose() {
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      widget.dashboardBuilder?.call(!_showLogo) ??
          DashboardScreen(autoStart: !_showLogo),
      if (_showLogo)
        AbsorbPointer(
          child: ColoredBox(
            color: Colors.black,
            child: ClipRect(
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth.clamp(
                      0.0,
                      constraints.maxHeight * 2.35,
                    );
                    return Center(
                      child: FadeTransition(
                        opacity: _opacity,
                        child: ScaleTransition(
                          scale: _scale,
                          child: SizedBox(
                            width: width,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  height: width * .253,
                                  child: ColorFiltered(
                                    colorFilter: const ColorFilter.matrix([
                                      0,
                                      0,
                                      0,
                                      0,
                                      255,
                                      -1,
                                      1,
                                      0,
                                      0,
                                      255,
                                      -1,
                                      0,
                                      1,
                                      0,
                                      255,
                                      0,
                                      0,
                                      0,
                                      1,
                                      0,
                                    ]),
                                    child: Image(
                                      image: _logo,
                                      fit: BoxFit.contain,
                                      semanticLabel: 'L200 Sport',
                                    ),
                                  ),
                                ),
                                SizedBox(height: width * .075),
                                Text(
                                  'NEXUS v2.0 - 2026',
                                  style: TextStyle(
                                    color: const Color(0xFFFFFF00),
                                    fontFamily: 'monospace',
                                    fontSize: width * .044,
                                    letterSpacing: width * .012,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
