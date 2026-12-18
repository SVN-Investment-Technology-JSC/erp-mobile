package com.savina.epcall;

import android.app.KeyguardManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Person;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.media.AudioManager;
import android.os.Build;
import android.os.PowerManager;
import android.provider.Settings;
import android.util.Log;

/**
 * Dựng/huỷ thông báo cuộc gọi đến kiểu điện thoại (CallStyle, chuông + rung lặp, toàn màn hình). Dùng chung cho kênh Flutter
 * ({@link EpCallRingPlugin}) và cho đường native thuần ({@link EpCallPushHandler}, chạy ngay khi FCM đến, không chờ engine Flutter).
 */
public final class EpCallNotifier {
  private static final String TAG = "EpCallRing";
  private static final String CHANNEL_ID = EpCallRingPlugin.CHANNEL_ID;
  private static final String OLD_CHANNEL_ID = EpCallRingPlugin.OLD_CHANNEL_ID;
  private static final int NOTIFICATION_ID = EpCallRingPlugin.NOTIFICATION_ID;
  private static final long[] VIBRATION = EpCallRingPlugin.VIBRATION;

  // Khoá/Action của flutter_local_notifications (xem FlutterLocalNotificationsPlugin / ActionBroadcastReceiver).
  private static final String FLN_SELECT_NOTIFICATION = "SELECT_NOTIFICATION";
  private static final String FLN_SELECT_FOREGROUND_ACTION = "SELECT_FOREGROUND_NOTIFICATION";
  private static final String FLN_ACTION_RECEIVER = "com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver";
  private static final String FLN_ACTION_TAPPED =
      "com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver.ACTION_TAPPED";
  private static final String EXTRA_ID = "notificationId";
  private static final String EXTRA_ACTION_ID = "actionId";
  private static final String EXTRA_PAYLOAD = "payload";
  private static final String EXTRA_CANCEL = "cancelNotification";

  private final Context context;

  public EpCallNotifier(Context context) {
    this.context = context.getApplicationContext() != null ? context.getApplicationContext() : context;
  }

  private NotificationManager manager() {
    return (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
  }

  public void cancel() {
    manager().cancel(NOTIFICATION_ID);
  }

  /** Kênh MỚI (Android không cho sửa âm thanh/mức ưu tiên của kênh đã tạo). Bỏ kênh cũ để Cài đặt không có hai mục trùng. */
  private void ensureChannel(NotificationManager nm) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
    if (nm.getNotificationChannel(CHANNEL_ID) != null) return;
    NotificationChannel ch = new NotificationChannel(CHANNEL_ID, "Cuộc gọi đến", NotificationManager.IMPORTANCE_HIGH);
    ch.setDescription("Đổ chuông và rung khi có cuộc gọi thoại/video hoặc lời mời họp nội bộ");
    ch.setSound(Settings.System.DEFAULT_RINGTONE_URI, EpCallRingPlugin.ringAttributes());
    ch.enableVibration(true);
    ch.setVibrationPattern(VIBRATION);
    ch.setLockscreenVisibility(Notification.VISIBILITY_PUBLIC);
    ch.setShowBadge(false);
    nm.createNotificationChannel(ch);
    try {
      nm.deleteNotificationChannel(OLD_CHANNEL_ID);
    } catch (Exception ignored) {
    }
  }

  private int smallIcon() {
    int id = context.getResources().getIdentifier("ic_stat_notification", "drawable", context.getPackageName());
    return id != 0 ? id : context.getApplicationInfo().icon;
  }

  private static int immutable() {
    return PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE;
  }

  private Intent launchIntent(String action, String actionId, String payload, boolean cancel) {
    Intent intent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
    if (intent == null) return null;
    intent.setAction(action);
    intent.putExtra(EXTRA_ID, NOTIFICATION_ID);
    intent.putExtra(EXTRA_ACTION_ID, actionId);
    intent.putExtra(EXTRA_PAYLOAD, payload);
    intent.putExtra(EXTRA_CANCEL, cancel);
    return intent;
  }

  private PendingIntent activityIntent(String action, String actionId, String payload, boolean cancel, int requestCode) {
    Intent intent = launchIntent(action, actionId, payload, cancel);
    if (intent == null) return null;
    return PendingIntent.getActivity(context, requestCode, intent, immutable());
  }

