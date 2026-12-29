package com.savina.epcall;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertNotNull;
import static org.junit.Assert.assertNull;
import static org.junit.Assert.assertTrue;

import java.util.HashMap;
import java.util.Map;
import org.json.JSONObject;
import org.junit.Test;

public class CallPushLogicTest {
  private static final long NOW = 1_800_000_000_000L;

  private static Map<String, String> incomingData() {
    Map<String, String> d = new HashMap<>();
    d.put("type", "call.incoming");
    d.put("callId", "c1");
    d.put("conversationId", "conv1");
    d.put("media", "audio");
    d.put("fromName", "An");
    d.put("groupName", "");
    d.put("participantCount", "2");
    d.put("ringTimeoutMs", "30000");
    d.put("expiresAt", CallPushLogicTest.iso(NOW + 30_000));
    return d;
  }

  static String iso(long ms) {
    java.text.SimpleDateFormat f = new java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", java.util.Locale.US);
    f.setTimeZone(java.util.TimeZone.getTimeZone("UTC"));
    return f.format(new java.util.Date(ms));
  }

  @Test
  public void classifiesOnlyCallTypes() {
    assertTrue(CallPushLogic.isCallPush(incomingData()));
    Map<String, String> other = new HashMap<>();
    other.put("type", "chat.message");
    assertFalse(CallPushLogic.isCallPush(other));
    assertFalse(CallPushLogic.isCallPush(new HashMap<String, String>()));
    assertFalse(CallPushLogic.isCallPush(null));
    Map<String, String> missed = new HashMap<>();
    missed.put("type", "call.missed");
    assertFalse(CallPushLogic.isCallPush(missed));
  }

  @Test
  public void parsesIncomingWithTitleAndBody() {
    CallPushLogic.Incoming i = CallPushLogic.parseIncoming(incomingData(), 0);
    assertNotNull(i);
    assertEquals("An đang gọi", i.title());
    assertEquals("Cuộc gọi thoại đến", i.body());
    assertEquals(30_000, i.ringForMs(NOW));
    assertEquals(10_000, i.ringForMs(NOW + 20_000));
    assertEquals(0, i.ringForMs(NOW + 60_000));
  }

  @Test
  public void videoGroupBodies() {
    Map<String, String> d = incomingData();
    d.put("media", "video");
    d.put("groupName", "Kỹ thuật");
    assertEquals("Cuộc gọi video đến · nhóm Kỹ thuật", CallPushLogic.parseIncoming(d, 0).body());
    d.put("groupName", "");
    d.put("participantCount", "5");
    assertEquals("Cuộc gọi video đến · nhóm 5 người", CallPushLogic.parseIncoming(d, 0).body());
    d.put("fromName", "");
    assertEquals("Có người đang gọi", CallPushLogic.parseIncoming(d, 0).title());
  }

  @Test
  public void invalidPackets() {
    Map<String, String> d = incomingData();
    d.remove("callId");
    assertNull(CallPushLogic.parseIncoming(d, NOW));
    d = incomingData();
    d.remove("expiresAt");
    assertNull(CallPushLogic.parseIncoming(d, 0));
    // thiếu expiresAt nhưng có giờ gửi: dùng giờ gửi + thời gian chuông
    assertEquals(NOW + 30_000, CallPushLogic.parseIncoming(d, NOW).expiresAtMs);
    d = incomingData();
    d.put("type", "call.cancelled");
    assertNull(CallPushLogic.parseIncoming(d, NOW));
  }

  @Test
  public void ringTimeoutIsClamped() {
    Map<String, String> d = incomingData();
    d.put("ringTimeoutMs", "999999");
    assertEquals(90_000, CallPushLogic.parseIncoming(d, 0).ringTimeoutMs);
    d.put("ringTimeoutMs", "0");
    assertEquals(45_000, CallPushLogic.parseIncoming(d, 0).ringTimeoutMs);
    d.put("ringTimeoutMs", "abc");
    assertEquals(45_000, CallPushLogic.parseIncoming(d, 0).ringTimeoutMs);
  }

  @Test
  public void parsesIsoWithAndWithoutMillis() {
    assertEquals(1_800_000_000_000L, CallPushLogic.parseIsoUtc(iso(1_800_000_000_000L)));
    assertEquals(1_800_000_000_000L, CallPushLogic.parseIsoUtc("2027-01-15T08:00:00Z"));
    assertEquals(-1, CallPushLogic.parseIsoUtc("khong-phai-ngay"));
    assertEquals(-1, CallPushLogic.parseIsoUtc(""));
    assertEquals(-1, CallPushLogic.parseIsoUtc(null));
  }

