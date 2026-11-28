# BillBook (Flutter starter)

An offline-first starter app for Android with:
- Item catalogue with photos from Camera or Gallery
- Item details and edit
- Multi-item billing with quantity and rate
- PDF invoice generation and Android share sheet
- ZIP backup including item photos, and ZIP restore
- Local data storage on device

## Build APK using GitHub

1. Create a new GitHub repository.
2. Upload the contents of this folder (not the ZIP file itself).
3. Open **Actions**. The workflow `Build Android APK` runs automatically.
4. When it finishes, open the workflow run and download the `BillBook-debug-APK` artifact.
5. Extract the artifact ZIP and install `app-debug.apk` on your Android phone.

## Build locally

Install Flutter SDK, then run:

```bash
flutter pub get
flutter build apk --debug
```

APK output: `build/app/outputs/flutter-apk/app-debug.apk`

## Important notes

- This is a working starter/MVP, not a finished commercial release.
- Data is stored locally in the app's private documents folder. Uninstalling the app or clearing its storage can remove local data. Make regular ZIP backups.
- The backup includes product photos. Keep backups somewhere separate from the phone.
- This version does not yet include GST configuration, customer/supplier ledgers, stock movement, sales reports, cloud sync, app lock, or automatic WhatsApp sending.
- Automatic WhatsApp reminders require an approved WhatsApp Business Platform integration, customer consent, approved message templates, and a secure server. Do not put API secrets in the Android app.
- Test backup/restore and PDF sharing on your device before using it for real business records.