  /**
   * Hiện màn cuộc gọi đến của app LÊN TRÊN ứng dụng đang dùng, như Zalo. Lý do: máy đang mở khoá và sáng màn hình thì Android chỉ
   * hiện thông báo nổi (heads-up) chứ không mở toàn màn hình; nhiều máy (Vivo, Oppo, Xiaomi...) tắt "thông báo nổi" sẵn nên chỉ
   * thấy RUNG mà không thấy gì. Android 10+ chỉ cho app ở nền mở màn hình khi người dùng đã cấp "Hiển thị trên ứng dụng khác"
   * (app nhắc bật trong hướng dẫn nhận cuộc gọi); chưa cấp thì giữ như cũ (thông báo + toàn màn hình khi khoá).
   * Bỏ qua khi: app đang mở (màn trong app đã đổ chuông), màn hình tắt / máy khoá mà toàn màn hình được phép (hệ thống tự mở).
   */
  private void showOverOtherApps(Args a) {
    try {
      if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M || !Settings.canDrawOverlays(context)) return;
      if (EpCallPushHandler.isApplicationForeground(context)) return;
      PowerManager pm = (PowerManager) context.getSystemService(Context.POWER_SERVICE);
      KeyguardManager km = (KeyguardManager) context.getSystemService(Context.KEYGUARD_SERVICE);
      boolean screenOn = pm == null || pm.isInteractive();
      boolean locked = km != null && km.isKeyguardLocked();
      boolean fullScreenAllowed = Build.VERSION.SDK_INT < 34 || manager().canUseFullScreenIntent();
      if ((!screenOn || locked) && fullScreenAllowed) return;
      Intent intent = launchIntent(FLN_SELECT_NOTIFICATION, a.showActionId, a.payload, false);
      if (intent == null) return;
      intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_REORDER_TO_FRONT);
      context.startActivity(intent);
    } catch (Exception e) {
      Log.w(TAG, "show over other apps failed", e);
    }
  }

  private PendingIntent declineIntent(String actionId, String payload, int requestCode) {
    Intent intent = new Intent(FLN_ACTION_TAPPED);
    intent.setComponent(new ComponentName(context.getPackageName(), FLN_ACTION_RECEIVER));
    intent.putExtra(EXTRA_ID, NOTIFICATION_ID);
    intent.putExtra(EXTRA_ACTION_ID, actionId);
    intent.putExtra(EXTRA_PAYLOAD, payload);
    intent.putExtra(EXTRA_CANCEL, true);
    return PendingIntent.getBroadcast(context, requestCode, intent, immutable());
  }

  /** Thông tin một thông báo cuộc gọi đến (từ kênh Flutter {@code showIncoming} hoặc từ gói FCM xử lý native). */
  public static final class Args {
    public String payload = "";
    public String title = "Cuộc gọi đến";
    public String body = "";
    public String caller = "";
    public String showActionId = "ep_call_show";
    public String acceptActionId = "ep_call_accept";
    public String declineActionId = "ep_call_decline";
    public boolean video;
    public long timeoutMs;
  }

  public boolean show(Args a) {
    NotificationManager nm = manager();
    ensureChannel(nm);
    int base = NOTIFICATION_ID * 16 + 8;
    // Thân thông báo và màn toàn màn hình: mở màn cuộc gọi đến (đang đổ chuông) trong app, KHÔNG tự nhận.
    PendingIntent show = activityIntent(FLN_SELECT_NOTIFICATION, a.showActionId, a.payload, false, base);
    PendingIntent answer = activityIntent(FLN_SELECT_FOREGROUND_ACTION, a.acceptActionId, a.payload, true, base + 1);
    PendingIntent decline = declineIntent(a.declineActionId, a.payload, base + 2);
    if (show == null || answer == null) return false;

    Notification.Builder builder =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
            ? new Notification.Builder(context, CHANNEL_ID)
            : new Notification.Builder(context);
    builder
        .setSmallIcon(smallIcon())
        .setContentTitle(a.title)
        .setContentText(a.body)
        .setCategory(Notification.CATEGORY_CALL)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setOngoing(true)
        .setAutoCancel(false)
        .setShowWhen(false)
        .setColor(0xFF10B981)
        .setContentIntent(show)
        .setFullScreenIntent(show, true);
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      if (a.timeoutMs > 0) builder.setTimeoutAfter(a.timeoutMs);
    } else {
      setLegacyAlert(builder);
    }

    Notification notification = null;
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      try {
        Person person = new Person.Builder().setName(a.caller.isEmpty() ? a.title : a.caller).setImportant(true).build();
        builder.setStyle(Notification.CallStyle.forIncomingCall(person, decline, answer).setIsVideo(a.video));
        notification = builder.build();
      } catch (Exception e) {
        Log.w(TAG, "CallStyle failed, fallback to actions", e);
        builder.setStyle(null);
        notification = null;
      }
    }
    if (notification == null) {
      builder.addAction(new Notification.Action.Builder(null, "Từ chối", decline).build());
      builder.addAction(new Notification.Action.Builder(null, "Nghe", answer).build());
      notification = builder.build();
    }
    // Chuông + rung lặp tới khi thông báo bị huỷ (nghe / từ chối / người gọi huỷ / hết giờ).
    notification.flags |= Notification.FLAG_INSISTENT;
    nm.notify(NOTIFICATION_ID, notification);
    showOverOtherApps(a);
    return true;
  }


  @SuppressWarnings("deprecation")
  private void setLegacyAlert(Notification.Builder builder) {
    builder.setPriority(Notification.PRIORITY_MAX);
    builder.setSound(EpCallRingPlugin.ringtoneUri(context), AudioManager.STREAM_RING);
    builder.setVibrate(VIBRATION);
  }

}
