package fr.yofardev

import android.graphics.ImageFormat
import android.hardware.HardwareBuffer
import android.media.Image
import android.media.ImageReader
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.util.Log
import android.view.Surface
import androidx.annotation.RequiresApi
import app.rive.rive_native.RiveNativePlugin
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.view.TextureRegistry

/**
 * Rive's plugin, with textures whose frames are released off the main thread.
 *
 * Rive draws on Dart's thread and waits there (`eglSwapBuffers`) for a free
 * image. Flutter frees images from a main looper message, and since Flutter
 * merged both threads that message cannot run while Rive waits. When the main
 * thread is too busy to run those messages in time, the app freezes for good.
 *
 * Register it after the generated plugins: the last handler set on Rive's
 * channel is the one that answers. Remove it once `rive_native` no longer
 * draws through a Flutter `SurfaceProducer` (0.2.0, `androidHardwareBuffers`).
 */
class RiveTexturesPlugin : FlutterPlugin {
    private val rive = RiveNativePlugin()
    private var textures: OffMainTextures? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        val offMain = OffMainTextures(binding.textureRegistry)
        textures = offMain
        @Suppress("DEPRECATION")
        rive.onAttachedToEngine(
            FlutterPlugin.FlutterPluginBinding(
                binding.applicationContext,
                binding.flutterEngine,
                binding.binaryMessenger,
                offMain,
                binding.platformViewRegistry,
                binding.flutterAssets,
                null,
            ),
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        rive.onDetachedFromEngine(binding)
        textures?.dispose()
        textures = null
    }
}

/** Flutter's registry, except that surface producers are [OffMainProducer]s. */
private class OffMainTextures(
    private val flutter: TextureRegistry,
) : TextureRegistry {
    private val thread = HandlerThread("rive-images").apply { start() }
    private val worker = Handler(thread.looper)
    private val main = Handler(Looper.getMainLooper())

    // Producers with a frame to show; one message shows them all, so a busy
    // main thread cannot serve one texture and starve the others.
    private val waiting = LinkedHashSet<OffMainProducer>()

    override fun createSurfaceProducer(): TextureRegistry.SurfaceProducer =
        createSurfaceProducer(TextureRegistry.SurfaceLifecycle.manual)

    override fun createSurfaceProducer(
        lifecycle: TextureRegistry.SurfaceLifecycle,
    ): TextureRegistry.SurfaceProducer {
        val producer = flutter.createSurfaceProducer(lifecycle)
        // Flutter falls back to a SurfaceTexture on old or defective devices.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || producer.handlesCropAndRotation()) {
            return producer
        }
        return OffMainProducer(flutter.createImageTexture(), producer, worker, ::schedule)
    }

    override fun createSurfaceTexture(): TextureRegistry.SurfaceTextureEntry =
        flutter.createSurfaceTexture()

    override fun registerSurfaceTexture(
        surfaceTexture: android.graphics.SurfaceTexture,
    ): TextureRegistry.SurfaceTextureEntry = flutter.registerSurfaceTexture(surfaceTexture)

    override fun createImageTexture(): TextureRegistry.ImageTextureEntry =
        flutter.createImageTexture()

    override fun onTrimMemory(level: Int) = flutter.onTrimMemory(level)

    private fun schedule(producer: OffMainProducer) {
        val first =
            synchronized(waiting) {
                val wasEmpty = waiting.isEmpty()
                waiting.add(producer)
                wasEmpty
            }
        if (first) {
            main.post(::showWaiting)
        }
    }

    private fun showWaiting() {
        val ready = synchronized(waiting) { waiting.toList().also { waiting.clear() } }
        ready.forEach { it.show() }
    }

    fun dispose() {
        thread.quitSafely()
    }
}

/**
 * A surface whose frames are taken on [worker] and shown on the main thread.
 *
 * [lifecycle] is Flutter's own producer. Nothing draws into it (it allocates
 * its images lazily): it only reports when the surface must be dropped in the
 * background and made again on return.
 */
