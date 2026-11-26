// Adds the three Android home-screen widgets (Health dial, Fleet counts, Resources dials) to the generated android/ project.
// Run inside the adminpanel_mobile folder:  dart run tools/android_widget.dart      Safe to run again (it rewrites its own files).
// It writes plain Android files (Kotlin, layouts, drawables, widget descriptions) and adds <receiver> entries to
// AndroidManifest.xml (only the ones it does not have yet). It does not touch anything else and needs no extra Gradle setting.
import 'dart:io';

const marker = 'adminpanel-widgets';

String? findApplicationId() {
  for (final p in ['android/app/build.gradle.kts', 'android/app/build.gradle']) {
    final f = File(p);
    if (!f.existsSync()) continue;
    final m = RegExp(r'''applicationId\s*=?\s*["']([^"']+)["']''').firstMatch(f.readAsStringSync());
    if (m != null) return m.group(1);
  }
  return null;
}

void write(String path, String text) {
  final f = File(path);
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(text);
  stdout.writeln('Wrote $path');
}

String kotlin(String pkg) => '''
package $pkg

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.BlurMaskFilter
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.SweepGradient
import android.graphics.Typeface
import android.widget.RemoteViews
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

// $marker: written by tools/android_widget.dart. Reads the plain-text values the app saves (name, score, counts) and draws them.
// It never sees an address, a token or an alert text, and it only opens the app when tapped.

private const val PREFS = "HomeWidgetPreferences"

private fun text(c: Context, key: String, def: String = ""): String =
    try { c.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(key, def) ?: def } catch (e: Exception) { def }

private fun prefs(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

// Putting a widget on the home screen switches the feature on (unless the person switched it off in the app, which is remembered).
private fun markOn(c: Context) {
    try {
        val p = prefs(c)
        if (!p.contains("widget_enabled")) p.edit().putString("widget_enabled", "true").apply()
    } catch (e: Exception) {
    }
}

// When the last widget is removed, the feature is off again and what was saved for it is wiped.
private fun markOffIfNone(c: Context) {
    try {
        val m = AppWidgetManager.getInstance(c)
        val n = m.getAppWidgetIds(android.content.ComponentName(c, HealthWidgetProvider::class.java)).size +
            m.getAppWidgetIds(android.content.ComponentName(c, FleetWidgetProvider::class.java)).size +
            m.getAppWidgetIds(android.content.ComponentName(c, ResourcesWidgetProvider::class.java)).size
        if (n > 0) return
        val e = prefs(c).edit()
        for (k in listOf("rs_cpu", "rs_cpu_text", "rs_mem", "rs_mem_text", "rs_disk", "rs_disk_text", "hw_name", "hw_score", "hw_level", "fl_total", "fl_healthy", "fl_warning", "fl_offline", "fl_alerts", "fl_time")) e.remove(k)
        e.remove("widget_enabled").apply()
    } catch (ex: Exception) {
    }
}

private fun resId(c: Context, name: String, type: String): Int = c.resources.getIdentifier(name, type, c.packageName)

private fun openApp(c: Context): PendingIntent {
    val i = c.packageManager.getLaunchIntentForPackage(c.packageName) ?: Intent()
    i.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED)
    return PendingIntent.getActivity(c, 0, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
}

private fun rgb(hex: String): Int = Color.parseColor(hex)

private val COOL = intArrayOf(rgb("#22D3EE"), rgb("#34D399"), rgb("#FACC15"))
private val WARM = intArrayOf(rgb("#22D3EE"), rgb("#4ADE80"), rgb("#FACC15"), rgb("#FB923C"), rgb("#F472B6"))
private val AMBER = intArrayOf(rgb("#FACC15"), rgb("#FB923C"))
private val RED = intArrayOf(rgb("#FB923C"), rgb("#F43F5E"))
private val GREY = intArrayOf(rgb("#6B7280"), rgb("#6B7280"))

// Health: calm colours when well, amber when it needs a look, red when critical. Resources: calm until 75 percent busy, then warm.
private fun levelColors(level: String): IntArray = when (level) {
    "ok" -> COOL
    "warning" -> AMBER
    "critical" -> RED
    else -> GREY
}

private fun busyColors(percent: Int): IntArray = if (percent >= 75) WARM else COOL

private fun mixInt(a: Int, b: Int, f: Float): Int = (a + (b - a) * f).toInt()

private fun sample(cols: IntArray, t: Float): Int {
    val x = t.coerceIn(0f, 1f) * (cols.size - 1)
    val i = Math.min(x.toInt(), cols.size - 2)
    val f = x - i
    val a = cols[i]
    val b = cols[i + 1]
    return Color.rgb(mixInt(Color.red(a), Color.red(b), f), mixInt(Color.green(a), Color.green(b), f), mixInt(Color.blue(a), Color.blue(b), f))
}

// Small line icons: 1 processor, 2 memory, 3 disk, 0 none.
private fun icon(cv: Canvas, kind: Int, cx: Float, cy: Float, u: Float, muted: Int) {
    if (kind == 0) return
    val p = Paint(Paint.ANTI_ALIAS_FLAG)
    p.style = Paint.Style.STROKE
    p.strokeWidth = u * 0.16f
    p.color = muted
    when (kind) {
        1 -> { cv.drawRect(cx - u * 0.5f, cy - u * 0.5f, cx + u * 0.5f, cy + u * 0.5f, p); cv.drawRect(cx - u * 0.22f, cy - u * 0.22f, cx + u * 0.22f, cy + u * 0.22f, p) }
        2 -> { cv.drawRect(cx - u * 0.65f, cy - u * 0.35f, cx + u * 0.65f, cy + u * 0.35f, p); cv.drawLine(cx - u * 0.3f, cy, cx + u * 0.3f, cy, p) }
        else -> { cv.drawRect(cx - u * 0.55f, cy - u * 0.45f, cx + u * 0.55f, cy + u * 0.45f, p); cv.drawLine(cx - u * 0.55f, cy + u * 0.12f, cx + u * 0.55f, cy + u * 0.12f, p) }
    }
}

// The gauge from the app's Overview: a thin gradient arc that opens at the bottom (270 degrees), fine dots around it, a soft glow,
// a small icon, the number in a light weight and a small unit under it. percent below 0 draws an empty dial.
private fun isNight(c: Context): Boolean =
    (c.resources.configuration.uiMode and android.content.res.Configuration.UI_MODE_NIGHT_MASK) == android.content.res.Configuration.UI_MODE_NIGHT_YES

private fun dial(night: Boolean, size: Int, percent: Int, cols: IntArray, number: String, unit: String, iconKind: Int): Bitmap {
    val ink = rgb(if (night) "#EDEDED" else "#0F172A")
    val muted = rgb(if (night) "#9A9A9A" else "#64748B")
    val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val cv = Canvas(bmp)
    val s = size.toFloat()
    val cx = s / 2
    val cy = s / 2
    val stroke = s * 0.055f
    val r = s / 2 - s * 0.12f
    val box = RectF(cx - r, cy - r, cx + r, cy + r)
    val f = if (percent < 0) 0f else percent.coerceAtMost(100) / 100f
    val dots = Paint(Paint.ANTI_ALIAS_FLAG)
    for (i in 0 until 46) {
        val t = i / 45f
        val a = Math.toRadians(135.0 + 270.0 * t)
        val lit = f > 0f && t <= f
        dots.color = if (lit) sample(cols, t) else muted
        dots.alpha = if (lit) 200 else 70
        cv.drawCircle(cx + (Math.cos(a) * (r + s * 0.09f)).toFloat(), cy + (Math.sin(a) * (r + s * 0.09f)).toFloat(), if (lit) s * 0.012f else s * 0.01f, dots)
    }
    val track = Paint(Paint.ANTI_ALIAS_FLAG)
    track.style = Paint.Style.STROKE
    track.strokeWidth = stroke
    track.strokeCap = Paint.Cap.ROUND
    track.color = rgb(if (night) "#343434" else "#CBD5E1")
    track.alpha = if (night) 150 else 200
    cv.drawArc(box, 135f, 270f, false, track)
    if (f > 0f) {
        val pos = FloatArray(cols.size + 1)
        val col = IntArray(cols.size + 1)
        for (i in cols.indices) { pos[i] = 0.75f * i / (cols.size - 1); col[i] = cols[i] }
        pos[cols.size] = 1f
        col[cols.size] = cols[cols.size - 1]
        val shader = SweepGradient(cx, cy, col, pos)
        val m = Matrix()
        m.postRotate(135f, cx, cy)
        shader.setLocalMatrix(m)
        val glow = Paint(Paint.ANTI_ALIAS_FLAG)
        glow.style = Paint.Style.STROKE
        glow.strokeWidth = stroke * 2f
        glow.strokeCap = Paint.Cap.ROUND
        glow.shader = shader
        glow.alpha = 90
        glow.maskFilter = BlurMaskFilter(s * 0.05f, BlurMaskFilter.Blur.NORMAL)
        if (night) cv.drawArc(box, 135f, 270f * f, false, glow)
        val arc = Paint(Paint.ANTI_ALIAS_FLAG)
        arc.style = Paint.Style.STROKE
        arc.strokeWidth = stroke
        arc.strokeCap = Paint.Cap.ROUND
        arc.shader = shader
        cv.drawArc(box, 135f, 270f * f, false, arc)
    }
    icon(cv, iconKind, cx, cy - s * 0.2f, s * 0.07f, muted)
    val num = Paint(Paint.ANTI_ALIAS_FLAG)
    num.typeface = Typeface.create("sans-serif-light", Typeface.NORMAL)
    num.color = ink
    num.textAlign = Paint.Align.CENTER
    num.textSize = if (number.length > 3) s * 0.2f else s * 0.27f
    cv.drawText(number, cx, cy + s * 0.08f, num)
    if (unit.isNotEmpty()) {
        val un = Paint(Paint.ANTI_ALIAS_FLAG)
        un.color = muted
        un.textAlign = Paint.Align.CENTER
        un.textSize = s * 0.095f
        cv.drawText(unit, cx, cy + s * 0.24f, un)
    }
    return bmp
}

private fun updatedLine(c: Context): String {
    val t = text(c, "fl_time", "0").toLongOrNull() ?: 0L
    if (t <= 0L) return "Tap to open"
    val clock = SimpleDateFormat("HH:mm", Locale.getDefault()).format(Date(t * 1000))
    val old = System.currentTimeMillis() / 1000 - t > 3 * 3600
    return if (old) "Not updated since \$clock" else "Updated \$clock - tap to open"
}

// Resizing a widget (the launcher's handles) redraws it; the layouts stretch with the widget.
abstract class ResizableProvider : AppWidgetProvider() {
    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, newOptions: android.os.Bundle) {
        try { onUpdate(context, manager, intArrayOf(id)) } catch (e: Exception) { }
    }
}

class HealthWidgetProvider : ResizableProvider() {
    override fun onDisabled(context: Context) { markOffIfNone(context) }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) markOn(context)
        for (id in ids) {
            try {
                val v = RemoteViews(context.packageName, resId(context, "widget_health", "layout"))
                val name = text(context, "hw_name")
                val score = text(context, "hw_score", "-1").toIntOrNull() ?: -1
                val level = text(context, "hw_level", "none")
                v.setTextViewText(resId(context, "hw_name", "id"), if (name.isEmpty()) "AdminPanel" else name)
                v.setTextViewText(resId(context, "hw_caption", "id"), if (level == "none") "Open the app" else if (level == "offline") "Not reachable" else "Health")
                val shown = if (score < 0) (if (level == "offline") "Off" else "-") else score.toString()
                v.setImageViewBitmap(resId(context, "hw_ring", "id"), dial(isNight(context), 300, score, levelColors(level), shown, if (score < 0) "" else "%", 0))
                v.setOnClickPendingIntent(resId(context, "hw_root", "id"), openApp(context))
                manager.updateAppWidget(id, v)
            } catch (e: Exception) {
                // a widget that cannot draw keeps what it had
            }
        }
    }
}

class FleetWidgetProvider : ResizableProvider() {
    override fun onDisabled(context: Context) { markOffIfNone(context) }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) markOn(context)
        for (id in ids) {
            try {
                val v = RemoteViews(context.packageName, resId(context, "widget_fleet", "layout"))
                val total = text(context, "fl_total", "0").toIntOrNull() ?: 0
                val behind = text(context, "fl_behind", "0").toIntOrNull() ?: 0
                v.setTextViewText(resId(context, "fl_title", "id"), if (total == 0) "AdminPanel - open the app to load" else "Fleet - \$total server" + (if (total == 1) "" else "s") + (if (behind > 0) " - \$behind behind" else ""))
                v.setTextViewText(resId(context, "fl_healthy", "id"), text(context, "fl_healthy", "0"))
                v.setTextViewText(resId(context, "fl_warning", "id"), text(context, "fl_warning", "0"))
                v.setTextViewText(resId(context, "fl_offline", "id"), text(context, "fl_offline", "0"))
                v.setTextViewText(resId(context, "fl_alerts", "id"), text(context, "fl_alerts", "0"))
                v.setTextViewText(resId(context, "fl_updated", "id"), updatedLine(context))
                v.setOnClickPendingIntent(resId(context, "fl_root", "id"), openApp(context))
                manager.updateAppWidget(id, v)
            } catch (e: Exception) {
            }
        }
    }
}

class ResourcesWidgetProvider : ResizableProvider() {
    override fun onDisabled(context: Context) { markOffIfNone(context) }

    private fun one(context: Context, v: RemoteViews, img: String, valueId: String, key: String, textKey: String, kind: Int) {
        val p = text(context, key, "-1").toIntOrNull() ?: -1
        val t = text(context, textKey, "")
        v.setImageViewBitmap(resId(context, img, "id"), dial(isNight(context), 300, p, if (p < 0) GREY else busyColors(p), if (p < 0) "-" else p.toString(), if (p < 0) "" else "%", kind))
        v.setTextViewText(resId(context, valueId, "id"), t)
    }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) markOn(context)
        for (id in ids) {
            try {
                val v = RemoteViews(context.packageName, resId(context, "widget_resources", "layout"))
                val name = text(context, "hw_name")
                val hasData = (text(context, "rs_cpu", "-1").toIntOrNull() ?: -1) >= 0 || (text(context, "rs_mem", "-1").toIntOrNull() ?: -1) >= 0
                v.setTextViewText(resId(context, "rs_title", "id"), if (name.isNotEmpty()) name else if (hasData) "AdminPanel" else "AdminPanel - open the app")
                one(context, v, "rs_cpu_img", "rs_cpu_val", "rs_cpu", "rs_cpu_text", 1)
                one(context, v, "rs_mem_img", "rs_mem_val", "rs_mem", "rs_mem_text", 2)
                one(context, v, "rs_disk_img", "rs_disk_val", "rs_disk", "rs_disk_text", 3)
                v.setTextViewText(resId(context, "rs_updated", "id"), updatedLine(context))
                v.setOnClickPendingIntent(resId(context, "rs_root", "id"), openApp(context))
                manager.updateAppWidget(id, v)
            } catch (e: Exception) {
            }
        }
    }
}
''';

