package com.savina.epcall;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Person;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.media.AudioAttributes;
import android.media.AudioManager;
import android.media.Ringtone;
import android.media.RingtoneManager;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.os.VibratorManager;
import android.provider.Settings;
import android.util.Log;

import androidx.annotation.NonNull;

import java.util.HashMap;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;

/**
 * Cuộc gọi đến kiểu điện thoại cho app (kênh {@code ep_call/ring}). Plugin nội bộ nên được gắn vào MỌI engine Flutter, kể cả
 * isolate nền của FCM khi app đã tắt hẳn (mã trong MainActivity thì không).
 *
 * <ul>
 *   <li>{@code showIncoming}: thông báo cuộc gọi đến trên kênh riêng đổ nhạc chuông hệ thống (TYPE_RINGTONE, luồng âm thanh
 *       chuông) + rung, lặp tới khi bị huỷ (FLAG_INSISTENT), toàn màn hình khi máy khoá, kiểu {@code CallStyle} có nút Trả
 *       lời/Từ chối lớn trên Android 12+. Các Intent bắt chước đúng Intent của {@code flutter_local_notifications} (cùng id
 *       thông báo, cùng khoá extras), nên mọi đường xử lý bấm thông báo đã có ở phía Dart giữ nguyên.</li>
 *   <li>{@code startRinging}/{@code stopRinging}: chuông + rung khi app đang mở (màn cuộc gọi đến trong app), theo chế độ
 *       chuông của máy (im lặng thì không kêu, rung thì chỉ rung).</li>
 * </ul>
 */
public class EpCallRingPlugin implements FlutterPlugin, MethodChannel.MethodCallHandler {
  private static final String TAG = "EpCallRing";

  static final String CHANNEL_ID = "ep_call_ring_v2";
  static final String OLD_CHANNEL_ID = "ep_call_incoming_v1";
  /** Trùng id thông báo cuộc gọi đến của phía Dart ({@code CallNotifications.incomingId}) để huỷ từ đâu cũng được. */
  static final int NOTIFICATION_ID = 73010;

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

  private static final long[] VIBRATION = new long[] {0, 1000, 1000};

  private static Ringtone ringtone;
  private static Vibrator vibrator;
  private static Handler handler;
  private static Runnable keepRinging;
  /** Chốt an toàn: chuông/rung trong app không bao giờ kêu quá mức này dù phía Dart quên gọi stopRinging. */
  private static final long MAX_RING_MS = 95_000;
  private static Handler safetyHandler;
  private static Runnable safetyStop;

