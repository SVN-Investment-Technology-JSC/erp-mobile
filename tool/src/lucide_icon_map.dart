// Bảng đổi icon Material (`Icons.*`) → Lucide (`LucideIcons.*`, gói lucide_icons_flutter) cho mobile dùng
// cùng bộ icon với web (lucide-react). Dùng bởi tool/lucide_icon_codemod.dart và test chặn icon Material mới.
//
// Nguyên tắc chọn:
// - Khái niệm web đã có icon thì dùng đúng icon đó (ghi `web X` ở cuối dòng, tên lucide-react).
// - Còn lại chọn icon Lucide gần nghĩa nhất. Biến thể tô đầy / viền / bo góc (`_outlined`, `_rounded`,
//   `_sharp`, `_outline`, `_border`) của cùng một icon Material đổi về cùng một icon Lucide (Lucide chỉ có nét).
// - Icon Material mới chưa có trong bảng: codemod tự thử tên gốc bỏ hậu tố biến thể; không được thì báo để thêm vào đây.
//
// Thêm dòng mới: 'tên_material': 'tênLucide' (tên hằng của LucideIcons, xem https://lucide.dev/icons).

/// Tên icon Material → tên hằng `LucideIcons`.
const Map<String, String> kMaterialToLucide = {
  'access_time': 'clock', // web Clock (Công của tôi, đơn OT)
  'access_time_filled_rounded': 'clock',
  'access_time_rounded': 'clock', // web Clock (Công của tôi, đơn OT)
  'account_balance_outlined': 'landmark', // web Landmark (ngân hàng)
  'account_balance_rounded': 'landmark', // web Landmark (ngân hàng)
  'account_balance_wallet_outlined': 'wallet', // web Wallet (Tiền lương, công nợ)
  'account_circle_outlined': 'circleUser', // web UserCircle (Hồ sơ và lương)
  'account_tree': 'network', // web Network (Cây tài sản)
  'account_tree_outlined': 'network', // web Network (Cây tài sản)
  'add': 'plus', // web Plus
  'add_alert_rounded': 'bellPlus',
  'add_box_outlined': 'squarePlus',
  'add_circle_outline': 'circlePlus',
  'add_circle_outline_rounded': 'circlePlus',
  'add_comment_outlined': 'messageSquarePlus',
  'add_link': 'link2',
  'add_link_rounded': 'link2',
  'add_moderator_outlined': 'shieldPlus',
  'add_rounded': 'plus', // web Plus
  'add_to_drive_outlined': 'hardDriveUpload',
  'admin_panel_settings_outlined': 'shieldCheck', // web ShieldCheck (Vai trò & phân quyền)
  'admin_panel_settings_rounded': 'shieldCheck', // web ShieldCheck (Vai trò & phân quyền)
  'alarm': 'alarmClock',
  'alarm_add_rounded': 'alarmClockPlus',
  'alarm_off_rounded': 'alarmClockOff',
  'alarm_outlined': 'alarmClock',
  'alarm_rounded': 'alarmClock',
  'all_inbox_outlined': 'inbox',
  'all_inbox_rounded': 'inbox',
  'alternate_email': 'atSign',
  'alternate_email_rounded': 'atSign',
  'alt_route': 'workflow', // web Workflow (quy trình)
  'alt_route_outlined': 'workflow', // web Workflow (quy trình)
  'alt_route_rounded': 'workflow', // web Workflow (quy trình)
  'analytics': 'chartColumn',
  'analytics_outlined': 'chartColumn',
  'apartment_outlined': 'building2', // web Building2
  'apartment_rounded': 'building2', // web Building2
  'apps': 'layoutGrid', // web LayoutGrid
  'apps_outlined': 'layoutGrid', // web LayoutGrid
  'apps_rounded': 'layoutGrid', // web LayoutGrid
  'archive_outlined': 'archive', // web Archive
  'arrow_back': 'arrowLeft',
  'arrow_back_ios_new': 'chevronLeft',
  'arrow_back_ios_new_rounded': 'chevronLeft',
  'arrow_back_ios_rounded': 'chevronLeft',
  'arrow_back_rounded': 'arrowLeft',
  'arrow_downward': 'arrowDown',
  'arrow_downward_rounded': 'arrowDown',
  'arrow_drop_down': 'chevronDown',
  'arrow_drop_down_rounded': 'chevronDown',
  'arrow_drop_up_rounded': 'chevronUp',
  'arrow_forward': 'arrowRight',
  'arrow_forward_ios': 'chevronRight',
  'arrow_forward_ios_rounded': 'chevronRight',
  'arrow_forward_rounded': 'arrowRight',
  'arrow_upward': 'arrowUp',
  'arrow_upward_rounded': 'arrowUp',
  'article_outlined': 'fileText',
  'assessment_outlined': 'chartColumn',
  'assignment_ind_outlined': 'squareUser',
  'assignment_ind_rounded': 'squareUser',
  'assignment_late_outlined': 'clipboardX',
  'assignment_outlined': 'clipboardList', // web ClipboardList (Hồ sơ xử lý, công việc)
  'assignment_turned_in_outlined': 'clipboardCheck',
  'attach_file': 'paperclip', // web Paperclip
  'attach_file_rounded': 'paperclip', // web Paperclip
  'attach_money_rounded': 'banknote',
  'audiotrack_outlined': 'music',
  'audiotrack_rounded': 'music',
  'auto_awesome': 'sparkles', // web Sparkles
  'auto_awesome_mosaic_outlined': 'layoutDashboard',
  'auto_mode_outlined': 'refreshCcwDot',
  'badge_outlined': 'idCard',
  'bar_chart_outlined': 'chartColumn', // web BarChart3 (Báo cáo)
  'bar_chart_rounded': 'chartColumn', // web BarChart3 (Báo cáo)
  'beach_access_outlined': 'umbrella', // web Umbrella
  'beach_access_rounded': 'umbrella', // web Umbrella
  'block': 'ban', // web Ban
  'block_outlined': 'ban', // web Ban
  'block_rounded': 'ban', // web Ban
  'bluetooth_audio_rounded': 'bluetooth',
  'bolt': 'zap',
  'bookmark_add_outlined': 'bookmarkPlus',
  'bookmark_border_rounded': 'bookmark',
  'bookmark_rounded': 'bookmark',
  'book_outlined': 'book',
  'broken_image': 'imageOff',
  'broken_image_outlined': 'imageOff',
  'bug_report_outlined': 'bug',
  'build': 'wrench',
  'build_circle_outlined': 'wrench',
  'build_outlined': 'wrench',
  'business': 'building2',
  'business_center': 'briefcase', // web Briefcase (công tác)
  'business_center_outlined': 'briefcase', // web Briefcase (công tác)
  'business_outlined': 'building2',
  'business_rounded': 'building2',
  'cable_rounded': 'cable',
  'cake_outlined': 'cake',
  'calculate_outlined': 'calculator', // web Calculator
  'calculate_rounded': 'calculator', // web Calculator
  'calendar_month_outlined': 'calendarDays', // web CalendarDays (Phép năm, lịch)
  'calendar_month_rounded': 'calendarDays', // web CalendarDays (Phép năm, lịch)
  'calendar_today': 'calendar',
  'calendar_today_outlined': 'calendar',
  'calendar_today_rounded': 'calendar',
  'calendar_view_month_rounded': 'calendarDays',
  'call_end_rounded': 'phoneOff', // web PhoneOff
  'call_made_rounded': 'phoneOutgoing',
  'call_missed_rounded': 'phoneMissed',
  'call_outlined': 'phone', // web Phone
  'call_received_rounded': 'phoneIncoming',
  'call_rounded': 'phone', // web Phone
  'camera_alt_outlined': 'camera',
  'camera_alt_rounded': 'camera',
  'cameraswitch_rounded': 'switchCamera',
  'campaign_outlined': 'megaphone',
  'cancel': 'circleX', // web XCircle
  'cancel_outlined': 'circleX', // web XCircle
  'cancel_rounded': 'circleX', // web XCircle
  'card_membership': 'badgeCheck',
  'category_outlined': 'shapes',
  'chat_bubble_outline': 'messageCircle', // web MessageCircle (chat)
  'chat_bubble_outline_rounded': 'messageCircle', // web MessageCircle (chat)
  'chat_bubble_rounded': 'messageCircle', // web MessageCircle (chat)
  'chat_rounded': 'messageCircle',
  'check': 'check',
  'check_box': 'squareCheckBig',
  'check_box_outline_blank': 'square',
  'check_box_outline_blank_rounded': 'square',
  'check_box_outlined': 'squareCheckBig',
  'check_box_rounded': 'squareCheckBig',
  'check_circle': 'circleCheck', // web CheckCircle2
  'check_circle_outline': 'circleCheck', // web CheckCircle2
  'check_circle_outline_rounded': 'circleCheck', // web CheckCircle2
  'check_circle_rounded': 'circleCheck', // web CheckCircle2
  'checklist': 'listChecks', // web ListChecks
  'checklist_outlined': 'listChecks', // web ListChecks
  'checklist_rounded': 'listChecks', // web ListChecks
  'check_rounded': 'check',
  'chevron_left': 'chevronLeft',
  'chevron_left_rounded': 'chevronLeft',
  'chevron_right': 'chevronRight',
  'chevron_right_rounded': 'chevronRight',
  'circle_outlined': 'circleDot', // web CircleDot
  'clear': 'x',
  'clear_all': 'listX',
  'clear_rounded': 'x',
  'close': 'x', // web X
  'close_rounded': 'x', // web X
  'cloud': 'cloud',
  'cloud_off_outlined': 'cloudOff',
  'cloud_off_rounded': 'cloudOff',
  'cloud_upload_outlined': 'cloudUpload', // web UploadCloud
  'comments_disabled_outlined': 'messageSquareOff',
  'commute_outlined': 'car',
  'contact_phone_outlined': 'contact',
  'contacts_outlined': 'bookUser', // web BookUser
  'content_copy_rounded': 'copy',
  'content_paste_rounded': 'clipboardPaste',
  'copy': 'copy', // web Copy
  'copy_all_rounded': 'copy',
  'copy_outlined': 'copy', // web Copy
  'copy_rounded': 'copy', // web Copy
  'corporate_fare': 'building2',
  'create_new_folder_outlined': 'folderPlus', // web FolderPlus
  'credit_card_outlined': 'creditCard',
  'crop_free': 'scan',
  'dashboard_customize_outlined': 'layoutDashboard',
  'dashboard_outlined': 'layoutDashboard',
  'date_range_outlined': 'calendarRange',
  'date_range_rounded': 'calendarRange',
  'delete': 'trash2', // web Trash2
  'delete_outline': 'trash2', // web Trash2
  'delete_outline_rounded': 'trash2', // web Trash2
  'description_outlined': 'fileText', // web FileText (Đơn từ của tôi, tài liệu)
  'description_rounded': 'fileText', // web FileText (Đơn từ của tôi, tài liệu)
  'developer_mode_rounded': 'codeXml',
  'devices_other_outlined': 'hardDrive', // web HardDrive (Tài sản)
  'devices_other_rounded': 'hardDrive', // web HardDrive (Tài sản)
  'devices_outlined': 'monitorSmartphone',
  'diamond_outlined': 'diamond',
  'directions_car_filled_outlined': 'car',
  'directions_car_outlined': 'car',
  'directions_car_rounded': 'car',
  'dns_outlined': 'server',
  'dns_rounded': 'server',
  'domain': 'building',
  'done_all_rounded': 'checkCheck', // web CheckCheck
  'done_rounded': 'check',
  'do_not_disturb_on_outlined': 'circleMinus',
  'download': 'download', // web Download
  'download_outlined': 'download', // web Download
  'download_rounded': 'download', // web Download
  'drafts_outlined': 'mailOpen',
  'drag_indicator': 'gripVertical', // web GripVertical
  'drag_indicator_rounded': 'gripVertical', // web GripVertical
  'drive_file_move_outlined': 'folderInput', // web FolderInput
  'drive_file_rename_outline_rounded': 'pencilLine', // web PencilLine
  'dynamic_feed_rounded': 'newspaper',
  'eco_outlined': 'leaf',
  'edit': 'pencil', // web Pencil
  'edit_calendar_outlined': 'calendarCog',
  'edit_calendar_rounded': 'calendarCog',
  'edit_document': 'filePen', // web FilePen
  'edit_note': 'notebookPen', // web NotebookPen
  'edit_note_outlined': 'notebookPen', // web NotebookPen
  'edit_note_rounded': 'notebookPen', // web NotebookPen
  'edit_outlined': 'pencil', // web Pencil
  'email_outlined': 'mail',
  'emoji_emotions_outlined': 'smile', // web Smile
  'error_outline': 'circleAlert', // web AlertCircle
  'error_outline_rounded': 'circleAlert', // web AlertCircle
  'event': 'calendar',
  'event_available': 'calendarCheck', // web CalendarCheck
  'event_available_outlined': 'calendarCheck', // web CalendarCheck
  'event_available_rounded': 'calendarCheck', // web CalendarCheck
  'event_busy_rounded': 'calendarX',
  'event_note_outlined': 'calendarClock', // web CalendarClock (hoạt động CRM)
  'event_outlined': 'calendar',
  'event_repeat_rounded': 'calendarSync',
  'event_rounded': 'calendar',
  'exit_to_app_rounded': 'logOut',
  'expand_less': 'chevronUp',
  'expand_less_rounded': 'chevronUp',
  'expand_more': 'chevronDown',
  'expand_more_rounded': 'chevronDown',
  'face_rounded': 'scanFace',
  'fact_check_outlined': 'clipboardCheck', // web ClipboardCheck (Đơn từ cần xử lý)
  'family_restroom_outlined': 'users',
  'favorite': 'heart',
  'favorite_border_rounded': 'heart',
  'file_copy_outlined': 'copy',
  'file_download_outlined': 'download',
  'file_upload_outlined': 'upload',
  'filter_alt_off_outlined': 'funnelX',
  'filter_alt_outlined': 'funnel',
  'filter_list': 'listFilter', // web ListFilter
  'filter_list_rounded': 'listFilter', // web ListFilter
  'fingerprint_rounded': 'fingerprint', // web Fingerprint
  'flag': 'flag',
  'flag_outlined': 'flag',
  'flash_on': 'zap',
  'flash_on_outlined': 'zap',
  'flight_takeoff': 'plane', // web Plane (công tác)
  'folder': 'folder',
  'folder_off_outlined': 'folderX',
  'folder_open_outlined': 'folderOpen',
  'folder_open_rounded': 'folderOpen',
  'folder_outlined': 'folder',
  'folder_rounded': 'folder',
  'folder_special_outlined': 'folderHeart',
  'folder_zip_outlined': 'folderArchive', // web FolderArchive
  'format_bold': 'bold',
  'format_italic': 'italic',
  'format_list_bulleted': 'list',
  'format_list_bulleted_rounded': 'list',
  'format_list_numbered': 'listOrdered',
  'format_strikethrough': 'strikethrough',
  'forum_outlined': 'messagesSquare', // web MessagesSquare
  'forward': 'forward', // web Forward
  'forward_rounded': 'forward', // web Forward
  'fullscreen_exit': 'minimize2',
  'gavel_outlined': 'gavel',
  'gps_fixed_rounded': 'crosshair',
  'grid_off_rounded': 'grid2x2X',
  'grid_on_rounded': 'grid3x3', // web Grid3x3 (Ma trận bảo trì)
  'grid_view_outlined': 'layoutGrid',
  'grid_view_rounded': 'layoutGrid',
  'group_add': 'usersRound', // nút Tạo nhóm chat: khác userPlus của nút Mời khách bên cạnh
  'group_add_outlined': 'usersRound',
  'group_add_rounded': 'usersRound',
  'group_off_outlined': 'userX',
  'group_off_rounded': 'userX',
  'group_outlined': 'users',
  'group_remove_rounded': 'userMinus',
  'groups_2_outlined': 'users',
  'groups_outlined': 'users', // web Users (Nhân sự)
  'groups_rounded': 'users', // web Users (Nhân sự)
  'group_work_outlined': 'users',
  'handshake_outlined': 'handshake',
  'headphones_rounded': 'headphones',
  'help_outline': 'circleHelp', // web CircleHelp
  'help_outline_rounded': 'circleHelp', // web CircleHelp
  'hide_image_outlined': 'imageOff',
  'history': 'history', // web History
  'history_edu_outlined': 'fileSignature', // web FileSignature (Hợp đồng CRM)
  'history_edu_rounded': 'fileSignature', // web FileSignature (Hợp đồng CRM)
  'history_outlined': 'history', // web History
  'history_rounded': 'history', // web History
  'history_toggle_off_rounded': 'history',
  'home': 'house', // web Home/House (Bàn làm việc)
  'home_outlined': 'house', // web Home/House (Bàn làm việc)
  'home_rounded': 'house', // web Home/House (Bàn làm việc)
  'home_work_outlined': 'house',
  'hourglass_bottom_rounded': 'hourglass',
  'hourglass_disabled_outlined': 'timerOff',
  'hourglass_empty': 'hourglass',
  'hourglass_empty_rounded': 'hourglass',
  'hourglass_top_rounded': 'hourglass',
  'how_to_reg_outlined': 'userCheck', // web UserCheck
  'hub_outlined': 'network',
  'image_not_supported_outlined': 'imageOff',
  'image_outlined': 'image',
  'inbox_outlined': 'inbox',
  'info_outline': 'info', // web Info
  'info_outline_rounded': 'info', // web Info
  'insert_chart_outlined_rounded': 'chartColumn',
  'insert_drive_file_outlined': 'file',
  'insert_drive_file_rounded': 'file',
  'inventory_2': 'package', // web Package
  'inventory_2_outlined': 'package', // web Package
  'inventory_outlined': 'package',
  'ios_share_rounded': 'share',
  'keyboard_alt_outlined': 'keyboard',
  'keyboard_arrow_down': 'chevronDown',
  'keyboard_arrow_down_rounded': 'chevronDown',
  'keyboard_arrow_right': 'chevronRight',
  'keyboard_arrow_right_rounded': 'chevronRight',
  'keyboard_arrow_up': 'chevronUp',
  'keyboard_arrow_up_rounded': 'chevronUp',
  'keyboard_rounded': 'keyboard',
  'key_rounded': 'keyRound', // web KeyRound
  'label': 'tag', // web Tag
  'label_outline': 'tag', // web Tag
  'label_outline_rounded': 'tag', // web Tag
  'language_outlined': 'globe',
  'language_rounded': 'globe',
  'layers_outlined': 'layers',
  'library_add_check_outlined': 'copyCheck',
  'lightbulb_outline_rounded': 'lightbulb',
  'linear_scale_rounded': 'gitCommitHorizontal',
  'link': 'link2', // web Link2
  'link_off': 'unlink', // web Unlink
  'link_off_rounded': 'unlink', // web Unlink
  'link_rounded': 'link2', // web Link2
  'local_cafe_outlined': 'coffee',
  'local_shipping_outlined': 'truck', // web Truck
  'location_on_outlined': 'mapPin', // web MapPin
  'location_on_rounded': 'mapPin', // web MapPin
  'lock_clock_rounded': 'lockKeyhole',
  'lock_open': 'lockOpen',
  'lock_open_outlined': 'lockOpen',
  'lock_open_rounded': 'lockOpen',
  'lock_outline': 'lock', // web Lock
  'lock_outline_rounded': 'lock', // web Lock
  'lock_rounded': 'lock', // web Lock
  'login_rounded': 'logIn',
  'logout': 'logOut',
  'logout_rounded': 'logOut',
  'mail_outline': 'mail', // web Mail
  'mail_outline_rounded': 'mail', // web Mail
  'manage_accounts_outlined': 'userCog', // web UserCog
  'mark_chat_read_outlined': 'messageSquareText',
  'mark_chat_unread_outlined': 'messageSquareDot',
  'mark_email_read_outlined': 'mailOpen',
  'mark_email_unread_outlined': 'mail',
  'meeting_room_outlined': 'doorOpen', // web DoorOpen (phòng họp)
  'menu_book_outlined': 'bookOpen',
  'menu_book_rounded': 'bookOpen',
  'menu_rounded': 'menu',
  'mic_none_rounded': 'mic',
  'mic_off_rounded': 'micOff', // web MicOff
  'mic_rounded': 'mic',
  'monitor_heart_outlined': 'activity', // web Activity (Giám sát chấm công)
  'more_horiz': 'ellipsis', // web MoreHorizontal
  'more_horiz_rounded': 'ellipsis', // web MoreHorizontal
  'more_time_rounded': 'clockPlus',
  'more_vert': 'ellipsisVertical', // web MoreVertical
  'more_vert_rounded': 'ellipsisVertical', // web MoreVertical
  'move_to_inbox_outlined': 'inbox',
  'move_to_inbox_rounded': 'inbox',
  'movie_outlined': 'film',
  'my_location_rounded': 'locateFixed',
  'navigation_outlined': 'navigation',
  'newspaper_outlined': 'newspaper',
  'newspaper_rounded': 'newspaper',
  'nights_stay_outlined': 'moon', // web Moon (ca đêm)
  'no_photography_outlined': 'cameraOff',
  'north_east': 'arrowUpRight',
  'north_east_rounded': 'arrowUpRight',
  'note_add_outlined': 'filePlus', // web FilePlus
  'notes_rounded': 'alignLeft',
  'notifications_active_outlined': 'bellRing', // web BellRing (Theo dõi đôn đốc)
  'notifications_none_rounded': 'bell',
  'notifications_off_outlined': 'bellOff', // web BellOff
  'notifications_off_rounded': 'bellOff', // web BellOff
  'notifications_outlined': 'bell',
  'open_in_browser_rounded': 'externalLink',
  'open_in_new': 'externalLink', // web ExternalLink
  'open_in_new_rounded': 'externalLink', // web ExternalLink
  'palette_outlined': 'palette',
  'pause_circle_outline': 'circlePause',
  'pause_rounded': 'pause',
  'payments_outlined': 'banknote', // web Banknote
  'pending_actions_outlined': 'clipboardClock',
  'people_alt_outlined': 'users',
  'people_alt_rounded': 'users',
  'people_outline': 'users',
  'people_outline_rounded': 'users',
  'perm_camera_mic_rounded': 'video',
  'perm_contact_calendar_outlined': 'bookUser',
  'perm_media_outlined': 'images', // web Images
  'perm_media_rounded': 'images', // web Images
  'person': 'user', // web User
  'person_add_alt': 'userPlus',
  'person_add_alt_1': 'userPlus', // web UserPlus
  'person_add_alt_1_outlined': 'userPlus', // web UserPlus
  'person_add_alt_1_rounded': 'userPlus', // web UserPlus
  'person_add_alt_outlined': 'userPlus',
  'person_off_outlined': 'userX', // web UserX
  'person_off_rounded': 'userX', // web UserX
  'person_outline': 'user', // web User
  'person_outline_rounded': 'user', // web User
  'person_pin_rounded': 'circleUser',
  'person_remove_alt_1_outlined': 'userMinus',
  'person_remove_outlined': 'userMinus',
  'person_rounded': 'user', // web User
  'person_search_outlined': 'userSearch',
  'person_search_rounded': 'userSearch',
  'phone_android': 'smartphone',
  'phone_callback_rounded': 'phoneIncoming',
  'phone_in_talk_rounded': 'phoneCall', // web PhoneCall
  'phone_iphone_outlined': 'smartphone',
  'phone_outlined': 'phone',
  'phone_rounded': 'phone',
  'photo_camera_outlined': 'camera',
  'photo_library_outlined': 'images',
  'picture_as_pdf_outlined': 'fileText',
  'pie_chart_outline': 'chartPie', // web ChartPie (báo cáo tài chính)
  'pie_chart_outline_rounded': 'chartPie', // web ChartPie (báo cáo tài chính)
  'place_outlined': 'mapPin',
  'play_arrow': 'play',
  'play_arrow_rounded': 'play',
  'play_circle_fill_rounded': 'circlePlay',
  'play_circle_outline': 'circlePlay',
  'play_circle_outline_rounded': 'circlePlay',
  'playlist_add': 'listPlus',
  'playlist_add_rounded': 'listPlus',
  'poll_outlined': 'vote', // web Vote (bình chọn)
  'precision_manufacturing_outlined': 'factory', // web Factory
  'price_change_outlined': 'receiptText',
  'price_check_outlined': 'receiptText',
  'print_outlined': 'printer', // web Printer
  'psychology_outlined': 'brain',
  'publish_rounded': 'arrowUpToLine',
  'push_pin': 'pin', // web Pin
  'push_pin_outlined': 'pin', // web Pin
  'push_pin_rounded': 'pin', // web Pin
  'qr_code': 'qrCode',
  'qr_code_2': 'qrCode',
  'qr_code_2_rounded': 'qrCode',
  'qr_code_scanner_rounded': 'scanQrCode',
  'query_stats': 'chartLine',
  'radio_button_checked': 'circleDot',
  'radio_button_checked_rounded': 'circleDot',
  'radio_button_off': 'circle',
  'radio_button_off_rounded': 'circle',
  'radio_button_unchecked': 'circle',
  'radio_button_unchecked_rounded': 'circle',
  'rate_review_outlined': 'messageSquareText',
  'receipt_long_outlined': 'receiptText', // web ReceiptText
  'receipt_long_rounded': 'receiptText', // web ReceiptText
  'receipt_outlined': 'receiptText',
  'refresh': 'refreshCw', // web RefreshCw
  'refresh_rounded': 'refreshCw', // web RefreshCw
  'remove': 'minus',
  'remove_circle_outline': 'circleMinus',
  'remove_red_eye_outlined': 'eye',
  'remove_rounded': 'minus',
  'repeat': 'repeat',
  'repeat_rounded': 'repeat',
  'replay': 'rotateCcw', // web RotateCcw
  'replay_rounded': 'rotateCcw', // web RotateCcw
  'reply': 'reply', // web Reply
  'reply_all': 'replyAll',
  'reply_rounded': 'reply', // web Reply
  'report_gmailerrorred_outlined': 'octagonAlert',
  'request_quote_outlined': 'fileText', // web FileText (Báo giá)
  'restart_alt_rounded': 'rotateCcw',
  'restore': 'archiveRestore',
  'route_outlined': 'route',
  'router_outlined': 'router',
  'router_rounded': 'router',
  'save_outlined': 'save',
  'save_rounded': 'save',
  'schedule': 'clock',
  'schedule_outlined': 'clock',
  'schedule_rounded': 'clock',
  'screen_rotation': 'rotateCwSquare',
  'screen_share_rounded': 'screenShare',
  'search': 'search', // web Search
  'search_off': 'searchX', // web SearchX
  'search_off_rounded': 'searchX', // web SearchX
  'search_rounded': 'search', // web Search
  'security': 'shield',
  'security_outlined': 'shield',
  'segment_rounded': 'alignLeft',
  'sell_outlined': 'tag',
  'send': 'send', // web Send
  'send_outlined': 'send', // web Send
  'send_rounded': 'send', // web Send
  'settings_ethernet_rounded': 'ethernetPort',
  'settings_outlined': 'settings', // web Settings
  'settings_suggest_outlined': 'settings2',
  'share_outlined': 'share2', // web Share2
  'share_rounded': 'share2', // web Share2
  'shield': 'shield',
  'shield_outlined': 'shield',
  'shopping_cart_outlined': 'shoppingCart', // web ShoppingCart (Đơn hàng)
  'signal_cellular_connected_no_internet_4_bar_rounded': 'wifiOff',
  'signal_wifi_off_rounded': 'wifiOff',
  'skip_next_outlined': 'skipForward',
  'slideshow_outlined': 'presentation', // web Presentation
  'smartphone_rounded': 'smartphone',
  'sms_outlined': 'messageSquareMore',
  'sort': 'arrowUpDown',
  'sort_by_alpha_rounded': 'arrowDownAZ',
  'sort_rounded': 'arrowUpDown',
  'south_west': 'arrowDownLeft',
  'south_west_rounded': 'arrowDownLeft',
  'space_dashboard_outlined': 'layoutDashboard', // web LayoutDashboard (Tổng quan)
  'space_dashboard_rounded': 'layoutDashboard', // web LayoutDashboard (Tổng quan)
  'sports_soccer_outlined': 'volleyball',
  'star_border_rounded': 'star',
  'stars_rounded': 'crown', // web Crown (trưởng nhóm)
  'sticky_note_2_outlined': 'stickyNote',
  'stop_circle_outlined': 'circleStop',
  'stop_rounded': 'square',
  'subdirectory_arrow_right': 'cornerDownRight', // web CornerDownRight
  'subdirectory_arrow_right_rounded': 'cornerDownRight', // web CornerDownRight
  'summarize_outlined': 'clipboardList',
  'support_agent': 'headset', // web Headset
  'support_agent_rounded': 'headset', // web Headset
  'swap_horiz': 'arrowLeftRight', // web ArrowLeftRight (đổi ca, chuyển tiền)
  'swap_horiz_rounded': 'arrowLeftRight', // web ArrowLeftRight (đổi ca, chuyển tiền)
  'swap_vert': 'arrowDownUp',
  'swap_vert_rounded': 'arrowDownUp',
  'swipe_left_rounded': 'hand',
  'sync': 'refreshCw',
  'sync_alt_rounded': 'arrowRightLeft',
  'sync_rounded': 'refreshCw',
  'system_update_rounded': 'smartphone',
  'table_chart_outlined': 'table2', // web Table2 (Ma trận RCSI)
  'table_view_outlined': 'sheet',
  'tag': 'hash', // web Hash
  'tag_rounded': 'hash', // web Hash
  'task_alt': 'circleCheckBig',
  'task_alt_rounded': 'circleCheckBig',
  'text_fields_rounded': 'type', // web Type
  'thumb_up': 'thumbsUp',
  'thumb_up_alt_outlined': 'thumbsUp',
  'thumb_up_rounded': 'thumbsUp',
  'timelapse_outlined': 'timer',
  'timeline_rounded': 'chartNoAxesGantt',
  'timer_outlined': 'timer',
  'today_rounded': 'calendarCheck',
  'touch_app_outlined': 'pointer',
  'track_changes_rounded': 'target', // web Target (Cơ hội CRM)
  'trending_down_rounded': 'trendingDown',
  'trending_up_rounded': 'trendingUp', // web TrendingUp (lương)
  'tune': 'slidersHorizontal', // web SlidersHorizontal
  'tune_outlined': 'slidersHorizontal', // web SlidersHorizontal
  'tune_rounded': 'slidersHorizontal', // web SlidersHorizontal
  'unarchive_outlined': 'archiveRestore', // web ArchiveRestore
  'undo': 'undo2', // web Undo2
  'undo_outlined': 'undo2', // web Undo2
  'undo_rounded': 'undo2', // web Undo2
  'upload': 'upload',
  'upload_file': 'fileUp', // web FileUp
  'upload_file_outlined': 'fileUp', // web FileUp
  'upload_file_rounded': 'fileUp', // web FileUp
  'upload_outlined': 'upload',
  'verified_outlined': 'badgeCheck', // web BadgeCheck
  'verified_rounded': 'badgeCheck', // web BadgeCheck
  'verified_user_outlined': 'shieldCheck', // web ShieldCheck
  'videocam_off_rounded': 'videoOff', // web VideoOff
  'videocam_outlined': 'video', // web Video
  'videocam_rounded': 'video', // web Video
  'view_agenda_rounded': 'rows2',
  'view_column_outlined': 'columns3', // web Columns3
  'view_list_rounded': 'layoutList',
  'view_sidebar_outlined': 'panelRight', // web PanelRight
  'visibility': 'eye', // web Eye
  'visibility_off': 'eyeOff',
  'visibility_off_outlined': 'eyeOff',
  'visibility_outlined': 'eye', // web Eye
  'volume_off_rounded': 'volumeX',
  'volume_up_rounded': 'volume2',
  'vpn_key_outlined': 'keyRound', // web KeyRound
  'warehouse_outlined': 'warehouse', // web Warehouse (Kho hàng)
  'warning_amber_rounded': 'triangleAlert', // web AlertTriangle
  'waving_hand_outlined': 'hand', // web Hand
  'widgets_outlined': 'blocks',
  'wifi_off_rounded': 'wifiOff', // web WifiOff
  'work_outline': 'briefcase', // web Briefcase (dự án)
  'work_outline_rounded': 'briefcase', // web Briefcase (dự án)
  'workspace_premium_outlined': 'award',
  'workspace_premium_rounded': 'award',
};

/// Icon Material được giữ lại vì Lucide không có tương đương hợp lý (lý do ở từng dòng).
const Set<String> kMaterialIconAllowlist = {
  'circle', // chấm tròn đặc làm dấu trạng thái (5–10px); web vẽ chấm bằng span bo tròn, Lucide chỉ có vòng tròn rỗng
  'fiber_manual_record', // chấm tròn đặc làm dấu trạng thái; như circle
  'star_rounded', // sao tô đầy = đã ghim/yêu thích; web tô đầy Star (fill-amber-400), font Lucide không tô được
};
