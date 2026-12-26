import AVFAudio
import SwiftUI
import UserNotifications

@main
@MainActor
struct SleepCatApp: App {
    @UIApplicationDelegateAdaptor(SleepCatDelegate.self) private var appDelegate
    @State private var purr = Purr()

    var body: some Scene {
        WindowGroup { SleepCatHomeView(purr: purr) }
    }
}

@MainActor
final class SleepCatDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        #if DEBUG && targetEnvironment(simulator)
        let id = notification.request.identifier
        let line = "\(Date.now.ISO8601Format()) id=\(id) title=\(notification.request.content.title)\n"
        Self.append(line, to: "delivery.txt")
        #endif
        #if targetEnvironment(simulator)
        completionHandler([.banner, .list])
        #else
        completionHandler([.banner, .sound, .list])
        #endif
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        completionHandler()
    }

    nonisolated private static func append(_ line: String, to name: String) {
        let url = URL.documentsDirectory.appending(path: name)
        let previous = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        try? (previous + line).write(to: url, atomically: true, encoding: .utf8)
    }
}

enum RecordStore {
    private static var fileURL: URL {
        let directory = URL.applicationSupportDirectory.appending(path: "SleepCat", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "sleep-records.json")
    }

    static func load(from url: URL = fileURL) throws -> [SleepRecord] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let records = try decoder.decode([SleepRecord].self, from: data)
        return records.sorted { $0.date > $1.date }
    }

    static func save(_ records: [SleepRecord], to url: URL = fileURL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(records).write(to: url, options: .atomic)
    }
}

