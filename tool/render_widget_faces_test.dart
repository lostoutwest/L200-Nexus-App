// Build-time asset renderer. These are the actual app buttons, never native approximations.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:l200_app/theme/app_theme.dart';
import 'package:l200_app/widgets/dash_switch_button.dart';

void main() {
  testWidgets('export actual button faces with transparent outside corners', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final font = FontLoader('MaterialIcons')
        ..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
      await font.load();
    });
    final output = Directory('android/app/src/main/res/drawable-nodpi')
      ..createSync(recursive: true);
    final faces = <String, (IconData, Color?)>{
      'unlock': (Icons.lock_open, const Color(0xFF51A35B)),
      'lock': (Icons.lock, const Color(0xFFD7463F)),
      'lights_on': (Icons.lightbulb_outline, null),
      'lights_off': (Icons.lightbulb_outline, const Color(0xFFFFD83D)),
      'horn': (Icons.campaign, null),
    };
    for (final entry in faces.entries) {
      for (final enabled in [true, false]) {
        final key = GlobalKey();
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Scaffold(
              backgroundColor: Colors.transparent,
              body: Center(
                child: RepaintBoundary(
                  key: key,
                  child: SizedBox(
                    width: 148,
                    height: 148,
                    child: Center(
                      child: DashSwitchButton(
                        faceOnly: true,
                        label: entry.key,
                        icon: entry.value.$1,
                        glowColor: entry.value.$2,
                        onPressed: enabled ? () {} : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = (await tester.runAsync(
          () => boundary.toImage(pixelRatio: 3),
        ))!;
        final raw = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
        ))!;
        final pixels = raw.buffer.asUint8List(
          raw.offsetInBytes,
          raw.lengthInBytes,
        );
        for (final corner in [
          0,
          image.width - 1,
          (image.height - 1) * image.width,
          image.width * image.height - 1,
        ]) {
          expect(
            pixels[corner * 4 + 3],
            0,
            reason: 'Outside the circle must stay transparent',
          );
        }
        expect(
          pixels[((image.height ~/ 2) * image.width + image.width ~/ 2) * 4 +
              3],
          greaterThan(0),
        );
        final png = (await tester.runAsync(
          () => image.toByteData(format: ui.ImageByteFormat.png),
        ))!;
        final name = 'widget_face_${entry.key}${enabled ? '' : '_dim'}.png';
        File('${output.path}/$name').writeAsBytesSync(
          png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes),
        );
        image.dispose();
      }
    }
    expect(
      output
          .listSync()
          .whereType<File>()
          .where((file) => file.path.endsWith('.png'))
          .length,
      10,
    );
  });
}
