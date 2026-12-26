# Release artifact verification

After a protected keystore and application ID are supplied, run:

```powershell
.\scripts\build-release.ps1 `
  -ApplicationId 'net.example.kharcha' `
  -BuildNumber '2' `
  -ApiUrl 'https://api.example.com' `
  -PrivacyPolicyUrl 'https://api.example.com/privacy-policy'
```

Verify with:

```sh
keytool -printcert -jarfile build/app/outputs/flutter-apk/app-release.apk
sha256sum build/app/outputs/flutter-apk/app-release.apk
sha256sum build/app/outputs/bundle/release/app-release.aab
```

Install the APK on a clean test device and on a device with the previous build,
then verify authentication, persistence, notifications, location, and data
upgrade behavior. Record certificate SHA-256 and artifact SHA-256 with the
release.