@RequiresApi(Build.VERSION_CODES.Q)
private class OffMainProducer(
    private val entry: TextureRegistry.ImageTextureEntry,
    private val lifecycle: TextureRegistry.SurfaceProducer,
    private val worker: Handler,
    private val schedule: (OffMainProducer) -> Unit,
) : TextureRegistry.SurfaceProducer {
    private var width = 1
    private var height = 1
    private var released = false

    // Guarded by `this`: the worker takes frames, the main thread shows them.
    private var reader: ImageReader? = null
    private var latest: Image? = null

    // Main thread only. Flutter never closes an image it has drawn.
    private val shown = ArrayDeque<Image>()

    override fun id(): Long = entry.id()

    override fun getWidth(): Int = width

    override fun getHeight(): Int = height

    override fun handlesCropAndRotation(): Boolean = false

    override fun scheduleFrame() = lifecycle.scheduleFrame()

    override fun setSize(
        width: Int,
        height: Int,
    ) {
        val newWidth = maxOf(1, width)
        val newHeight = maxOf(1, height)
        if (newWidth == this.width && newHeight == this.height) {
            return
        }
        this.width = newWidth
        this.height = newHeight
        closeReader()
    }

    override fun getSurface(): Surface {
        reader?.surface?.takeIf { it.isValid }?.let { return it }
        closeReader()
        val created = createReader()
        synchronized(this) { reader = created }
        return created.surface
    }

    override fun getForcedNewSurface(): Surface {
        closeReader()
        return surface
    }

    override fun setCallback(callback: TextureRegistry.SurfaceProducer.Callback?) {
        if (callback == null) {
            lifecycle.setCallback(null)
            return
        }
        lifecycle.setCallback(
            object : TextureRegistry.SurfaceProducer.Callback {
                override fun onSurfaceAvailable() = callback.onSurfaceAvailable()

                override fun onSurfaceCleanup() {
                    callback.onSurfaceCleanup()
                    closeReader()
                }
            },
        )
    }

    override fun release() {
        if (released) {
            return
        }
        released = true
        lifecycle.release()
        entry.release()
        closeReader()
    }

    private fun createReader(): ImageReader =
        ImageReader
            .newInstance(
                width,
                height,
                ImageFormat.PRIVATE,
                MAX_IMAGES,
                HardwareBuffer.USAGE_GPU_SAMPLED_IMAGE,
            ).apply { setOnImageAvailableListener(::takeFrame, worker) }

    /** Worker thread: keeps the newest frame, frees the one nobody showed. */
    private fun takeFrame(from: ImageReader) {
        synchronized(this) {
            if (from !== reader) {
                return
            }
            val image =
                try {
                    from.acquireLatestImage()
                } catch (e: IllegalStateException) {
                    Log.e(TAG, "acquireLatestImage failed: $e")
                    null
                } ?: return
            latest?.close()
            latest = image
        }
        schedule(this)
    }

    /** Main thread: hands the newest frame to Flutter. */
    fun show() {
        val image = synchronized(this) { latest.also { latest = null } } ?: return
        shown.addLast(image)
        entry.pushImage(image)
        while (shown.size > SHOWN_IMAGES) {
            shown.removeFirst().close()
        }
    }

    private fun closeReader() {
        synchronized(this) {
            latest = null
            // Closes every image taken from it.
            reader?.close()
            reader = null
        }
        shown.clear()
    }

    private companion object {
        const val TAG = "RiveTextures"

        // The image on screen, and the two before it that the GPU may still
        // be reading (Flutter's own margin).
        const val SHOWN_IMAGES = 3

        // Those, one being shown, one waiting and the two that
        // acquireLatestImage needs to skip a frame.
        const val MAX_IMAGES = SHOWN_IMAGES + 4
    }
}
