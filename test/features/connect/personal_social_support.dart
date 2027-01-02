import 'fake_connect_server.dart';

const kSocialPath = '/api/connect/v1/personal/social';

Map<String, dynamic> socialUser(String id, String name) => {'id': id, 'name': name};

/// Nhật ký giả của vùng Cá nhân (`personal/social/*`, docs/connect-mang-xa-hoi.md): bài, bình luận, cảm xúc, lưu bài, tải tệp.
class FakeSocial {
  FakeSocial(this.server) {
    _install();
  }

  final FakeConnectServer server;
  final List<Map<String, dynamic>> posts = [
    {
      'id': 'sp-lan',
      'author': socialUser('pa-lan', 'Trần Thị Lan'),
      'kind': 'post',
      'bodyHtml': '<p>Cuối tuần đi Đà Lạt nè</p>',
      'visibility': 'company',
      'pinned': false,
      'attachments': <Object>[],
      'mentions': <Object>[],
      'mentionsAll': false,
      'reactionCounts': {'like': 2},
      'reactionTotal': 2,
      'commentCount': 1,
      'publishedAt': DateTime.now().subtract(const Duration(hours: 2)).toUtc().toIso8601String(),
      'capabilities': {'canEdit': false, 'canDelete': false, 'canComment': true, 'canReport': true, 'canPin': true},
    },
  ];
  final Map<String, List<Map<String, dynamic>>> comments = {
    'sp-lan': [
      {
        'id': 'sc-1',
        'author': socialUser('pa-tuan', 'Lê Tuấn'),
        'body': 'Đẹp quá',
        'createdAt': DateTime.now().subtract(const Duration(hours: 1)).toUtc().toIso8601String(),
        'replyCount': 0,
        'capabilities': {'canDelete': false},
      },
    ],
  };
  int _seq = 0;

  void _registerPost(String id) {
    server.on('GET $kSocialPath/posts/$id', (_) {
      final post = posts.where((x) => x['id'] == id).firstOrNull;
      return post == null ? const FakeReply(404, {'statusCode': 404, 'code': 'POST_NOT_FOUND', 'message': 'Không thấy bài.'}) : FakeReply(200, post);
    });
    server.on('PUT $kSocialPath/posts/$id/reaction', (r) => const FakeReply(200, {'reactionCounts': {'like': 3}, 'reactionTotal': 3, 'myReaction': 'like'}));
    server.on('PUT $kSocialPath/posts/$id/bookmark', (r) => FakeReply(200, {'bookmarked': (r.body as Map)['bookmarked']}));
    server.on('GET $kSocialPath/posts/$id/comments', (r) {
      final parent = r.uri.queryParameters['parentId'];
      return FakeReply(200, {'items': [for (final c in comments[id] ?? const <Map<String, dynamic>>[]) if (c['parentId'] == parent) c], 'nextCursor': null});
    });
    server.on('POST $kSocialPath/posts/$id/comments', (r) {
      final body = r.body as Map;
      final c = {
        'id': 'sc-${++_seq}',
        'author': socialUser('pa-me', 'Phạm Quốc Khách'),
        'body': body['body'],
        'parentId': body['parentId'],
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'capabilities': {'canDelete': true, 'canEdit': true},
      };
      (comments[id] ??= []).add(c);
      return FakeReply(201, c);
    });
  }

  /// Trang cá nhân giả (`personal/profiles/:id`, mục 14): Lan là bạn, Tuấn đã được mình mời, "Người Lạ" chưa quen, "Bạn Cũ" mời mình, mình (`me`).
  final Map<String, Map<String, dynamic>> profiles = {
    'pa-me': {'id': 'pa-me', 'displayName': 'Phạm Quốc Khách', 'avatarUrl': null, 'relation': 'self', 'friendRequestId': null, 'conversationId': null, 'bio': 'Thích đi phượt', 'coverUrl': null, 'coverVersion': 0},
    'pa-lan': {
      'id': 'pa-lan',
      'displayName': 'Trần Thị Lan',
      'avatarUrl': null,
      'relation': 'friend',
      'friendRequestId': null,
      'conversationId': 'pc-lan',
      'bio': 'Sống chậm lại một chút',
      'coverUrl': '/api/connect/v1/personal/profile-covers/pa-lan.jpg',
      'coverVersion': 2,
    },
    'pa-tuan': {'id': 'pa-tuan', 'displayName': 'Lê Tuấn', 'avatarUrl': null, 'relation': 'outgoing', 'friendRequestId': 'rq-out', 'conversationId': null, 'bio': null, 'coverUrl': null, 'coverVersion': 0},
    'pa-la': {'id': 'pa-la', 'displayName': 'Ngô Minh Khoa', 'avatarUrl': null, 'relation': 'none', 'friendRequestId': null, 'conversationId': null, 'bio': null, 'coverUrl': null, 'coverVersion': 0},
    'pa-old': {'id': 'pa-old', 'displayName': 'Bạn Cũ', 'avatarUrl': null, 'relation': 'incoming', 'friendRequestId': 'rq-1', 'conversationId': null, 'bio': null, 'coverUrl': null, 'coverVersion': 0},
  };

