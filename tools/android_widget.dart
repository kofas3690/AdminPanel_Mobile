// Adds the two Android home-screen widgets (Health ring, Fleet counts) to the generated android/ project.
// Run inside the adminpanel_mobile folder:  dart run tools/android_widget.dart      Safe to run again (it rewrites its own files).
// It writes plain Android files (Kotlin, layouts, drawables, widget descriptions) and adds two <receiver> entries to
// AndroidManifest.xml. It does not touch anything else and needs no extra Gradle setting.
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
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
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
            m.getAppWidgetIds(android.content.ComponentName(c, FleetWidgetProvider::class.java)).size
        if (n > 0) return
        val e = prefs(c).edit()
        for (k in listOf("hw_name", "hw_score", "hw_level", "fl_total", "fl_healthy", "fl_warning", "fl_offline", "fl_alerts", "fl_time")) e.remove(k)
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

private fun levelColor(level: String): Int = when (level) {
    "ok" -> Color.parseColor("#16A34A")
    "warning" -> Color.parseColor("#D97706")
    "critical" -> Color.parseColor("#DC2626")
    else -> Color.parseColor("#94A3B8")
}

private fun ring(percent: Int, color: Int, size: Int): Bitmap {
    val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
    val canvas = Canvas(bmp)
    val stroke = size * 0.11f
    val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    paint.style = Paint.Style.STROKE
    paint.strokeWidth = stroke
    paint.strokeCap = Paint.Cap.ROUND
    val box = RectF(stroke / 2, stroke / 2, size - stroke / 2, size - stroke / 2)
    paint.color = Color.parseColor("#E2E8F0")
    canvas.drawArc(box, 0f, 360f, false, paint)
    if (percent > 0) {
        paint.color = color
        canvas.drawArc(box, -90f, 360f * percent.coerceAtMost(100) / 100f, false, paint)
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

class HealthWidgetProvider : AppWidgetProvider() {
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
                v.setTextViewText(resId(context, "hw_score", "id"), if (score < 0) (if (level == "offline") "Off" else "-") else "\$score%")
                v.setTextViewText(resId(context, "hw_caption", "id"), if (level == "none") "Open the app" else if (level == "offline") "Not reachable" else "Health")
                v.setImageViewBitmap(resId(context, "hw_ring", "id"), ring(if (score < 0) 0 else score, levelColor(level), 240))
                v.setOnClickPendingIntent(resId(context, "hw_root", "id"), openApp(context))
                manager.updateAppWidget(id, v)
            } catch (e: Exception) {
                // a widget that cannot draw keeps what it had
            }
        }
    }
}

class FleetWidgetProvider : AppWidgetProvider() {
    override fun onDisabled(context: Context) { markOffIfNone(context) }

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        if (ids.isNotEmpty()) markOn(context)
        for (id in ids) {
            try {
                val v = RemoteViews(context.packageName, resId(context, "widget_fleet", "layout"))
                val total = text(context, "fl_total", "0").toIntOrNull() ?: 0
                v.setTextViewText(resId(context, "fl_title", "id"), if (total == 0) "AdminPanel - open the app" else "Fleet - \$total server" + (if (total == 1) "" else "s"))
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
''';

const bg = '''<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#F7F8FB"/>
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
        android:textColor="#0F172A"
        android:textSize="12sp"
        android:textStyle="bold"/>
    <FrameLayout
        android:layout_width="64dp"
        android:layout_height="64dp"
        android:layout_marginTop="4dp"
        android:layout_marginBottom="4dp">
        <ImageView
            android:id="@+id/hw_ring"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:contentDescription="Health score"/>
        <TextView
            android:id="@+id/hw_score"
            android:layout_width="match_parent"
            android:layout_height="match_parent"
            android:gravity="center"
            android:text="-"
            android:textColor="#0F172A"
            android:textSize="16sp"
            android:textStyle="bold"/>
    </FrameLayout>
    <TextView
        android:id="@+id/hw_caption"
        android:layout_width="wrap_content"
        android:layout_height="wrap_content"
        android:text="Open the app"
        android:textColor="#64748B"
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
                android:textColor="#64748B"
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
        android:textColor="#0F172A"
        android:textSize="12sp"
        android:textStyle="bold"/>
    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:orientation="horizontal">
${fleetColumn('fl_healthy', '#16A34A', 'Healthy')}
${fleetColumn('fl_warning', '#D97706', 'Warning')}
${fleetColumn('fl_offline', '#64748B', 'Offline')}
${fleetColumn('fl_alerts', '#DC2626', 'Alerts')}
    </LinearLayout>
    <TextView
        android:id="@+id/fl_updated"
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:layout_marginTop="6dp"
        android:gravity="end"
        android:maxLines="1"
        android:text="Tap to open"
        android:textColor="#64748B"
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
  write('$res/drawable/widget_bg.xml', bg);
  write('$res/layout/widget_health.xml', healthLayout);
  write('$res/layout/widget_fleet.xml', fleetLayout());
  write('$res/xml/widget_health_info.xml', info('widget_health', 2, 2, 110, 110));
  write('$res/xml/widget_fleet_info.xml', info('widget_fleet', 4, 2, 250, 110));

  final mf = File('android/app/src/main/AndroidManifest.xml');
  if (!mf.existsSync()) {
    stderr.writeln('AndroidManifest.xml not found.');
    exit(1);
  }
  var t = mf.readAsStringSync();
  if (!t.contains(marker)) {
    final add = '\n        <!-- $marker -->${receiver(pkg, 'HealthWidgetProvider', 'AdminPanel health', 'widget_health_info')}${receiver(pkg, 'FleetWidgetProvider', 'AdminPanel fleet', 'widget_fleet_info')}\n    ';
    if (!t.contains('</application>')) {
      stderr.writeln('No </application> in AndroidManifest.xml.');
      exit(1);
    }
    t = t.replaceFirst('</application>', '$add</application>');
    mf.writeAsStringSync(t);
    stdout.writeln('Patched AndroidManifest.xml');
  } else {
    stdout.writeln('AndroidManifest.xml already has the widgets.');
  }
  stdout.writeln('Done. Run flutter run, then add the AdminPanel widget from your home screen.');
}
