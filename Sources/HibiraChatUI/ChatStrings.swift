import Foundation

// Generated from the string table shared by every Hibira Chat UI kit
// (iOS, Android, Flutter, React Native). Keep the keys in step.

/// Every text the chat UI shows. Copy a built-in and change what you like.
public struct ChatStrings: Hashable, Sendable {
    public var chats: String
    public var noConversations: String
    public var noMessages: String
    public var placeholder: String
    public var send: String
    public var attach: String
    public var typingOne: String
    public var typingMany: String
    public var edited: String
    public var deleted: String
    public var seen: String
    public var today: String
    public var yesterday: String
    public var loading: String
    public var react: String
    public var copy: String
    public var edit: String
    public var delete: String
    public var translate: String
    public var report: String
    public var cancel: String
    public var save: String
    public var editing: String
    public var closed: String
    public var retry: String
    public var loadError: String
    public var sendError: String
    public var attachment: String
    public var you: String
    public var reported: String

    public init(chats: String, noConversations: String, noMessages: String, placeholder: String, send: String, attach: String, typingOne: String, typingMany: String, edited: String, deleted: String, seen: String, today: String, yesterday: String, loading: String, react: String, copy: String, edit: String, delete: String, translate: String, report: String, cancel: String, save: String, editing: String, closed: String, retry: String, loadError: String, sendError: String, attachment: String, you: String, reported: String) {
        self.chats = chats
        self.noConversations = noConversations
        self.noMessages = noMessages
        self.placeholder = placeholder
        self.send = send
        self.attach = attach
        self.typingOne = typingOne
        self.typingMany = typingMany
        self.edited = edited
        self.deleted = deleted
        self.seen = seen
        self.today = today
        self.yesterday = yesterday
        self.loading = loading
        self.react = react
        self.copy = copy
        self.edit = edit
        self.delete = delete
        self.translate = translate
        self.report = report
        self.cancel = cancel
        self.save = save
        self.editing = editing
        self.closed = closed
        self.retry = retry
        self.loadError = loadError
        self.sendError = sendError
        self.attachment = attachment
        self.you = you
        self.reported = reported
    }

    /// Fills `{name}` / `{count}` placeholders.
    public func format(_ template: String, _ vars: [String: String]) -> String {
        vars.reduce(template) { $0.replacingOccurrences(of: "{\($1.key)}", with: $1.value) }
    }

