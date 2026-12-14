package xyz.nokarin.aqloss

import android.content.Context
import android.provider.MediaStore
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/**
 * Exposes the Android system music library (MediaStore) so Aqloss can index
 * what other music apps on the device already see.
 */
class MediaLibraryPlugin(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {

    private val channel = MethodChannel(messenger, CHANNEL)

    companion object {
        const val CHANNEL = "xyz.nokarin.aqloss/media_library"

        fun register(context: Context, messenger: BinaryMessenger) {
            val plugin = MediaLibraryPlugin(context, messenger)
            plugin.channel.setMethodCallHandler(plugin)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "audioDirectories" -> result.success(audioDirectories())
            else -> result.notImplemented()
        }
    }

    private fun audioDirectories(): List<Map<String, Any>> {
        val dirs = linkedMapOf<String, Int>()
        val projection = arrayOf(MediaStore.Audio.Media.DATA)
        // Music, podcasts and audiobooks - not voice notes or ringtones.
        val selection =
            "is_pending = 0 AND is_trashed = 0 AND " +
                "(is_music != 0 OR is_podcast != 0 OR is_audiobook != 0)"
        context.contentResolver.query(
            MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
            projection,
            selection,
            null,
            null,
        )?.use { cursor ->
            val dataIndex = cursor.getColumnIndex(MediaStore.Audio.Media.DATA)
            if (dataIndex < 0) return emptyList()
            while (cursor.moveToNext()) {
                val path = cursor.getString(dataIndex) ?: continue
                if (!path.startsWith("/storage/") && !path.startsWith("/mnt/media_rw/")) continue
                val dir = File(path).parent ?: continue
                dirs[dir] = (dirs[dir] ?: 0) + 1
            }
        }
        return dirs.entries
            .sortedByDescending { it.value }
            .map { mapOf("path" to it.key, "tracks" to it.value) }
    }
}
