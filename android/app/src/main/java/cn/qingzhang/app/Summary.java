package cn.qingzhang.app;

import android.app.*;
import android.appwidget.*;
import android.content.*;
import android.widget.RemoteViews;
import java.time.*;
import java.util.Calendar;

public class Summary extends AppWidgetProvider {
  static SharedPreferences prefs(Context c) {
    return c.getSharedPreferences("settings", 0);
  }

  static PendingIntent open(Context c) {
    return PendingIntent.getActivity(
        c, 0, new Intent(c, MainActivity.class), PendingIntent.FLAG_IMMUTABLE);
  }

  static void paintWidget(Context c) {
    SharedPreferences s = prefs(c);
    RemoteViews v = new RemoteViews(c.getPackageName(), R.layout.summary);
    v.setTextViewText(
        R.id.amount,
        (s.getBoolean("lock", false) || s.getBoolean("mask", false))
            ? "••••"
            : "¥ " + s.getString("total", "0.00"));
    if (!s.getBoolean("lock", false) && s.getBoolean("widgetPeople", true) && s.contains("count")) {
      v.setTextViewText(R.id.caption, "轻账 · 待收回 · " + s.getInt("count", 0) + " 人");
    }
    int mode = s.getInt("mode", 0);
    boolean dark =
        mode == 2 || mode == 0 && (c.getResources().getConfiguration().uiMode & 0x30) == 0x20;
    if (android.os.Build.VERSION.SDK_INT >= 31 && s.getBoolean("monet", true)) {
      v.setInt(
          R.id.panel,
          "setBackgroundResource",
          dark ? R.drawable.monet_dark : R.drawable.monet_light);

      int ink =
          c.getColor(
              dark ? android.R.color.system_accent1_100 : android.R.color.system_accent1_900);
      v.setTextColor(R.id.amount, ink);
      v.setTextColor(R.id.caption, ink);
    } else {
      int[] panels = {
        R.drawable.tone_0,
        R.drawable.tone_2,
        R.drawable.tone_4,
        R.drawable.tone_6,
        R.drawable.tone_8,
        R.drawable.tone_10,
        R.drawable.tone_12,
        R.drawable.tone_14,
        R.drawable.tone_16,
        R.drawable.tone_18
      };
      int[] ink = {
        0xff005949,
        0xff006351,
        0xff1a3685,
        0xff293a6d,
        0xff4d297a,
        0xff4e376d,
        0xff6e1e3e,
        0xff63293d,
        0xff583500,
        0xff623b00
      };
      int i = s.getInt("hue", 0) * 2 + (dark ? 1 : 0);
      v.setInt(R.id.panel, "setBackgroundResource", panels[i]);
      v.setTextColor(R.id.amount, ink[i]);
      v.setTextColor(R.id.caption, ink[i]);
    }
    v.setOnClickPendingIntent(R.id.panel, open(c));
    AppWidgetManager.getInstance(c).updateAppWidget(new ComponentName(c, Summary.class), v);
  }

  static void update(Context c) {
    paintWidget(c);
    SharedPreferences s = prefs(c);
    AlarmManager am = c.getSystemService(AlarmManager.class);
    PendingIntent pi =
        PendingIntent.getBroadcast(
            c,
            0,
            new Intent(c, Summary.class).setAction("cn.qingzhang.REVIEW"),
            PendingIntent.FLAG_IMMUTABLE);
    am.cancel(pi);
    if (!s.getBoolean("notify", false) || s.getString("next", "").isEmpty()) {
      c.getSystemService(NotificationManager.class).cancel(42);
      return;
    }
    Calendar time = Calendar.getInstance();
    time.set(Calendar.HOUR_OF_DAY, s.getInt("hour", 9));
    time.set(Calendar.MINUTE, 0);
    time.set(Calendar.SECOND, 0);
    if (time.getTimeInMillis() <= System.currentTimeMillis()) time.add(Calendar.DATE, 1);
    am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time.getTimeInMillis(), pi);
  }

  @Override
  public void onReceive(Context c, Intent i) {
    super.onReceive(c, i);
    SharedPreferences s = prefs(c);
    String next = s.getString("next", "");
    if ("cn.qingzhang.REVIEW".equals(i.getAction())
        && s.getBoolean("notify", false)
        && !next.isEmpty()
        && next.compareTo(LocalDate.now().toString()) <= 0) {
      NotificationManager nm = c.getSystemService(NotificationManager.class);
      nm.createNotificationChannel(
          new NotificationChannel("review", "还款提醒", NotificationManager.IMPORTANCE_DEFAULT));
      nm.notify(
          42,
          new Notification.Builder(c, "review")
              .setSmallIcon(R.drawable.bell)
              .setContentTitle("轻账")
              .setContentText("有到期或长期未还的账目")
              .setContentIntent(open(c))
              .setAutoCancel(true)
              .build());
    }
    update(c);
  }
}
