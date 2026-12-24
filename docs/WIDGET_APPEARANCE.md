# App-matched round widgets

The home-screen images are rendered from the existing DashSwitchButton Flutter component. Its optional faceOnly mode removes the label for export; in-app defaults and appearance are unchanged. The same metallic rim, radial shading, Material icon font, indicator dot, glow and disabled opacity therefore generate each widget state.

Run `bash tool/build_apk.sh --debug --target-platform android-arm64` to build locally. This runs the button renderer first. GitHub Actions does the same, using pinned Flutter 3.44.4. Generated PNGs are build outputs; the renderer and app component are the source of truth. Android preBuild refuses an APK missing the generated faces.

Ten 3x PNGs cover lock/unlock, lights on/off and horn, each enabled/disabled. The exporter checks that every image has transparent corners and a visible center. Android fits each image uniformly, clears the old icon tint and has no widget panel background. Widget size depends on the launcher; circles retain their proportions. Status text appears only for connection/sending/errors; the idle surface contains only the round buttons.

The direct Bluetooth actions, confirmation/expiry checks, splash, logo and header are unchanged by this appearance revision. Horn/alarm wiring gates remain in place.