@MainActor
private struct SleepCatHomeView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("workdayBedtimeMinutes") private var workdayMinutes = 23 * 60 + 30
    @AppStorage("weekendBedtimeMinutes") private var weekendMinutes = 22 * 60 + 30
    @State private var scheduler: BedtimeScheduler?
    @State private var records: [SleepRecord] = []
    @State private var recordsLoaded = false
    @State private var errorMessage: String?
    @State private var showSettings = false
    @State private var draftWorkdayMinutes = 23 * 60 + 30
    @State private var draftWeekendMinutes = 22 * 60 + 30
    @State private var pendingCount = 0
    @State private var notificationStatus: UNAuthorizationStatus = .notDetermined
    let purr: Purr

    private var schedules: [Int: Int] {
        BedtimePlanner.weekdayMinutes(workday: workdayMinutes, weekend: weekendMinutes)
    }

    private var completedNightIDs: Set<String> { SleepRules.completedNightIDs(records: records, calendar: .current) }

    var body: some View {
        TimelineView(.everyMinute) { context in
            home(at: context.date)
        }
    }

    private func home(at now: Date) -> some View {
        let currentNightID = BedtimePlanner.nightIdentifier(containing: now)
        let progress = SleepRules.progress(records: records, through: now, calendar: .current)
        return ZStack {
            Color(red: 0.055, green: 0.075, blue: 0.105).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 22) {
                    HStack {
                        Text("猫先睡了").font(.system(size: 24, weight: .semibold, design: .rounded))
                        Spacer()
                        Button { showSettings = true } label: {
                            Image(systemName: "slider.horizontal.3").font(.title3).padding(11)
                                .background(.white.opacity(0.08), in: Circle())
                        }
                        .accessibilityLabel("就寝设置")
                    }

                    VStack(spacing: 9) {
                        catIllustration
                            .resizable().scaledToFit().frame(width: 260, height: 260)
                            .accessibilityLabel("蜷起来睡着的猫")
                        Text(progress.welcomedBack ? "欢迎回来" : (purr.isPlaying ? "猫已经睡着啦" : "今晚也早点休息吧"))
                            .font(.system(size: 25, weight: .medium, design: .rounded))
                        Text("工作日 \(timeText(workdayMinutes))  ·  周末 \(timeText(weekendMinutes))")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.66))
                    }

                    Button(action: sleepTogether) {
                        Label(purr.isPlaying ? "我们一起睡觉" : "一起睡觉", systemImage: "moon.zzz.fill")
                            .font(.system(size: 18, weight: .semibold))
                            .frame(maxWidth: .infinity).padding(.vertical, 17)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.75, green: 0.51, blue: 0.37))
                    .foregroundStyle(Color(red: 0.12, green: 0.08, blue: 0.06))
                    .accessibilityIdentifier("sleep")

                    if completedNightIDs.contains(currentNightID) {
                        Text("已打卡 · 呼噜声播放 15 分钟，结尾渐弱")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.7))
                            .accessibilityIdentifier("sleptStatus")
                    }

                    if purr.isPlaying {
                        Button("播放中 · 停止呼噜声") { purr.stop() }
                            .font(.subheadline).foregroundStyle(.white.opacity(0.75))
                            .accessibilityIdentifier("stopPurr")
                    }

                    reminderControl

                    VStack(alignment: .leading, spacing: 6) {
                        Text("连续按时 \(progress.streak) 晚").accessibilityIdentifier("streakText")
                        Text("这周的灯：\(progress.lampAvailable ? "还在" : "用掉了")").accessibilityIdentifier("lampText")
                        Text("已经得到：\(progress.gifts.isEmpty ? "还没有礼物" : progress.gifts.joined(separator: "、"))").accessibilityIdentifier("giftsText")
                        Text(progress.nightsToNextGift == 0 ? "礼物都收齐啦" : "离下一件礼物还差 \(progress.nightsToNextGift) 晚").accessibilityIdentifier("nextGiftText")
                        Text("体型：\(progress.size.rawValue)").accessibilityIdentifier("sizeText")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.72))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 4)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("最近的晚安").font(.headline)
                        if records.isEmpty {
                            Text("每次点下「一起睡觉」，这里就会留下一个小记号。")
                                .font(.subheadline).foregroundStyle(.white.opacity(0.6))
                        } else {
                            ForEach(records.prefix(5)) { record in
                                HStack {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color(red: 0.75, green: 0.72, blue: 0.55))
                                    Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                    Spacer()
                                }.font(.subheadline)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))

                    if let message = errorMessage ?? purr.errorMessage {
                        Text(message).font(.footnote).foregroundStyle(.orange).accessibilityIdentifier("errorMessage")
                    }
                }
                .foregroundStyle(Color(red: 0.93, green: 0.91, blue: 0.87))
                .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 28)
            }
        }
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSettings) { settingsSheet }
        .task {
            loadRecords()
            configureProbeIfNeeded()
            if scheduler == nil {
                let imageURL = Bundle.main.url(forResource: "cat", withExtension: "png") ?? URL.documentsDirectory.appending(path: "missing-cat.png")
                let service = BedtimeScheduler(imageURL: imageURL)
                scheduler = service
            }
            await refreshSchedule()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshSchedule() } }
        }
    }

    private var catIllustration: Image {
        guard let path = Bundle.main.path(forResource: "cat", ofType: "png"),
              let image = UIImage(contentsOfFile: path) else { return Image(systemName: "moon.zzz.fill") }
        return Image(uiImage: image)
    }

    private var settingsSheet: some View {
        NavigationStack {
            Form {
                Section("工作日") { timePicker(title: "周一至周五", minutes: $draftWorkdayMinutes) }
                Section("周末") { timePicker(title: "周六、周日", minutes: $draftWeekendMinutes) }
                Section {
                    Text("就寝时间范围：18:00–23:59 或 00:00–05:59。每天会在设定时间前 30 分钟、到点和 20 分钟后提醒。")
                    if !BedtimePlanner.isAllowedBedtime(draftWorkdayMinutes) || !BedtimePlanner.isAllowedBedtime(draftWeekendMinutes) {
                        Text("时间超出范围，请调整后再保存。原有提醒会保留。")
                            .foregroundStyle(.orange).accessibilityIdentifier("timeRangeWarning")
                    }
                }
            }
            .navigationTitle("就寝设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("保存") { saveSettings() }
                    .disabled(!BedtimePlanner.isAllowedBedtime(draftWorkdayMinutes) || !BedtimePlanner.isAllowedBedtime(draftWeekendMinutes))
            } }
            .onAppear {
                draftWorkdayMinutes = workdayMinutes
                draftWeekendMinutes = weekendMinutes
            }
            .preferredColorScheme(.dark)
        }
    }

    private func timePicker(title: String, minutes: Binding<Int>) -> some View {
        DatePicker(title, selection: Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(minutes.wrappedValue * 60)) },
            set: { value in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: value)
                minutes.wrappedValue = (parts.hour ?? 23) * 60 + (parts.minute ?? 30)
            }
        ), displayedComponents: .hourAndMinute)
    }

    @ViewBuilder private var reminderControl: some View {
        switch notificationStatus {
        case .authorized, .provisional:
            Label("已安排 \(pendingCount) 条提醒", systemImage: "bell.badge.fill")
                .font(.subheadline).foregroundStyle(.white.opacity(0.68))
                .frame(maxWidth: .infinity).padding(.vertical, 12)
        case .denied:
            VStack(spacing: 8) {
                Text("通知权限已关闭").font(.subheadline)
                Button("前往系统设置") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
                    .buttonStyle(.bordered).accessibilityIdentifier("enableReminders")
            }.frame(maxWidth: .infinity)
        default:
            Button(action: enableReminders) {
                Label("开启三条提醒", systemImage: "bell.badge")
                    .font(.system(size: 16, weight: .medium))
                    .frame(maxWidth: .infinity).padding(.vertical, 14)
            }
            .buttonStyle(.bordered).tint(.white.opacity(0.75))
            .accessibilityIdentifier("enableReminders")
        }
    }

    private func sleepTogether() {
        guard recordsLoaded else {
            errorMessage = "晚安记录暂时读不到，原记录已保留，请重开应用后再试。"
            return
        }
        let now = Date.now
        let calendar = Calendar.current
        let target = SleepRules.target(for: now, weekdayMinutes: schedules, calendar: calendar)
        let record = SleepRecord(date: now, target: target, calendar: calendar)
        if !completedNightIDs.contains(record.nightID) {
            var updated = records
            updated.insert(record, at: 0)
            do { try RecordStore.save(updated); records = updated }
            catch { errorMessage = "晚安记录暂时没存好，请再点一次。"; return }
        }
        purr.play()
        Task {
            do {
                try await scheduler?.markAsleep(at: now)
                try await scheduler?.exportPending()
                pendingCount = await scheduler?.pendingRequests().count ?? 0
            } catch { errorMessage = "当晚提醒暂时没能取消。" }
        }
    }

    private func loadRecords() {
        do {
            records = try RecordStore.load()
            recordsLoaded = true
        } catch {
            recordsLoaded = false
            errorMessage = "晚安记录暂时读不到，原记录已保留；请重开应用后再试。"
        }
    }

    private func enableReminders() {
        guard let scheduler else { return }
        Task {
            do {
                let allowed = try await scheduler.requestPermissionAndSchedule(weekdayMinutes: schedules,
                                                                               completedNightIDs: completedNightIDs)
                notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
                guard allowed else { errorMessage = "通知权限未开启，可以稍后在系统设置里打开。"; return }
                pendingCount = await scheduler.pendingRequests().count
            }
            catch { errorMessage = "提醒没有排好，请稍后再试。" }
            do { try await scheduler.exportPending() }
            catch { errorMessage = "提醒清单没能保存。" }
        }
    }

    private func refreshSchedule() async {
        guard let scheduler else { return }
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        do {
            try await scheduler.refresh(weekdayMinutes: schedules, completedNightIDs: completedNightIDs)
            pendingCount = await scheduler.pendingRequests().count
        }
        catch { errorMessage = "提醒没有更新，请稍后再试。" }
        if notificationStatus == .authorized || notificationStatus == .provisional {
            do { try await scheduler.exportPending() }
            catch { errorMessage = "提醒清单没能保存。" }
        }
    }

    private func saveSettings() {
        guard BedtimePlanner.isAllowedBedtime(draftWorkdayMinutes),
              BedtimePlanner.isAllowedBedtime(draftWeekendMinutes) else { return }
        workdayMinutes = draftWorkdayMinutes
        weekendMinutes = draftWeekendMinutes
        showSettings = false
        Task { await refreshSchedule() }
    }

    private func configureProbeIfNeeded() {
        #if DEBUG && targetEnvironment(simulator)
        guard ProcessInfo.processInfo.arguments.contains("-O56Probe") else { return }
        let target = Calendar.current.date(byAdding: .minute, value: 32, to: .now) ?? .now
        let parts = Calendar.current.dateComponents([.hour, .minute], from: target)
        let value = (parts.hour ?? 23) * 60 + (parts.minute ?? 30)
        workdayMinutes = value
        weekendMinutes = value
        #endif
    }

    private func timeText(_ minute: Int) -> String {
        String(format: "%02d:%02d", minute / 60, minute % 60)
    }
}
