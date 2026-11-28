# Privacy

Portal STA Cloud Android opens https://portal.stacloud.eu.cc using Android's
system WebView. Login details are submitted to Portal over HTTPS. Portal's
published privacy policy governs the website and its server-side data.

The app stores website cookies and WebView storage inside its Android app
sandbox. They can include the login session. Signing private keys and build
passwords are never packaged in the app. Android backup is disabled.

Files selected for upload are sent by the website to its configured upload
destination. Requested downloads use Android Download Manager and can appear
in the shared Downloads folder. Android 8/9 asks for storage permission when
saving downloads; Android 10+ does not request broad storage permission.

External links are handed to a browser or another installed app. Those apps
apply their own privacy policies. This wrapper adds no analytics SDK.
