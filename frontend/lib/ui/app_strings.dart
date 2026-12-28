enum AppLang { vi, en }

class AppStrings {
  final AppLang lang;
  const AppStrings(this.lang);

  bool get isVi => lang == AppLang.vi;

  String get langLabel => isVi ? 'Tiếng Việt' : 'English';
  String get appTitle => 'Jigsaw Duel';

  String get heroSub => isVi
      ? 'Đấu xếp hình đối kháng thời gian thực qua TCP Socket — kết nối sảnh chờ, theo dõi người chơi và tham gia trận đấu 1v1.'
      : 'Real-time multiplayer jigsaw duels over raw TCP Socket — join the lobby, track online players, and enter 1v1 matches.';
  String get pillPlay => isVi ? 'Đấu 1v1 trực tiếp' : '1v1 Puzzle Duel';
  String get pillRealtime => isVi ? 'Đồng bộ thời gian thực' : 'Realtime Sync';
  String get pillSpectate => isVi ? 'Khán giả theo dõi' : 'Live Spectators';

  String get connectTitle => isVi ? 'Kết nối máy chủ' : 'Connect to Server';
  String get connectSubtitle => isVi
      ? 'Nhập địa chỉ server TCP và nickname của bạn để vào sảnh chờ.'
      : 'Enter the TCP server address and your nickname to enter the lobby.';
  String get labelIp => 'Server IP';
  String get labelPort => isVi ? 'Cổng (Port)' : 'Port';
  String get labelNick => isVi ? 'Tên hiển thị (Nickname)' : 'Nickname';
  String get hintIp => '127.0.0.1 / localhost';
  String get hintPort => '9090';
  String get hintNick => 'nguyen_van_a';
  String get btnConnect => isVi ? 'Kết nối vào sảnh' : 'Connect to Lobby';
  String get connecting => isVi ? 'Đang kết nối...' : 'Connecting...';
  String get savedHint => isVi
      ? 'Tự động lưu IP, Port & Nickname gần nhất'
      : 'Remembers your last IP, Port & Nickname';

  String get errInvalidIp => isVi
      ? 'Địa chỉ Server IP phải là IPv4 hợp lệ hoặc localhost.'
      : 'Server IP must be a valid IPv4 address or localhost.';
  String get errInvalidPort => isVi
      ? 'Port phải là số nguyên trong khoảng 1024 – 65535.'
      : 'Port must be an integer between 1024 and 65535.';
  String get errInvalidNick => isVi
      ? 'Nickname dài 3–20 ký tự, chỉ gồm chữ, số và dấu _.'
      : 'Nickname must be 3–20 characters (letters, digits, underscore).';
  String get errTimeout => isVi
      ? 'Kết nối tới máy chủ quá thời gian chờ (Timeout).'
      : 'Connection to server timed out.';
  String get errRefused => isVi
      ? 'Không thể kết nối tới máy chủ. Vui lòng kiểm tra IP/Port.'
      : 'Unable to reach server. Please check IP and Port.';
  String get errNicknameTaken => isVi
      ? 'Tên hiển thị này đã có người sử dụng trên sảnh.'
      : 'This nickname is already taken online.';
  String get errDisconnected => isVi
      ? 'Mất kết nối tới máy chủ.'
      : 'Disconnected from server.';

  String get tabLobby => isVi ? 'Sảnh chờ' : 'Lobby';
  String get tabHistory => isVi ? 'Lịch sử đấu' : 'Match History';
  String get btnDisconnect => isVi ? 'Ngắt kết nối' : 'Disconnect';

  String get onlinePlayers => isVi ? 'Người chơi trực tuyến' : 'Online Players';
  String get onlineSub => isVi
      ? 'Trạng thái cập nhật theo thời gian thực từ máy chủ.'
      : 'Player presence updates in real time from the server.';
  String get activeMatches => isVi ? 'Phòng đang đấu' : 'Active Matches';
  String get matchesSub => isVi
      ? 'Danh sách các trận đấu đang diễn ra để vào xem trực tiếp.'
      : 'Live matches currently in progress for spectators.';

  String get emptyPlayers => isVi
      ? 'Chưa có người chơi nào trực tuyến.'
      : 'No players online yet.';
  String get emptyMatches => isVi
      ? 'Hiện chưa có trận đấu nào đang diễn ra.'
      : 'No active matches right now.';

