/// exsy's Google Cloud project, set up 1 Nov 2026 (see
/// docs/google-cloud-setup.md).
///
/// The web client's ID: Google sign-in on Android names it as the "server
/// client". It identifies the app and isn't a secret. The client secret
/// that goes with it is never needed by the app and is kept out of the
/// repo.
const googleServerClientId =
    'YOUR_WEB_CLIENT_ID.apps.googleusercontent.com';

/// The one Drive permission exsy asks for: its own hidden app folder, not
/// the user's files. Google rates it non-sensitive.
const googleDriveAppDataScope = 'https://www.googleapis.com/auth/drive.appdata';
