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

  static final long[] VIBRATION = new long[] {0, 1000, 1000};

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
          new EpCallNotifier(context).cancel();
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

  static AudioAttributes ringAttributes() {
    return new AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build();
  }

  static Uri ringtoneUri(Context context) {
    Uri uri = null;
    try {
      uri = RingtoneManager.getActualDefaultRingtoneUri(context, RingtoneManager.TYPE_RINGTONE);
    } catch (Exception ignored) {
    }
    return uri != null ? uri : Settings.System.DEFAULT_RINGTONE_URI;
  }

  private static String text(MethodCall call, String key, String fallback) {
    Object value = call.argument(key);
    String s = value == null ? "" : value.toString().trim();
    return s.isEmpty() ? fallback : s;
  }

  private boolean showIncoming(MethodCall call) {
    EpCallNotifier.Args a = new EpCallNotifier.Args();
    a.payload = text(call, "payload", "");
    a.title = text(call, "title", "Cuộc gọi đến");
    a.body = text(call, "body", "");
    a.caller = text(call, "caller", a.title);
    a.showActionId = text(call, "showActionId", "ep_call_show");
    a.acceptActionId = text(call, "acceptActionId", "ep_call_accept");
    a.declineActionId = text(call, "declineActionId", "ep_call_decline");
    Boolean videoArg = call.argument("video");
    a.video = videoArg != null && videoArg;
    Number timeoutArg = call.argument("timeoutMs");
    a.timeoutMs = timeoutArg == null ? 0 : timeoutArg.longValue();
    return new EpCallNotifier(context).show(a);
  }

  private Map<String, Object> status() {
    NotificationManager nm = manager();
    Map<String, Object> out = new HashMap<>();
    out.put("sdk", Build.VERSION.SDK_INT);
    out.put("manufacturer", Build.MANUFACTURER == null ? "" : Build.MANUFACTURER);
    out.put("brand", Build.BRAND == null ? "" : Build.BRAND);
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