  String get statusIdle => isVi ? 'Rảnh (IDLE)' : 'IDLE';
  String get statusInviting => isVi ? 'Đang mời' : 'INVITING';
  String get statusInMatch => isVi ? 'Đang đấu' : 'IN_MATCH';
  String get btnChallenge => isVi ? 'Thách đấu' : 'Challenge';
  String get btnWatch => isVi ? 'Xem trực tiếp' : 'Watch';
  String get youTag => isVi ? 'Bạn' : 'You';
  String get spectatorsLabel => isVi ? 'khán giả' : 'spectators';

  String inviteQueuedNotice(String nickname) => isVi
      ? 'Sẵn sàng gửi lời mời tới $nickname (sẽ kích hoạt ở Issue #13).'
      : 'Ready to invite $nickname (enabled in Issue #13).';
  String watchNotice(String matchId) => isVi
      ? 'Sẵn sàng xem trực tiếp phòng $matchId.'
      : 'Ready to watch match $matchId.';

  String get historyTitle => isVi ? 'Lịch sử đấu' : 'Match History';
  String get historySubtitle => isVi
      ? 'Khu vực hiển thị kết quả các trận đã đấu của bạn.'
      : 'Area for your completed match records.';
  String get historyPlaceholderNote => isVi
      ? 'Màn hình Lịch sử đấu (Placeholder UI) — dữ liệu thật sẽ được nạp qua REST API ở Sprint tiếp theo.'
      : 'Match History Placeholder UI — real match records will load from the REST API in the next sprint.';

  // Invite modals & notices (#13)
  String get outInviteTitle => isVi ? 'Đang chờ phản hồi...' : 'Waiting for reply...';
  String outInviteSub(String nickname) => isVi
      ? 'Đã gửi lời mời thách đấu tới $nickname'
      : 'Challenge sent to $nickname';
  String get btnCancelInvite => isVi ? 'Hủy lời mời' : 'Cancel Invite';

  String get inInviteTitle => isVi ? 'Lời mời thách đấu!' : 'Incoming Challenge!';
  String inInviteSub(String nickname) => isVi
      ? '$nickname muốn đấu xếp hình 1v1 với bạn.'
      : '$nickname challenged you to a 1v1 jigsaw duel.';
  String get btnAcceptInvite => isVi ? 'Chấp nhận' : 'Accept';
  String get btnDeclineInvite => isVi ? 'Từ chối' : 'Decline';

  String get noticeInviteCancelled => isVi
      ? 'Bạn đã hủy lời mời thách đấu.'
      : 'Challenge invite cancelled.';
  String get noticeOpponentCancelled => isVi
      ? 'Đối thủ đã hủy lời mời thách đấu.'
      : 'The challenger cancelled the invite.';
  String get noticeInviteDeclined => isVi
      ? 'Lời mời thách đấu đã bị từ chối.'
      : 'Challenge invite was declined.';
  String get noticeInviteExpired => isVi
      ? 'Lời mời thách đấu đã hết hạn.'
      : 'Challenge invite has expired.';
  String get noticeOpponentDisconnected => isVi
      ? 'Đối thủ đã mất kết nối.'
      : 'Opponent disconnected.';

  String get errTargetBusy => isVi
      ? 'Người chơi này đang bận hoặc đang trong trận đấu.'
      : 'This player is busy or already in a match.';
  String get errTargetOffline => isVi
      ? 'Người chơi này hiện không còn trực tuyến.'
      : 'This player is no longer online.';
  String get errInviteAlreadyPending => isVi
      ? 'Bạn đang có một lời mời khác chưa kết thúc.'
      : 'You already have a pending invite.';
  String get errInviteExpired => isVi
      ? 'Lời mời không tồn tại hoặc đã hết hạn.'
      : 'Invite does not exist or has expired.';
  String get errSendFailed => isVi
      ? 'Không thể gửi yêu cầu tới máy chủ.'
      : 'Unable to send request to server.';

  // Match prep screen (after 0x08 ROOM_JOINED)
  String get matchPrepTitle => isVi ? 'Đã vào phòng đấu!' : 'Room Joined!';
  String get matchPrepSub => isVi
      ? 'Đã ghép cặp thành công. Chuẩn bị bước vào trận xếp hình 1v1.'
      : 'Matched successfully. Getting ready for your 1v1 jigsaw duel.';
  String get matchPrepWaiting => isVi
      ? 'Đang chờ máy chủ bắt đầu trận đấu (GAME_START)...'
      : 'Waiting for server to start the match (GAME_START)...';
  String get roomLabel => isVi ? 'Phòng' : 'Room';
  String get matchLabel => isVi ? 'Trận' : 'Match';
}
