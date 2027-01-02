import 'package:dio/dio.dart';

import '../../../../core/utils/vn_phone.dart';
import '../../data/api/connect_api_client.dart';
import '../../data/api/connect_http.dart';
import '../../data/api/connect_parsers.dart' show parseMessage;
import '../../domain/connect_models.dart' show ConnectMessage;
import '../domain/personal_models.dart';
import 'personal_contact_sync.dart' show PersonalContactMatch;

/// Đường gửi của vùng Cá nhân: [path] tương đối sau `/api/connect/v1/` (vd. `personal/friends`, `devices`).
typedef PersonalSend = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

/// Lớp gọi API vùng Cá nhân (`personal/*` + một số route tài khoản/công khai), đường gửi THAY ĐƯỢC:
/// - khách: [PersonalApi.new] với [ConnectApiClient] GẮN thẻ cá nhân (`cx1` của tenant `ca-nhan`), tự làm mới khi 401;
/// - nhân viên ERP: [PersonalApi.via] cầu nối `partner/ca-nhan/<đường>` bằng phiên ERP (docs/connect-chat-nhu-zalo.md mục 4).
/// Các route dùng thẻ TÀI KHOẢN (nhận lời mời, đăng ký/nối) hoặc CÔNG KHAI (xem trước lời mời) là hàm tĩnh, truyền thẻ tường minh.
class PersonalApi {
  PersonalApi(ConnectApiClient client)
      : _send = ((method, path, {data, query}) => client.call(method, '/api/connect/v1/$path', data: data, query: query)),
        _putSigned = client.putSigned;

  PersonalApi.via(PersonalSend send, {Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? putSigned})
      : _send = send,
        _putSigned = putSigned;

  final PersonalSend _send;
  final Future<void> Function(String url, List<int> bytes, Map<String, String> headers)? _putSigned;

  static const String _p = '/api/connect/v1/personal';
  static const String _r = 'personal';

  Future<dynamic> _call(String method, String path, {Object? data, Map<String, dynamic>? query}) => _send(method, path, data: data, query: query);

  // ---- Đổi thẻ (thẻ TÀI KHOẢN) ----

  /// `POST personal/session` bằng thẻ TÀI KHOẢN → thẻ cá nhân. Ném [ConnectApiException] (503 `personal_not_ready`, 404 `personal_disabled`).
  static Future<ConnectPersonalSessionResponse> createSession(ConnectApiClient anyClient, String accountToken) async {
    final res = await anyClient.withToken('POST', '$_p/session', accountToken);
    final parsed = ConnectPersonalSessionResponse.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Phản hồi phiên cá nhân không hợp lệ.');
    return parsed;
  }

  // ---- Công khai ----

  /// `GET personal/invite-preview?code=` (công khai, 60/phút/IP). 404 → null (mã sai/hết hạn).
  static Future<ConnectPersonalInvitePreview?> invitePreview(ConnectApiClient anyClient, String code) async {
    try {
      final res = await anyClient.publicCall('GET', '$_p/invite-preview', query: {'code': code});
      return ConnectPersonalInvitePreview.tryParse(res, code: code);
    } on ConnectApiException catch (e) {
      if (e.status == 404) return null;
      rethrow;
    }
  }

  // ---- Nhận lời mời (thẻ TÀI KHOẢN) ----

  /// `POST personal/invites/accept` bằng thẻ TÀI KHOẢN.
  static Future<AcceptPersonalInviteResponse> acceptInvite(ConnectApiClient anyClient, String accountToken, {required String code, String? via}) async {
    final res = await anyClient.withToken('POST', '$_p/invites/accept', accountToken, data: {'code': code, 'via': ?via});
    return AcceptPersonalInviteResponse.parse(res);
  }

  // ---- Trang chính / bạn bè (thẻ CÁ NHÂN) ----

  Future<ConnectPersonalHome> home() async => ConnectPersonalHome.parse(await _call('GET', '$_r/home'));

  Future<ConnectPersonalFriends> friends() async => ConnectPersonalFriends.parse(await _call('GET', '$_r/friends'));

