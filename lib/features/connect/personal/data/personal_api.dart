import '../../data/api/connect_api_client.dart';
import '../../data/api/connect_http.dart';
import '../domain/personal_models.dart';

/// Lớp gọi API vùng Cá nhân (`/api/connect/v1/personal/*` + một số route tài khoản/công khai).
///
/// [client] là [ConnectApiClient] GẮN thẻ cá nhân (`cx1` của tenant `ca-nhan`): mọi route `personal/*` tự làm mới khi 401.
/// Các route dùng thẻ TÀI KHOẢN (nhận lời mời, đăng ký/nối) hoặc CÔNG KHAI (xem trước lời mời) truyền thẻ tường minh.
class PersonalApi {
  PersonalApi(this.client);
  final ConnectApiClient client;

  static const String _p = '/api/connect/v1/personal';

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

  Future<ConnectPersonalHome> home() async => ConnectPersonalHome.parse(await client.call('GET', '$_p/home'));

  Future<ConnectPersonalFriends> friends() async => ConnectPersonalFriends.parse(await client.call('GET', '$_p/friends'));

  /// `POST personal/friends/requests` theo số điện thoại. 404 chung → [AddFriendStatus.notFound]; 409 → [AddFriendStatus.blockedByMe].
  Future<AddFriendResponse> addFriendByPhone(String phone, {String? message}) async {
    try {
      final res = await client.call('POST', '$_p/friends/requests', data: {'phone': phone, if (message != null && message.isNotEmpty) 'message': message});
      return AddFriendResponse.parse(res);
    } on ConnectApiException catch (e) {
      if (e.status == 404) return const AddFriendResponse(status: AddFriendStatus.notFound);
      if (e.status == 409) return const AddFriendResponse(status: AddFriendStatus.blockedByMe);
      rethrow;
    }
  }

  Future<ConnectPersonalFriends> acceptRequest(String id) async =>
      ConnectPersonalFriends.parse(await client.call('POST', '$_p/friends/requests/$id/accept'));

  Future<ConnectPersonalFriends> declineRequest(String id) async =>
      ConnectPersonalFriends.parse(await client.call('POST', '$_p/friends/requests/$id/decline'));

  /// Thu hồi lời mời mình đã gửi.
  Future<void> cancelRequest(String id) async => client.call('DELETE', '$_p/friends/requests/$id');

  Future<ConnectFriendInviteLink> createFriendInviteLink({int? expiresInHours, int? maxUses}) async {
    final res = await client.call('POST', '$_p/friends/invite-link', data: {
      'expiresInHours': ?expiresInHours,
      'maxUses': ?maxUses,
    });
    final parsed = ConnectFriendInviteLink.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không tạo được link kết bạn.');
    return parsed;
  }

  /// Mở (hoặc tạo) hội thoại 1-1 với bạn → mã hội thoại.
  Future<String> friendChat(String friendId) async {
    final res = asMap(await client.call('POST', '$_p/friends/$friendId/chat'));
    final id = str(res['conversationId']);
    if (id == null) throw const ConnectApiException(code: 'bad_response', message: 'Không mở được chat với bạn.');
    return id;
  }

  Future<void> unfriend(String friendId) async => client.call('DELETE', '$_p/friends/$friendId');

  Future<void> block(String friendId) async => client.call('POST', '$_p/blocks/$friendId');

  Future<void> unblock(String friendId) async => client.call('DELETE', '$_p/blocks/$friendId');

  // ---- Nhóm cá nhân ----

  /// `POST personal/groups` → mã hội thoại nhóm mới. Chỉ thêm thẳng BẠN BÈ; người khác vào bằng link nhóm (W3).
  Future<String> createGroup({required String title, List<String> friendIds = const [], bool joinApproval = true, bool membersInvite = false}) async {
    final res = asMap(await client.call('POST', '$_p/groups', data: {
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
    final res = await client.call('GET', '$_p/events', query: {if (upcoming) 'upcoming': '1'});
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?PersonalEventItem.tryParse(x)];
  }

  // ---- Nhật ký ----

  Future<ConnectDiaryPage> diary({String scope = 'feed', String? author, String? before}) async {
    final res = await client.call('GET', '$_p/diary', query: {
      'scope': scope,
      'author': ?author,
      'before': ?before,
    });
    return ConnectDiaryPage.parse(res);
  }

  Future<ConnectDiaryPost> createDiaryPost({required String body, required DiaryVisibility visibility, List<String> mediaIds = const []}) async {
    final res = await client.call('POST', '$_p/diary', data: {
      'body': body,
      'visibility': diaryVisibilityWire(visibility),
      if (mediaIds.isNotEmpty) 'mediaIds': mediaIds,
    });
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không đăng được bài.');
    return parsed;
  }

  Future<ConnectDiaryPost> updateDiaryPost(String id, {String? body, DiaryVisibility? visibility}) async {
    final res = await client.call('PATCH', '$_p/diary/$id', data: {
      'body': ?body,
      if (visibility != null) 'visibility': diaryVisibilityWire(visibility),
    });
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response', message: 'Không sửa được bài.');
    return parsed;
  }

  Future<void> deleteDiaryPost(String id) async => client.call('DELETE', '$_p/diary/$id');

  Future<ConnectDiaryPost> likeDiary(String id, bool liked) async {
    final res = await client.call('PUT', '$_p/diary/$id/like', data: {'liked': liked});
    final parsed = ConnectDiaryPost.tryParse(res);
    if (parsed == null) throw const ConnectApiException(code: 'bad_response');
    return parsed;
  }

  Future<List<DiaryComment>> listComments(String id) async {
    final res = await client.call('GET', '$_p/diary/$id/comments');
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  Future<List<DiaryComment>> addComment(String id, String body) async {
    final res = await client.call('POST', '$_p/diary/$id/comments', data: {'body': body});
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  Future<List<DiaryComment>> deleteComment(String id, String commentId) async {
    final res = await client.call('DELETE', '$_p/diary/$id/comments/$commentId');
    final list = res is List ? res : asMap(res)['items'];
    return [for (final x in asList(list)) ?DiaryComment.tryParse(x)];
  }

  /// Khởi tạo tải ảnh nhật ký: trả URL ký để PUT, rồi `complete`. Trả mã media để gắn vào bài.
  Future<({String mediaId, String uploadUrl, Map<String, String> headers})> initiateDiaryMedia({required String fileName, required String contentType, required int sizeBytes}) async {
    final res = asMap(await client.call('POST', '$_p/diary/media/uploads', data: {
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

  Future<void> completeDiaryMedia(String mediaId) async => client.call('POST', '$_p/diary/media/$mediaId/complete');

  Future<void> uploadDiaryMediaBytes(String uploadUrl, List<int> bytes, Map<String, String> headers) => client.putSigned(uploadUrl, bytes, headers);

  // ---- Đẩy ----

  /// Đăng ký thiết bị nhận push của VÙNG CÁ NHÂN (bằng thẻ cá nhân).
  Future<void> registerDevice({required String token, required String platform, String? voipToken, bool? apnsSandbox}) async {
    await client.call('POST', '/api/connect/v1/devices', data: {
      'kind': 'fcm',
      'platform': platform,
      'token': token,
      'voipToken': ?voipToken,
      'apnsSandbox': ?apnsSandbox,
    });
  }

  Future<void> unregisterDevice(String token) async {
    await client.call('POST', '/api/connect/v1/devices/remove', data: {'kind': 'fcm', 'token': token});
  }
}
