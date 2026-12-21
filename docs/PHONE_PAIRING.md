# One-time phone pairing

Android saves the device command key encrypted with Android Keystore automatically during setup. A single app-private credential owner is shared by the native BLE service, home-screen widgets and the Flutter Wi-Fi/OTA key loader. Wi-Fi and OTA restore it before signing, even when Bluetooth is stopped. The key is not returned in status snapshots, shown in fields, logged or put in plaintext preferences.

The setup card disappears after successful saving and stays hidden when reopening Connection or restarting the app. Connection > overflow > Reset phone pairing clears the encrypted key and in-memory copies after confirmation, and reveals setup again. Clearing app data or uninstalling also requires setup again.

The previously delivered candidates had different application IDs and ephemeral CI debug signatures. The replacement uses stable application ID com.l200.sport.personal and label L200 Nexus. Existing candidate pairing cannot be migrated across app sandboxes; one final setup is required. Future APKs must be finalized with the same private signing key and retain this ID to preserve app data. Increment only versionCode/versionName.

The private signing bundle is named L200-Nexus-Android-Private-Signing.zip in the owner's private saved files. NEVER commit/upload this bundle, its keystore or password as a public Actions artifact. The workflow produces an intermediate CI-signed release APK and apksigner.jar. Re-sign the already aligned APK locally with that bundle, then verify its signature and certificate before delivering it. CI intermediate APKs are not the final installable update series. Keep a private backup of the signing bundle.