  /// Nhắn bằng SỐ ĐIỆN THOẠI (`POST personal/contacts/open {phone}`): có tài khoản (hoặc nhân viên ERP có số đó) → kết nối hai chiều + mở chat 1-1 ngay.
  /// 404 `personal_not_found` (chưa dùng / không cho tìm / đã chặn mình, CÙNG một lỗi) → [PersonalOpenStatus.notFound] (giao diện hiện phần mời);
  /// 409 `blocked_by_me`; 400 số sai / số của mình; 429 quá 60 lần/giờ. Lỗi mạng / máy chủ khác: ném [ConnectApiException].
  Future<PersonalOpenResult> openContact(String phone) async {
    try {
      final res = await _call('POST', '$_r/contacts/open', data: {'phone': localVnPhone(phone) ?? phone.trim()});
      final parsed = PersonalOpenResult.tryParse(res);
      if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không mở được chat.');
      return parsed;
    } on ConnectApiException catch (e) {
      final message = (e.message ?? '').trim().isEmpty ? null : e.message!.trim();
      if (e.status == 404 && e.code != PersonalErrorCode.disabled) return const PersonalOpenResult(status: PersonalOpenStatus.notFound);
      if (e.status == 409 || e.code == PersonalErrorCode.blockedByMe) return PersonalOpenResult(status: PersonalOpenStatus.blockedByMe, message: message);
      if (e.status == 429) return const PersonalOpenResult(status: PersonalOpenStatus.rateLimited);
      if (e.status == 400) return PersonalOpenResult(status: PersonalOpenStatus.invalid, message: message);
      rethrow;
    }
  }

  /// Đồng bộ danh bạ máy (`POST personal/contacts/match {phones}`, tối đa 2000 số / lần): những số ĐANG dùng ERP Connect (máy chủ tôn trọng
  /// "cho tìm bằng số" / chặn, không lưu danh bạ). [book]: số → tên trong danh bạ máy (hiện phụ khi khác tên trên ERP Connect).
  Future<List<PersonalContactMatch>> matchContacts(List<String> phones, {Map<String, String> book = const {}}) async {
    if (phones.isEmpty) return const [];
    final res = asMap(await _call('POST', '$_r/contacts/match', data: {'phones': phones}));
    return [for (final m in asList(res['matches'])) ?PersonalContactMatch.tryParse(m, book: book)];
  }

  /// `POST personal/friends/requests` theo số điện thoại (luồng cũ, giữ cho máy chủ cũ). 404 chung → [AddFriendStatus.notFound]; 409 → [AddFriendStatus.blockedByMe].
  Future<AddFriendResponse> addFriendByPhone(String phone, {String? message}) async {
    try {
      final res = await _call('POST', '$_r/friends/requests', data: {'phone': phone, if (message != null && message.isNotEmpty) 'message': message});
      return AddFriendResponse.parse(res);
    } on ConnectApiException catch (e) {
      if (e.status == 404) return const AddFriendResponse(status: AddFriendStatus.notFound);
      if (e.status == 409) return const AddFriendResponse(status: AddFriendStatus.blockedByMe);
      rethrow;
    }
  }

  /// Kết bạn NGAY TRONG CHAT với người đã gặp (`POST personal/friends/requests { accountId }`, docs connect-chat-nhu-zalo.md mục 11): `sent` / `accepted`
  /// (người kia đã mời mình) / `already_friends`. Lỗi giữ nguyên để báo đúng câu máy chủ: 403 `friend_requests_off`, 409 `blocked_by_me`, 404.
  Future<AddFriendResponse> requestFriend(String accountId, {String? message}) async =>
      AddFriendResponse.parse(await _call('POST', '$_r/friends/requests', data: {'accountId': accountId, if (message != null && message.isNotEmpty) 'message': message}));

  Future<ConnectPersonalFriends> acceptRequest(String id) async =>
      ConnectPersonalFriends.parse(await _call('POST', '$_r/friends/requests/$id/accept'));

  Future<ConnectPersonalFriends> declineRequest(String id) async =>
      ConnectPersonalFriends.parse(await _call('POST', '$_r/friends/requests/$id/decline'));

  /// Thu hồi lời mời mình đã gửi.
  Future<void> cancelRequest(String id) async => _call('DELETE', '$_r/friends/requests/$id');

  Future<ConnectFriendInviteLink> createFriendInviteLink({int? expiresInHours, int? maxUses}) async {
    final res = await _call('POST', '$_r/friends/invite-link', data: {
      'expiresInHours': ?expiresInHours,
      'maxUses': ?maxUses,
    });
    final parsed = ConnectFriendInviteLink.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không tạo được link kết bạn.');
    return parsed;
  }

  /// Mở (hoặc tạo) hội thoại 1-1 với bạn → mã hội thoại.
  Future<String> friendChat(String friendId) async {
    final res = asMap(await _call('POST', '$_r/friends/$friendId/chat'));
    final id = str(res['conversationId']);
    if (id == null) throw const ConnectApiException(code: 'bad_response', message: 'Không mở được chat với bạn.');
    return id;
  }