  static const String profilePath = '/api/connect/v1/personal';

  void _installProfiles() {
    for (final id in [...profiles.keys, 'me']) {
      server.on('GET $profilePath/profiles/$id', (_) {
        final p = profiles[id == 'me' ? 'pa-me' : id];
        return p == null ? const FakeReply(404, {'statusCode': 404, 'code': 'not_found', 'message': 'Không tìm thấy.'}) : FakeReply(200, p);
      });
    }
    server.on('PATCH $profilePath/profile', (r) {
      final bio = (r.body as Map)['bio'];
      profiles['pa-me'] = {...profiles['pa-me']!, 'bio': bio};
      return FakeReply(200, profiles['pa-me']);
    });
    server.on('POST $profilePath/profile/cover', (r) {
      final me = profiles['pa-me']!;
      profiles['pa-me'] = {...me, 'coverUrl': '/api/connect/v1/personal/profile-covers/pa-me.jpg', 'coverVersion': (me['coverVersion'] as int) + 1};
      return FakeReply(200, {'profile': profiles['pa-me'], 'postToFeed': true});
    });
    server.on('DELETE $profilePath/profile/cover', (_) {
      profiles['pa-me'] = {...profiles['pa-me']!, 'coverUrl': null};
      return FakeReply(200, profiles['pa-me']);
    });
    server.on('POST $profilePath/share-post', (r) {
      final body = r.body as Map;
      return FakeReply(201, {
        'id': 'msg-share-${++_seq}',
        'conversationId': body['conversationId'],
        'senderId': 'pa-me',
        'kind': 'social_post',
        'body': 'Bài viết của Trần Thị Lan',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
        'socialPost': {'postId': body['postId'], 'authorId': 'pa-lan', 'authorName': 'Trần Thị Lan', 'authorAvatarUrl': null, 'excerpt': 'Cuối tuần đi Đà Lạt nè', 'restricted': false, 'hasMedia': false, 'createdAt': '2027-01-02T01:00:00Z'},
      });
    });
    server.reply('POST $profilePath/friends/requests', {'status': 'sent', 'requestId': 'rq-new'});
    server.reply('DELETE $profilePath/friends/requests/rq-out', null, status: 204);
    server.reply('DELETE $profilePath/friends/requests/rq-new', null, status: 204);
    server.reply('POST $profilePath/friends/requests/rq-1/accept', {'friends': [], 'incoming': [], 'outgoing': [], 'blocked': []});
    server.reply('POST $profilePath/friends/requests/rq-1/decline', {'friends': [], 'incoming': [], 'outgoing': [], 'blocked': []});
  }

  void _install() {
    _installProfiles();
    for (final p in posts) {
      _registerPost(p['id'] as String);
    }
    server.on('GET $kSocialPath/feed', (r) {
      final author = r.uri.queryParameters['authorId'];
      return FakeReply(200, {'items': [for (final p in posts) if (author == null || (p['author'] as Map)['id'] == author) p], 'nextCursor': null});
    });
    server.on('GET $kSocialPath/bookmarks', (_) => const FakeReply(200, {'items': <Object>[], 'nextCursor': null}));
    server.on('GET $kSocialPath/people', (_) => FakeReply(200, {'items': [socialUser('pa-lan', 'Trần Thị Lan')]}));
    server.on('POST $kSocialPath/posts', (r) {
      final body = Map<String, dynamic>.from(r.body as Map);
      final id = 'sp-new-${++_seq}';
      final ids = (body['attachmentIds'] as List?)?.cast<String>() ?? const [];
      final post = {
        'id': id,
        'author': socialUser('pa-me', 'Phạm Quốc Khách'),
        'kind': 'post',
        'bodyHtml': body['bodyHtml'],
        'visibility': body['visibility'] ?? 'company',
        'attachments': [for (final a in ids) {'id': a, 'fileName': 'anh.jpg', 'contentType': 'image/jpeg', 'sizeBytes': 4, 'isImage': true, 'url': 'https://kho.test/xem/$a'}],
        'reactionCounts': <String, int>{},
        'reactionTotal': 0,
        'commentCount': 0,
        'publishedAt': DateTime.now().toUtc().toIso8601String(),
        'capabilities': {'canEdit': true, 'canDelete': true, 'canComment': true},
      };
      posts.insert(0, post);
      _registerPost(id);
      return FakeReply(201, post);
    });
    server.on('POST $kSocialPath/attachments/uploads', (r) {
      final id = 'att-${++_seq}';
      server.on('PUT /put/$id', (_) => const FakeReply(200));
      server.on('POST $kSocialPath/attachments/$id/complete', (_) => FakeReply(201, {'id': id, 'fileName': 'anh.jpg', 'contentType': 'image/jpeg', 'sizeBytes': 4, 'isImage': true}));
      return FakeReply(201, {'attachmentId': id, 'uploadUrl': 'https://kho.test/put/$id', 'expiresInSeconds': 600});
    });
  }
}

