package com.elaundrysewa.elaundry_sewa

import android.graphics.Bitmap
import android.graphics.Canvas
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.view.View
import io.flutter.embedding.android.FlutterActivity
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Android 12 and later hand their splash over once the app has drawn, with the app's loader underneath.
        // Phones draw the splash icon differently: most show the app's splash picture (the mark with the name), at
        // different sizes, and some (OnePlus, Oppo, Realme) show the app icon instead. So tell the loader where the
        // light parts of what Android drew are (lib/splash.dart), for it to start from exactly that, then fade the
        // splash out over it.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            splashScreen.setOnExitAnimationListener { splash ->
                try {
                    val icon = splash.iconView
                    val engine = flutterEngine
                    val drawn = icon?.let { lightPartOf(it) }
                    if (icon != null && engine != null && drawn != null) {
                        val at = IntArray(2).also { icon.getLocationOnScreen(it) }
                        val origin = IntArray(2).also { findViewById<View>(FLUTTER_VIEW_ID)?.getLocationOnScreen(it) }
                        val density = resources.displayMetrics.density.toDouble()
                        val where = mapOf(
                            "left" to (at[0] - origin[0] + drawn[0]) / density,
                            "top" to (at[1] - origin[1] + drawn[1]) / density,
                            "width" to (drawn[2] - drawn[0] + 1) / density,
                            "height" to (drawn[3] - drawn[1] + 1) / density,
                        )
                        Log.d("ELaundrySplash", "icon view ${icon.width}x${icon.height}px, drawn at $where")
                        MethodChannel(engine.dartExecutor.binaryMessenger, "elaundry/splash").invokeMethod("drawn", where)
                    }
                } catch (e: Exception) {
                    Log.w("ELaundrySplash", "could not say what the splash shows", e)
                } finally {
                    // The icon can sit in a surface of its own, which a parent's fade doesn't reach: fade it too.
                    splash.iconView?.animate()?.alpha(0f)?.setStartDelay(80)?.setDuration(220)?.start()
                    splash.animate().alpha(0f).setStartDelay(80).setDuration(220).withEndAction { splash.remove() }.start()
                }
            }
        }
    }

    /** The box around the light pixels (the ivory and gold) of [view] as it draws, left, top, right, bottom in its own
     *  pixels; null if it draws none, such as when it shows a surface of its own. */
    private fun lightPartOf(view: View): IntArray? {
        val w = view.width
        val h = view.height
        if (w <= 0 || h <= 0) return null
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(bitmap))
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)
        bitmap.recycle()
        var left = w
        var top = h
        var right = -1
        var bottom = -1
        for (y in 0 until h) {
            for (x in 0 until w) {
                val c = pixels[y * w + x]
                if ((c ushr 24) > 128 && (c shr 16 and 255) + (c shr 8 and 255) + (c and 255) > 300) {
                    if (x < left) left = x
                    if (x > right) right = x
                    if (y < top) top = y
                    if (y > bottom) bottom = y
                }
            }
        }
        return if (right < 0) null else intArrayOf(left, top, right, bottom)
    }
}