const colorsDay = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ap_bg_top">#FFFFFF</color>
    <color name="ap_bg_bottom">#EEF1F6</color>
    <color name="ap_ink">#0F172A</color>
    <color name="ap_muted">#64748B</color>
    <color name="ap_good">#16A34A</color>
    <color name="ap_warn">#D97706</color>
    <color name="ap_off">#64748B</color>
    <color name="ap_bad">#DC2626</color>
</resources>
''';

const colorsNight = '''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ap_bg_top">#202020</color>
    <color name="ap_bg_bottom">#191919</color>
    <color name="ap_ink">#EDEDED</color>
    <color name="ap_muted">#9A9A9A</color>
    <color name="ap_good">#4ADE80</color>
    <color name="ap_warn">#FBBF24</color>
    <color name="ap_off">#9A9A9A</color>
    <color name="ap_bad">#F87171</color>
</resources>
''';

const bg = '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <gradient android:angle="270" android:startColor="@color/ap_bg_top" android:endColor="@color/ap_bg_bottom"/>
    <corners android:radius="22dp"/>
</shape>
''';

const healthLayout = '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/hw_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center"
    android:orientation="vertical"
    android:padding="10dp">
    <TextView
        android:id="@+id/hw_name"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:maxLines="1"
        android:ellipsize="end"
        android:text="AdminPanel"
        android:textColor="@color/ap_ink"
        android:textSize="12sp"
        android:textStyle="bold"/>
    <ImageView
        android:id="@+id/hw_ring"
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:scaleType="fitCenter"
        android:layout_marginTop="2dp"
        android:layout_marginBottom="2dp"
        android:contentDescription="Health score"/>
    <TextView
        android:id="@+id/hw_caption"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="Open the app"
        android:textColor="@color/ap_muted"
        android:textSize="11sp"/>