    /// en
    public static let english = ChatStrings(chats: "Chats", noConversations: "No conversations yet", noMessages: "No messages yet. Say hello!", placeholder: "Message", send: "Send", attach: "Attach a file", typingOne: "{name} is typing…", typingMany: "{count} people are typing…", edited: "edited", deleted: "This message was deleted", seen: "Seen", today: "Today", yesterday: "Yesterday", loading: "Loading…", react: "React", copy: "Copy", edit: "Edit", delete: "Delete", translate: "Translate", report: "Report", cancel: "Cancel", save: "Save", editing: "Editing message", closed: "This conversation has ended", retry: "Retry", loadError: "Couldn't load messages", sendError: "Couldn't send. Tap to retry.", attachment: "Attachment", you: "You", reported: "Reported. Thanks for letting us know.")
    /// zh-TW
    public static let traditionalChinese = ChatStrings(chats: "聊天", noConversations: "還沒有任何對話", noMessages: "還沒有訊息，打聲招呼吧！", placeholder: "輸入訊息", send: "傳送", attach: "附加檔案", typingOne: "{name} 正在輸入…", typingMany: "{count} 個人正在輸入…", edited: "已編輯", deleted: "這則訊息已刪除", seen: "已讀", today: "今天", yesterday: "昨天", loading: "載入中…", react: "表情回應", copy: "複製", edit: "編輯", delete: "刪除", translate: "翻譯", report: "檢舉", cancel: "取消", save: "儲存", editing: "正在編輯訊息", closed: "這個對話已結束", retry: "重試", loadError: "訊息載入失敗", sendError: "傳送失敗，點一下重試", attachment: "附件", you: "你", reported: "已收到檢舉，謝謝你告訴我們。")
    /// zh-CN
    public static let simplifiedChinese = ChatStrings(chats: "聊天", noConversations: "还没有任何对话", noMessages: "还没有消息，打个招呼吧！", placeholder: "输入消息", send: "发送", attach: "添加附件", typingOne: "{name} 正在输入…", typingMany: "{count} 人正在输入…", edited: "已编辑", deleted: "此消息已删除", seen: "已读", today: "今天", yesterday: "昨天", loading: "加载中…", react: "回应", copy: "复制", edit: "编辑", delete: "删除", translate: "翻译", report: "举报", cancel: "取消", save: "保存", editing: "正在编辑消息", closed: "此对话已结束", retry: "重试", loadError: "消息加载失败", sendError: "发送失败，点击重试", attachment: "附件", you: "你", reported: "已收到举报，感谢反馈。")
    /// ja
    public static let japanese = ChatStrings(chats: "チャット", noConversations: "まだ会話はありません", noMessages: "まだメッセージはありません。あいさつしてみましょう！", placeholder: "メッセージ", send: "送信", attach: "ファイルを添付", typingOne: "{name}さんが入力中…", typingMany: "{count}人が入力中…", edited: "編集済み", deleted: "このメッセージは削除されました", seen: "既読", today: "今日", yesterday: "昨日", loading: "読み込み中…", react: "リアクション", copy: "コピー", edit: "編集", delete: "削除", translate: "翻訳", report: "報告", cancel: "キャンセル", save: "保存", editing: "メッセージを編集中", closed: "この会話は終了しました", retry: "再試行", loadError: "メッセージを読み込めませんでした", sendError: "送信できませんでした。タップして再試行", attachment: "添付ファイル", you: "あなた", reported: "報告を受け付けました。ありがとうございます。")
    /// ko
    public static let korean = ChatStrings(chats: "채팅", noConversations: "아직 대화가 없습니다", noMessages: "아직 메시지가 없습니다. 인사해 보세요!", placeholder: "메시지", send: "보내기", attach: "파일 첨부", typingOne: "{name}님이 입력 중…", typingMany: "{count}명이 입력 중…", edited: "수정됨", deleted: "삭제된 메시지입니다", seen: "읽음", today: "오늘", yesterday: "어제", loading: "불러오는 중…", react: "반응", copy: "복사", edit: "수정", delete: "삭제", translate: "번역", report: "신고", cancel: "취소", save: "저장", editing: "메시지 수정 중", closed: "종료된 대화입니다", retry: "다시 시도", loadError: "메시지를 불러오지 못했습니다", sendError: "보내지 못했습니다. 눌러서 다시 시도", attachment: "첨부 파일", you: "나", reported: "신고가 접수되었습니다. 감사합니다.")
    /// th
    public static let thai = ChatStrings(chats: "แชท", noConversations: "ยังไม่มีการสนทนา", noMessages: "ยังไม่มีข้อความ ทักทายกันเลย!", placeholder: "ข้อความ", send: "ส่ง", attach: "แนบไฟล์", typingOne: "{name} กำลังพิมพ์…", typingMany: "{count} คนกำลังพิมพ์…", edited: "แก้ไขแล้ว", deleted: "ข้อความนี้ถูกลบแล้ว", seen: "อ่านแล้ว", today: "วันนี้", yesterday: "เมื่อวาน", loading: "กำลังโหลด…", react: "แสดงความรู้สึก", copy: "คัดลอก", edit: "แก้ไข", delete: "ลบ", translate: "แปล", report: "รายงาน", cancel: "ยกเลิก", save: "บันทึก", editing: "กำลังแก้ไขข้อความ", closed: "การสนทนานี้สิ้นสุดแล้ว", retry: "ลองอีกครั้ง", loadError: "โหลดข้อความไม่สำเร็จ", sendError: "ส่งไม่สำเร็จ แตะเพื่อลองอีกครั้ง", attachment: "ไฟล์แนบ", you: "คุณ", reported: "ได้รับรายงานแล้ว ขอบคุณที่แจ้งให้เราทราบ")
    /// vi
    public static let vietnamese = ChatStrings(chats: "Trò chuyện", noConversations: "Chưa có cuộc trò chuyện nào", noMessages: "Chưa có tin nhắn. Hãy gửi lời chào!", placeholder: "Tin nhắn", send: "Gửi", attach: "Đính kèm tệp", typingOne: "{name} đang nhập…", typingMany: "{count} người đang nhập…", edited: "đã sửa", deleted: "Tin nhắn này đã bị xóa", seen: "Đã xem", today: "Hôm nay", yesterday: "Hôm qua", loading: "Đang tải…", react: "Bày tỏ cảm xúc", copy: "Sao chép", edit: "Sửa", delete: "Xóa", translate: "Dịch", report: "Báo cáo", cancel: "Hủy", save: "Lưu", editing: "Đang sửa tin nhắn", closed: "Cuộc trò chuyện này đã kết thúc", retry: "Thử lại", loadError: "Không tải được tin nhắn", sendError: "Không gửi được. Chạm để thử lại.", attachment: "Tệp đính kèm", you: "Bạn", reported: "Đã gửi báo cáo. Cảm ơn bạn.")

    /// The built-ins by language tag.
    public static let all: [String: ChatStrings] = [
        "en": english, "zh-TW": traditionalChinese, "zh-CN": simplifiedChinese,
        "ja": japanese, "ko": korean, "th": thai, "vi": vietnamese,
    ]

    /// The built-in strings closest to a BCP 47 tag (English when none fits).
    public static func forLocale(_ tag: String?) -> ChatStrings {
        guard let tag = tag else { return english }
        if let s = all[tag] { return s }
        let lower = tag.lowercased().replacingOccurrences(of: "_", with: "-")
        if lower.hasPrefix("zh") {
            return ["hant", "tw", "hk", "mo"].contains(where: { lower.contains($0) }) ? traditionalChinese : simplifiedChinese
        }
        return all[String(lower.split(separator: "-").first ?? "")] ?? english
    }
}
