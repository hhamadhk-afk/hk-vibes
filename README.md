# Loop: short video app (Flutter + Firebase)

Features: email accounts, vertical video feed, upload, likes, report video, sign out, delete account.

## Run it
1. Install Flutter (flutter.dev) and Android Studio.
2. In this folder: `flutter create . --org com.yourname --project-name loop_app`
   (adds the android/ios folders without touching lib/ or pubspec.yaml)
3. Create a project at console.firebase.google.com. Enable Authentication (Email/Password), Firestore and Storage.
4. `dart pub global activate flutterfire_cli` then `flutterfire configure`
5. Paste firestore.rules and storage.rules into the Firebase console (Rules tabs).
6. In android/app/build.gradle set `minSdkVersion 23`.
7. `flutter pub get` then `flutter run`

## Publish on Google Play
1. Create a Google Play Developer account ($25, one time).
2. Change the app id (com.yourname.loop) and add an icon.
3. `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`, then set it up in android/key.properties (see docs.flutter.dev/deployment/android).
4. `flutter build appbundle` and upload build/app/outputs/bundle/release/app-release.aab.
5. Before release add: a privacy policy URL, terms, a web page for account deletion requests, the Data safety form, and content rating.
6. New personal accounts must run a closed test with 12+ testers for 14 days before going public.

## Still needed before a worldwide launch
- Comments, profiles, follows (same pattern as likes).
- Moderation: review the `reports` collection, remove videos, ban users, and use an automated video-safety scan.
- Cloud Function to delete a user's videos when the account is deleted.
- Video transcoding (Cloudflare Stream or Mux) so playback is smooth on slow networks.
- Google sign-in, translations, age gate (13+).