</LinearLayout>
''';

String fleetColumn(String id, String color, String label) => '''
        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="wrap_content"
            android:layout_weight="1"
            android:gravity="center"
            android:orientation="vertical">
            <TextView
                android:id="@+id/$id"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:text="0"
                android:textColor="$color"
                android:textSize="22sp"
                android:textStyle="bold"/>
            <TextView
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:text="$label"
                android:textColor="@color/ap_muted"
                android:textSize="11sp"/>
        </LinearLayout>''';

String fleetLayout() => '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/fl_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center_vertical"
    android:orientation="vertical"
    android:padding="14dp">
    <TextView
        android:id="@+id/fl_title"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:maxLines="1"
        android:ellipsize="end"
        android:text="AdminPanel - open the app"
        android:textColor="@color/ap_ink"
        android:textSize="12sp"
        android:textStyle="bold"/>
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:orientation="horizontal">
${fleetColumn('fl_healthy', '@color/ap_good', 'Healthy')}
${fleetColumn('fl_warning', '@color/ap_warn', 'Warning')}
${fleetColumn('fl_offline', '@color/ap_off', 'Offline')}
${fleetColumn('fl_alerts', '@color/ap_bad', 'Alerts')}
    </LinearLayout>
    <TextView
        android:id="@+id/fl_updated"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:gravity="end"
        android:maxLines="1"
        android:text="Tap to open"
        android:textColor="@color/ap_muted"
        android:textSize="10sp"/>
</LinearLayout>
''';

