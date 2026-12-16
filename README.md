<p align="center">
  <img src="assets/images/logo.png" alt="UniHub logo" width="180">
</p>

<h1 align="center">UniHub</h1>

<p align="center">
  A campus community app for Android: buy and sell, report lost and found items at your university, and chat with your circles.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white" alt="Flutter">
  <img src="https://img.shields.io/badge/Firebase-DD2C00?logo=firebase&logoColor=white" alt="Firebase">
  <img src="https://img.shields.io/badge/Platform-Android-3DDC84?logo=android&logoColor=white" alt="Android">
</p>

UniHub is a Final Year Project built with Flutter and Firebase. It gives university students one place for things that are usually spread across many chat groups.

## Features

### For students

| Module | What it does |
|---|---|
| **Marketplace** | Browse and search products, post and edit listings, mark items as sold, and message the seller |
| **Lost & Found** | Report lost or found items with a photo from the camera or gallery, then contact the person who reported it |
| **My Circle** | Create public or private group rooms, join by discovery or invite code, and chat with members |
| **Chat** | Private messages with unread badges, push notifications, and item cards from Marketplace and Lost & Found |
| **Home** | Announcements, posters, and a recent feed, with a background that matches the university in the user's email (UKM, UPM, UM, UiTM) |
| **Profile** | Change profile photo and password, or delete the account |

### For administrators

- Dashboard with user, listing, and report statistics
- User management, including locking and unlocking accounts
- Review of reports submitted by users
- Announcements and posters that are removed automatically after they expire

An account is locked automatically once three different users have pending reports against it.

## Tech stack

| Part | Technology |
|---|---|
| App | Flutter, Dart |
| Sign-in | Firebase Authentication with email verification |
| Database | Cloud Firestore |
| Images | Firebase Storage |
| Notifications | Firebase Cloud Messaging |
| Server logic | Cloud Functions (Node.js 22) |

## App structure

The chart below is in Malay.

![UniHub structure chart](docs/carta-struktur-unihub.png)

## Project structure

```text
lib/              Flutter app
  main.dart         Start-up, login, sign-up, email verification
  home.dart         Home page, announcements, recent feed
  market.dart       Marketplace
  lostnfound.dart   Lost & Found
  mycircle.dart     Group rooms and group chat
  chat.dart         Private chat
  profile.dart      User profile
  admin.dart        Admin pages
  analytics.dart    Admin statistics
functions/        Cloud Functions
rules-tests/      Tests for the security rules and functions
firestore.rules   Firestore security rules
storage.rules     Storage security rules
docs/             Structure chart and older rules
```

## Getting started

### Requirements

- [Flutter](https://docs.flutter.dev/get-started/install) with Dart 3.5 or later
- Android Studio with the Android SDK
- An Android phone with USB debugging turned on, or an emulator

### Run the app

```bash
git clone https://github.com/Mshafiqshahril/unihub.git
cd unihub
flutter pub get
flutter run
```

### Build an APK

```bash
flutter build apk --release
```

The APK is saved to `build/app/outputs/flutter-apk/app-release.apk`.

### Use your own Firebase project

The repository is connected to the original UniHub Firebase project. To run your own copy:

1. Create a Firebase project and turn on Authentication (Email/Password), Firestore, Storage, and Cloud Messaging. Cloud Functions needs the Blaze plan.
2. Run `flutterfire configure` to replace the Firebase settings in the app.
3. Change the project ID in `.firebaserc`.
4. In Authentication, create the admin user with the email set in `lib/admin_config.dart`.
5. Follow [functions/DEPLOY.md](functions/DEPLOY.md) (in Malay) to set the region and deploy the functions.
6. Deploy the security rules:

   ```bash
   firebase deploy --only firestore,storage
   ```

## Security

- Only members can read the messages in a private chat or circle.
- Users must verify their email before they can post or send messages.
- Locked users cannot post, send messages, or unlock themselves.
- Only administrators can read reports and publish announcements.
- Users can only upload to their own files, up to 10 MB each.

These rules are enforced on the server by `firestore.rules` and `storage.rules`.

## Testing

The tests run on local Firebase emulators and do not touch live data. They need Node.js, Java, and the [Firebase CLI](https://firebase.google.com/docs/cli).

```bash
npm --prefix functions install
npm --prefix rules-tests install
firebase emulators:exec --only firestore,storage --project demo-unihub "npm --prefix rules-tests test"
firebase emulators:exec --only functions,firestore --project demo-unihub "npm --prefix rules-tests run test:functions"
```

## Author

Developed by [@Mshafiqshahril](https://github.com/Mshafiqshahril) as a Final Year Project.
