package app.axtop.family

import androidx.core.content.FileProvider

/**
 * Lets the camera app write the photo it takes into the cache of this app
 * (`capture/`), so the picture never lies in shared storage, and lets the
 * app a contact is shared with read its vCard (`vcard/`). A class of its
 * own, because a plugin registers a provider under the general name.
 */
class CaptureFileProvider : FileProvider()