const resourcesLayout = '''<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:id="@+id/rs_root"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="@drawable/widget_bg"
    android:gravity="center_vertical"
    android:orientation="vertical"
    android:padding="12dp">
    <TextView
        android:id="@+id/rs_title"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:maxLines="1"
        android:ellipsize="end"
        android:text="AdminPanel - open the app"
        android:textColor="@color/ap_ink"
        android:textSize="12sp"
        android:textStyle="bold"/>
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="0dp"
        android:layout_weight="1"
        android:layout_marginTop="4dp"
        android:orientation="horizontal">
        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="match_parent"
            android:layout_weight="1"
            android:gravity="center_horizontal"
            android:orientation="vertical">
            <ImageView
                android:id="@+id/rs_cpu_img"
                android:layout_width="match_parent"
                android:layout_height="0dp"
                android:layout_weight="1"
                android:scaleType="fitCenter"
                android:contentDescription="CPU"/>
            <TextView
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:text="CPU"
                android:textColor="@color/ap_muted"
                android:textSize="10sp"/>
            <TextView
                android:id="@+id/rs_cpu_val"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:text=""
                android:textColor="@color/ap_ink"
                android:textSize="11sp"/>
        </LinearLayout>
        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="match_parent"
            android:layout_weight="1"
            android:gravity="center_horizontal"
            android:orientation="vertical">
            <ImageView
                android:id="@+id/rs_mem_img"
                android:layout_width="match_parent"
                android:layout_height="0dp"
                android:layout_weight="1"
                android:scaleType="fitCenter"
                android:contentDescription="Memory"/>
            <TextView
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:text="Memory"
                android:textColor="@color/ap_muted"
                android:textSize="10sp"/>
            <TextView
                android:id="@+id/rs_mem_val"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:text=""
                android:textColor="@color/ap_ink"
                android:textSize="11sp"/>
        </LinearLayout>
        <LinearLayout
            android:layout_width="0dp"
            android:layout_height="match_parent"
            android:layout_weight="1"
            android:gravity="center_horizontal"
            android:orientation="vertical">
            <ImageView
                android:id="@+id/rs_disk_img"
                android:layout_width="match_parent"
                android:layout_height="0dp"
                android:layout_weight="1"
                android:scaleType="fitCenter"
                android:contentDescription="Disk"/>
            <TextView
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:text="Disk"
                android:textColor="@color/ap_muted"
                android:textSize="10sp"/>
            <TextView
                android:id="@+id/rs_disk_val"
                android:layout_width="wrap_content"
                android:layout_height="wrap_content"
                android:maxLines="1"
                android:text=""
                android:textColor="@color/ap_ink"
                android:textSize="11sp"/>
        </LinearLayout>
    </LinearLayout>
    <TextView
        android:id="@+id/rs_updated"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:gravity="end"
        android:maxLines="1"
        android:text="Tap to open"
        android:textColor="@color/ap_muted"
        android:textSize="10sp"/>
</LinearLayout>
''';