  @Test
  public void decidesLikeDart() {
    CallPushLogic.Incoming i = CallPushLogic.parseIncoming(incomingData(), 0);
    CallPushLogic.State s = new CallPushLogic.State();
    assertEquals(CallPushLogic.Verdict.RING, CallPushLogic.decideIncoming(i, s, NOW));
    assertEquals(CallPushLogic.Verdict.INVALID, CallPushLogic.decideIncoming(null, s, NOW));
    assertEquals(CallPushLogic.Verdict.EXPIRED, CallPushLogic.decideIncoming(i, s, NOW + 31_000));

    s.markSeen("c1", NOW);
    assertEquals(CallPushLogic.Verdict.DUPLICATE, CallPushLogic.decideIncoming(i, s, NOW));

    s = new CallPushLogic.State();
    s.markCancelled("c1", NOW);
    assertEquals(CallPushLogic.Verdict.CANCELLED, CallPushLogic.decideIncoming(i, s, NOW));

    s = new CallPushLogic.State();
    s.startRinging("other", NOW + 10_000);
    assertEquals(CallPushLogic.Verdict.BUSY, CallPushLogic.decideIncoming(i, s, NOW));
    s.startRinging("other", NOW - 1); // chuông cuộc khác đã hết
    assertEquals(CallPushLogic.Verdict.RING, CallPushLogic.decideIncoming(i, s, NOW));

    s = new CallPushLogic.State();
    s.activeId = "active";
    s.activeAtMs = NOW - 1000;
    assertEquals(CallPushLogic.Verdict.BUSY, CallPushLogic.decideIncoming(i, s, NOW));
    s.activeAtMs = NOW - 7 * 3600 * 1000L; // cờ bị bỏ quên
    assertEquals(CallPushLogic.Verdict.RING, CallPushLogic.decideIncoming(i, s, NOW));
  }

  @Test
  public void stateRoundTripsDartJsonAndKeepsPendingDeclines() throws Exception {
    String dart =
        "{\"seen\":{\"a\":" + NOW + "},\"cancelled\":{\"b\":" + NOW + "},\"ringing\":{\"id\":\"r\",\"until\":" + (NOW + 5000)
            + "},\"active\":null,\"pendingDeclines\":{\"p\":" + (NOW + 9000) + "}}";
    CallPushLogic.State s = CallPushLogic.State.fromJson(dart);
    assertEquals("r", s.ringingId);
    assertTrue(s.seen.containsKey("a"));
    assertTrue(s.pendingDeclines.containsKey("p"));
    JSONObject back = new JSONObject(s.toJson());
    assertEquals(NOW + 9000, back.getJSONObject("pendingDeclines").getLong("p"));
    assertEquals("r", back.getJSONObject("ringing").getString("id"));
    assertTrue(back.isNull("active"));
  }

  @Test
  public void brokenStateIsEmpty() {
    assertNull(CallPushLogic.State.fromJson("{{{").ringingId);
    assertTrue(CallPushLogic.State.fromJson(null).seen.isEmpty());
    assertTrue(CallPushLogic.State.fromJson("[]").seen.isEmpty());
  }

  @Test
  public void pruneDropsOldAndExpired() {
    CallPushLogic.State s = new CallPushLogic.State();
    s.seen.put("old", NOW - 16 * 60 * 1000L);
    s.seen.put("new", NOW - 1000);
    s.startRinging("x", NOW - 1);
    s.pendingDeclines.put("late", NOW - 1);
    s.prune(NOW);
    assertFalse(s.seen.containsKey("old"));
    assertTrue(s.seen.containsKey("new"));
    assertNull(s.ringingId);
    assertTrue(s.pendingDeclines.isEmpty());
  }

  @Test
  public void cancelOfAnotherCallDoesNotStopRinging() {
    CallPushLogic.State s = new CallPushLogic.State();
    s.startRinging("mine", NOW + 5000);
    s.stopRinging("other");
    assertEquals("mine", s.ringingId);
    s.stopRinging("mine");
    assertNull(s.ringingId);
  }

  @Test
  public void parsesCancelCallId() {
    Map<String, String> d = new HashMap<>();
    d.put("type", "call.cancelled");
    d.put("callId", "c9");
    assertEquals("c9", CallPushLogic.parseCancelCallId(d));
    d.put("callId", " ");
    assertNull(CallPushLogic.parseCancelCallId(d));
    assertNull(CallPushLogic.parseCancelCallId(incomingData()));
  }

  @Test
  public void notificationPayloadMatchesDartContract() throws Exception {
    JSONObject o = new JSONObject(CallPushLogic.parseIncoming(incomingData(), 0).notificationPayload());
    assertEquals("ep.call", o.getString("type"));
    assertEquals("incoming", o.getString("kind"));
    assertEquals("c1", o.getString("callId"));
    assertEquals("An", o.getString("caller"));
    assertEquals("audio", o.getString("media"));
    assertEquals("conv1", o.getString("conversationId"));
    assertEquals(NOW + 30_000, o.getLong("expiresAtMs"));
  }

  @Test
  public void partnerCallOnlyForStoredPartnerTenants() {
    Map<String, String> d = incomingData();
    d.put("type", "connect.call.incoming");
    d.put("tenantCode", "Cty-B");
    String stored = "{\"cty-b\":\"Công ty B\"}";
    assertTrue(CallPushLogic.isPartnerCall(d, stored));
    d.put("type", "connect.call.cancelled");
    assertTrue(CallPushLogic.isPartnerCall(d, stored));
    // Doanh nghiệp khác (app khách), cuộc gọi nội bộ, chưa có danh sách, danh sách hỏng: giữ đường đổ chuông cũ.
    d.put("type", "connect.call.incoming");
    d.put("tenantCode", "cty-c");
    assertFalse(CallPushLogic.isPartnerCall(d, stored));
    assertFalse(CallPushLogic.isPartnerCall(incomingData(), stored));
    d.put("tenantCode", "cty-b");
    assertFalse(CallPushLogic.isPartnerCall(d, null));
    assertFalse(CallPushLogic.isPartnerCall(d, "không phải json"));
    assertEquals("flutter.connect_partner_call_tenants_v1", CallPushLogic.PARTNER_TENANTS_KEY);
  }
}