  private Context context;
  private MethodChannel channel;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding binding) {
    context = binding.getApplicationContext();
    channel = new MethodChannel(binding.getBinaryMessenger(), "ep_call/ring");
    channel.setMethodCallHandler(this);
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    if (channel != null) channel.setMethodCallHandler(null);
    channel = null;
  }

  @Override
  public void onMethodCall(@NonNull MethodCall call, @NonNull MethodChannel.Result result) {
    try {
      switch (call.method) {
        case "showIncoming":
          result.success(showIncoming(call));
          break;
        case "cancelIncoming":
          manager().cancel(NOTIFICATION_ID);
          result.success(null);
          break;
        case "startRinging":
          result.success(startRinging(context));
          break;
        case "stopRinging":
          stopRinging();
          result.success(null);
          break;
        case "status":
          result.success(status());
          break;
        default:
          result.notImplemented();
      }
    } catch (Exception e) {
      Log.w(TAG, call.method + " failed", e);
      result.error("ep_call_ring", String.valueOf(e.getMessage()), null);
    }
  }

  private NotificationManager manager() {
    return (NotificationManager) context.getSystemService(Context.NOTIFICATION_SERVICE);
  }

  private static AudioAttributes ringAttributes() {
    return new AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build();
  }

  private static Uri ringtoneUri(Context context) {
    Uri uri = null;
    try {
      uri = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_RINGTONE);
    } catch (Exception ignored) {
    }
    return uri != null ? uri : Settings.System.DEFAULT_RINGTONE_URI;
  }

  /** Kênh MỚI (Android không cho sửa âm thanh/mức ưu tiên của kênh đã tạo). Bỏ kênh cũ để Cài đặt không có hai mục trùng. */
  private void ensureChannel(NotificationManager nm) {
    if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return;
    if (nm.getNotificationChannel(CHANNEL_ID) != null) return;
    NotificationChannel ch = new NotificationChannel(CHANNEL_ID, "Cuộc gọi đến", NotificationManager.IMPORTANCE_HIGH);
    ch.setDescription("Đổ chuông và rung khi có cuộc gọi thoại/video hoặc lời mời họp nội bộ");
    ch.setSound(Settings.System.DEFAULT_RINGTONE_URI, ringAttributes());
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

  private PendingIntent activityIntent(String action, String actionId, String payload, boolean cancel, int requestCode) {
    Intent intent = context.getPackageManager().getLaunchIntentForPackage(context.getPackageName());
    if (intent == null) return null;
    intent.setAction(action);
    intent.putExtra(EXTRA_ID, NOTIFICATION_ID);
    intent.putExtra(EXTRA_ACTION_ID, actionId);
    intent.putExtra(EXTRA_PAYLOAD, payload);
    intent.putExtra(EXTRA_CANCEL, cancel);
    return PendingIntent.getActivity(context, requestCode, intent, immutable());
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

  private static String text(MethodCall call, String key, String fallback) {
    Object value = call.argument(key);
    String s = value == null ? "" : value.toString().trim();
    return s.isEmpty() ? fallback : s;
  }

  private boolean showIncoming(MethodCall call) {
    NotificationManager nm = manager();
    ensureChannel(nm);
    String payload = text(call, "payload", "");
    String title = text(call, "title", "Cuộc gọi đến");
    String body = text(call, "body", "");
    String caller = text(call, "caller", title);
    String showId = text(call, "showActionId", "ep_call_show");
    String acceptId = text(call, "acceptActionId", "ep_call_accept");
    String declineId = text(call, "declineActionId", "ep_call_decline");
    Boolean videoArg = call.argument("video");
    boolean video = videoArg != null && videoArg;
    Number timeoutArg = call.argument("timeoutMs");
    long timeoutMs = timeoutArg == null ? 0 : timeoutArg.longValue();

    int base = NOTIFICATION_ID * 16 + 8;
    // Thân thông báo và màn toàn màn hình: mở màn cuộc gọi đến (đang đổ chuông) trong app, KHÔNG tự nhận.
    PendingIntent show = activityIntent(FLN_SELECT_NOTIFICATION, showId, payload, false, base);
    PendingIntent answer = activityIntent(FLN_SELECT_FOREGROUND_ACTION, acceptId, payload, true, base + 1);
    PendingIntent decline = declineIntent(declineId, payload, base + 2);
    if (show == null || answer == null) return false;

    Notification.Builder builder =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
            ? new Notification.Builder(context, CHANNEL_ID)
            : new Notification.Builder(context);
    builder
        .setSmallIcon(smallIcon())
        .setContentTitle(title)
        .setContentText(body)
        .setCategory(Notification.CATEGORY_CALL)
        .setVisibility(Notification.VISIBILITY_PUBLIC)
        .setOngoing(true)
        .setAutoCancel(false)
        .setShowWhen(false)
        .setColor(0xFF10B981)
        .setContentIntent(show)
        .setFullScreenIntent(show, true);
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      if (timeoutMs > 0) builder.setTimeoutAfter(timeoutMs);
    } else {
      setLegacyAlert(builder);
    }

    Notification notification = null;
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
      try {
        Person person = new Person.Builder().setName(caller).setImportant(true).build();
        builder.setStyle(Notification.CallStyle.forIncomingCall(person, decline, answer).setIsVideo(video));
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
    return true;
  }

  @SuppressWarnings("deprecation")
  private void setLegacyAlert(Notification.Builder builder) {
    builder.setPriority(Notification.PRIORITY_MAX);
    builder.setSound(ringtoneUri(context), AudioManager.STREAM_RING);
    builder.setVibrate(VIBRATION);
  }

  private Map<String, Object> status() {
    NotificationManager nm = manager();
    Map<String, Object> out = new HashMap<>();
    out.put("sdk", Build.VERSION.SDK_INT);
    out.put("manufacturer", Build.MANUFACTURER == null ? "" : Build.MANUFACTURER);
    out.put("notificationsEnabled", nm.areNotificationsEnabled());
    int importance = -1;
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      NotificationChannel ch = nm.getNotificationChannel(CHANNEL_ID);
      if (ch != null) importance = ch.getImportance();
    }
    out.put("channelImportance", importance);
    boolean fullScreen = true;
    if (Build.VERSION.SDK_INT >= 34) fullScreen = nm.canUseFullScreenIntent();
    out.put("canUseFullScreenIntent", fullScreen);
    return out;
  }

  /* ------------------------------------------------------------ chuông khi app đang mở */

  private static boolean startRinging(Context context) {
    stopRinging();
    AudioManager audio = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
    int mode = audio == null ? AudioManager.RINGER_MODE_NORMAL : audio.getRingerMode();
    if (mode == AudioManager.RINGER_MODE_NORMAL) {
      try {
        Ringtone r = RingtoneManager.getRingtone(context, ringtoneUri(context));
        if (r != null) {
          r.setAudioAttributes(ringAttributes());
          if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) r.setLooping(true);
          r.play();
          ringtone = r;
        }
      } catch (Exception e) {
        Log.w(TAG, "ringtone failed", e);
      }
    }
    if (mode != AudioManager.RINGER_MODE_SILENT) {
      try {
        Vibrator v;
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
          VibratorManager vm = (VibratorManager) context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE);
          v = vm == null ? null : vm.getDefaultVibrator();
        } else {
          v = (Vibrator) context.getSystemService(Context.VIBRATOR_SERVICE);
        }
        if (v != null && v.hasVibrator()) {
          vibrate(v);
          vibrator = v;
        }
      } catch (Exception e) {
        Log.w(TAG, "vibrate failed", e);
      }
    }
    if (ringtone != null || vibrator != null) {
      safetyHandler = new Handler(Looper.getMainLooper());
      safetyStop =
          new Runnable() {
            @Override
            public void run() {
              stopRinging();
            }
          };
      safetyHandler.postDelayed(safetyStop, MAX_RING_MS);
    }
    // Android < 9 không lặp được Ringtone: phát lại khi hết bài.
    if (ringtone != null && Build.VERSION.SDK_INT < Build.VERSION_CODES.P) {
      handler = new Handler(Looper.getMainLooper());
      keepRinging =
          new Runnable() {
            @Override
            public void run() {
              Ringtone r = ringtone;
              if (r == null) return;
              if (!r.isPlaying()) r.play();
              if (handler != null) handler.postDelayed(this, 1000);
            }
          };
      handler.postDelayed(keepRinging, 1000);
    }
    return true;
  }

  @SuppressWarnings("deprecation")
  private static void vibrate(Vibrator v) {
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
      v.vibrate(VibrationEffect.createWaveform(VIBRATION, 0), ringAttributes());
    } else {
      v.vibrate(VIBRATION, 0, ringAttributes());
    }
  }

  private static void stopRinging() {
    if (safetyHandler != null && safetyStop != null) safetyHandler.removeCallbacks(safetyStop);
    safetyHandler = null;
    safetyStop = null;
    if (handler != null && keepRinging != null) handler.removeCallbacks(keepRinging);
    handler = null;
    keepRinging = null;
    Ringtone r = ringtone;
    ringtone = null;
    if (r != null) {
      try {
        r.stop();
      } catch (Exception ignored) {
      }
    }
    Vibrator v = vibrator;
    vibrator = null;
    if (v != null) {
      try {
        v.cancel();
      } catch (Exception ignored) {
      }
    }
  }
}