String info(String layout, int cw, int ch, int minW, int minH) => '''<?xml version="1.0" encoding="utf-8"?>
<appwidget-provider xmlns:android="http://schemas.android.com/apk/res/android"
    android:initialLayout="@layout/$layout"
    android:minWidth="${minW}dp"
    android:minHeight="${minH}dp"
    android:targetCellWidth="$cw"
    android:targetCellHeight="$ch"
    android:minResizeWidth="${minW ~/ 2}dp"
    android:minResizeHeight="${minH ~/ 2}dp"
    android:resizeMode="horizontal|vertical"
    android:updatePeriodMillis="0"
    android:widgetCategory="home_screen"/>
''';

String receiver(String pkg, String cls, String label, String xml) => '''
        <receiver android:name="$pkg.$cls" android:exported="false" android:label="$label">
            <intent-filter>
                <action android:name="android.appwidget.action.APPWIDGET_UPDATE"/>
            </intent-filter>
            <meta-data android:name="android.appwidget.provider" android:resource="@xml/$xml"/>
        </receiver>''';

void main() {
  final pkg = findApplicationId();
  if (pkg == null) {
    stderr.writeln('Could not find applicationId in android/app/build.gradle(.kts). Run the setup script first, from the adminpanel_mobile folder.');
    exit(1);
  }
  const res = 'android/app/src/main/res';
  write('android/app/src/main/kotlin/${pkg.replaceAll('.', '/')}/AdminPanelWidgets.kt', kotlin(pkg));
  write('$res/values/adminpanel_widget_colors.xml', colorsDay);
  write('$res/values-night/adminpanel_widget_colors.xml', colorsNight);
  write('$res/drawable/widget_bg.xml', bg);
  write('$res/layout/widget_health.xml', healthLayout);
  write('$res/layout/widget_fleet.xml', fleetLayout());
  write('$res/layout/widget_resources.xml', resourcesLayout);
  write('$res/xml/widget_health_info.xml', info('widget_health', 2, 2, 110, 110));
  write('$res/xml/widget_fleet_info.xml', info('widget_fleet', 4, 2, 250, 110));
  write('$res/xml/widget_resources_info.xml', info('widget_resources', 4, 2, 250, 130));

  final mf = File('android/app/src/main/AndroidManifest.xml');
  if (!mf.existsSync()) {
    stderr.writeln('AndroidManifest.xml not found.');
    exit(1);
  }
  var t = mf.readAsStringSync();
  if (!t.contains('</application>')) {
    stderr.writeln('No </application> in AndroidManifest.xml.');
    exit(1);
  }
  final wanted = {
    'HealthWidgetProvider': receiver(pkg, 'HealthWidgetProvider', 'AdminPanel health', 'widget_health_info'),
    'FleetWidgetProvider': receiver(pkg, 'FleetWidgetProvider', 'AdminPanel fleet', 'widget_fleet_info'),
    'ResourcesWidgetProvider': receiver(pkg, 'ResourcesWidgetProvider', 'AdminPanel resources', 'widget_resources_info'),
  };
  var add = '';
  for (final e in wanted.entries) {
    if (!t.contains('$pkg.${e.key}"')) add += e.value;
  }
  if (add.isEmpty) {
    stdout.writeln('AndroidManifest.xml already has the widgets.');
  } else {
    final head = t.contains(marker) ? '' : '\n        <!-- $marker -->';
    t = t.replaceFirst('</application>', '$head$add\n    </application>');
    mf.writeAsStringSync(t);
    stdout.writeln('Patched AndroidManifest.xml');
  }
  stdout.writeln('Done. Run flutter run, then add an AdminPanel widget (Health, Fleet or Resources) from your home screen.');
}