  Future<void> unfriend(String friendId) async => _call('DELETE', '$_r/friends/$friendId');

  Future<void> block(String friendId) async => _call('POST', '$_r/blocks/$friendId');

  Future<void> unblock(String friendId) async => _call('DELETE', '$_r/blocks/$friendId');

  // ---- Nhóm cá nhân ----

  /// `POST personal/groups` → mã hội thoại nhóm mới. Chỉ thêm thẳng BẠN BÈ; người khác vào bằng link nhóm (W3).
  Future<String> createGroup({required String title, List<String> friendIds = const [], bool joinApproval = true, bool membersInvite = false}) async {
    final res = asMap(await _call('POST', '$_r/groups', data: {
      'title': title,
      'friendIds': friendIds,
      'joinApproval': joinApproval,
      'membersInvite': membersInvite,
    }));
    final id = str(res['id']) ?? str(res['conversationId']);
    if (id == null) throw const ConnectApiException(code: 'bad_response', message: 'Không tạo được nhóm.');
    return id;
  }

  // ---- Sự kiện (lịch cá nhân mọi nhóm) ----

  Future<List<PersonalEventItem>> events({bool upcoming = true}) async {
    final res = await _call('GET', '$_r/events', query: {if (upcoming) 'upcoming': '1'});
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?PersonalEventItem.tryParse(x)];
  }

  // ---- Nhật ký ----

  Future<ConnectDiaryPage> diary({String scope = 'feed', String? author, String? before}) async {
    final res = await _call('GET', '$_r/diary', query: {
      'scope': scope,
      'author': ?author,
      'before': ?before,
    });
    return ConnectDiaryPage.parse(res);
  }

  Future<ConnectDiaryPost> createDiaryPost({required String body, required DiaryVisibility visibility, List<String> mediaIds = const []}) async {
    final res = await _call('POST', '$_r/diary', data: {
      'body': body,
      'visibility': diaryVisibilityWire(visibility),
      if (mediaIds.isNotEmpty) 'mediaIds': mediaIds,
    });
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không đăng được bài.');
    return parsed;
  }

  Future<ConnectDiaryPost> updateDiaryPost(String id, {String? body, DiaryVisibility? visibility}) async {
    final res = await _call('PATCH', '$_r/diary/$id', data: {
      'body': ?body,
      if (visibility != null) 'visibility': diaryVisibilityWire(visibility),
    });
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không sửa được bài.');
    return parsed;
  }

  Future<void> deleteDiaryPost(String id) async => _call('DELETE', '$_r/diary/$id');

  Future<ConnectDiaryPost> likeDiary(String id, bool liked) async {
    final res = await _call('PUT', '$_r/diary/$id/like', data: {'liked': liked});
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response');
    return parsed;
  }

  Future<List<DiaryComment>> listComments(String id) async {
    final res = await _call('GET', '$_r/diary/$id/comments');
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  Future<List<DiaryComment>> addComment(String id, String body) async {
    final res = await _call('POST', '$_r/diary/$id/comments', data: {'body': body});
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  Future<List<DiaryComment>> deleteComment(String id, String commentId) async {
    final res = await _call('DELETE', '$_r/diary/$id/comments/$commentId');
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  /// Khởi tạo tải ảnh nhật ký: trả URL ký để PUT, rồi `complete`. Trả mã media để gắn vào bài.
  Future<({String mediaId, String uploadUrl, Map<String, String> headers})> initiateDiaryMedia({required String fileName, required String contentType, required int sizeBytes}) async {
    final res = asMap(await _call('POST', '$_r/diary/media/uploads', data: {
      'fileName': fileName,
      'contentType': contentType,
      'sizeBytes': sizeBytes,
    }));
    final mediaId = str(res['id']) ?? str(res['mediaId']);
    final url = str(res['uploadUrl']) ?? str(res['url']);
    if (mediaId == null || url == null) throw const ConnectApiException(code: 'bad_response', message: 'Không tải được ảnh.');
    final headers = <String, String>{};
    final h = res['headers'];
    if (h is Map) {
      for (final e in h.entries) {
        headers[e.key.toString()] = e.value.toString();
      }
    }
    return (mediaId: mediaId, uploadUrl: url, headers: headers);
  }

  Future<void> completeDiaryMedia(String mediaId) async => _call('POST', '$_r/diary/media/$mediaId/complete');

  Future<void> uploadDiaryMediaBytes(String uploadUrl, List<int> bytes, Map<String, String> headers) {
    final put = _putSigned;
    if (put == null) throw const ConnectApiException(code: 'no_upload', message: 'Không tải được ảnh.');
    return put(uploadUrl, bytes, headers);
  }

  /// Sinh nhật bạn bè (hôm nay + 30 ngày tới, chỉ người đang chia sẻ).
  Future<PersonalBirthdays> birthdays() async => PersonalBirthdays.parse(await _call('GET', '$_r/birthdays'));

  // ---- Trang cá nhân, chia sẻ bài (docs/connect-mang-xa-hoi.md mục 14; nhân viên cùng đường qua cầu nối) ----

  PersonalProfile _profileOf(Object? raw) {
    final j = asMap(raw);
    final parsed = PersonalProfile.tryParse(j['profile'] is Map ? j['profile'] : j);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không tải được trang cá nhân.');
    return parsed;
  }

  /// `GET personal/profiles/:id` ([id] = `me` là trang của mình). 404 = người đã chặn mình / tài khoản không còn.
  Future<PersonalProfile> profile(String id) async => _profileOf(await _call('GET', '$_r/profiles/${Uri.encodeComponent(id)}'));

  /// `PATCH personal/profile { bio }` (≤ [kPersonalBioMax] ký tự; rỗng = xoá).
  Future<PersonalProfile> updateBio(String? bio) async {
    final clean = (bio ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();
    return _profileOf(await _call('PATCH', '$_r/profile', data: {'bio': clean.isEmpty ? null : clean}));
  }

  /// `POST personal/profile/cover` (multipart `file` + `postToFeed`): [postToFeed] false = không đăng "Đã cập nhật ảnh bìa." lên Nhật ký.
  Future<PersonalProfile> setCover(List<int> bytes, {required String fileName, required String contentType, bool postToFeed = true}) async {
    final slash = contentType.indexOf('/');
    final form = FormData.fromMap({
      'postToFeed': postToFeed ? 'true' : 'false',
      'file': MultipartFile.fromBytes(
        bytes,
        filename: fileName,
        contentType: slash > 0 ? DioMediaType(contentType.substring(0, slash), contentType.substring(slash + 1)) : DioMediaType('image', 'jpeg'),
      ),
    });
    return _profileOf(await _call('POST', '$_r/profile/cover', data: form));
  }

  /// `DELETE personal/profile/cover` → trang cá nhân (ảnh bìa mặc định).
  Future<PersonalProfile> removeCover() async => _profileOf(await _call('DELETE', '$_r/profile/cover'));

  /// Chia sẻ bài Nhật ký vào một chat của vùng Cá nhân (`POST personal/share-post`) → tin `kind: social_post`. 404 = không chia sẻ được bài này.
  Future<ConnectMessage?> sharePost(String postId, String conversationId, {String? clientId}) async {
    final res = await _call('POST', '$_r/share-post', data: {'postId': postId, 'conversationId': conversationId, 'clientId': ?clientId});
    return res is Map && str(res['id']) != null ? parseMessage(res) : null;
  }

  // ---- Nhật ký (Mạng nội bộ của vùng Cá nhân, docs/connect-mang-xa-hoi.md) ----

  /// `personal/social/<path>`: cùng đường và thân với `/api/social/v1/<path>` của Mạng nội bộ (danh sách cho phép ở mục 3 của hợp đồng).
  Future<dynamic> social(String method, String path, {Object? data, Map<String, dynamic>? query}) =>
      _call(method, '$_r/social/$path', data: data, query: query);

  /// PUT tệp Nhật ký lên URL ký sẵn của kho (không kèm thẻ).
  Future<void> putSignedSocial(String url, List<int> bytes, String contentType) {
    final put = _putSigned;
    if (put == null) throw const ConnectApiException(code: 'no_upload', message: 'Đường gửi này không tải tệp được.');
    return put(url, bytes, {'content-type': contentType});
  }

  // ---- Đẩy ----

  /// Đăng ký thiết bị nhận push của VÙNG CÁ NHÂN (bằng thẻ cá nhân).
  Future<void> registerDevice({required String token, required String platform, String? voipToken, bool? apnsSandbox}) async {
    await _call('POST', 'devices', data: {
      'kind': 'fcm',
      'platform': platform,
      'token': token,
      'voipToken': ?voipToken,
      'apnsSandbox': ?apnsSandbox,
    });
  }

  Future<void> unregisterDevice(String token) async {
    await _call('POST', 'devices/remove', data: {'kind': 'fcm', 'token': token});
  }
}
