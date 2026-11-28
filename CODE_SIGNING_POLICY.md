# Android signing

Only Portal STA Cloud artifacts built from this source are signed as Portal
releases. The package ID is vn.stacloud.portal, distinct from STA-Edge.

The build uses the existing .private-signing/android-release.jks and its
DPAPI-protected password, with alias sta-edge. The alias is the existing key's
name; it does not change the new application's package identity.

APK v2/v3 signatures and a verified v4 sidecar are produced. When the existing
updater key is present, a detached Minisign .sig is also exported. This first
version does not implement an in-app updater or publish a release feed.

Never commit private signing files. Never regenerate a missing release key
automatically. Keep the package ID and original signer for future updates.
