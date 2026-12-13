import NonSleepCore
import NonSleepSystem
import SwiftUI

struct RuleEditorView: View {
    let title: String
    let ruleID: UUID
    let sources: RuleEditorSources
    let onSave: (Rule) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: RuleDraft
    @State private var runningApps: [AppChoice]
    @State private var processes: [RunningProcessList.Entry]
    @State private var processQuery = ""
    @State private var error: RuleDraftError?
    @State private var pickerMessage: String?

    init(title: String, ruleID: UUID, draft: RuleDraft, sources: RuleEditorSources, onSave: @escaping (Rule) -> Void) {
        self.title = title
        self.ruleID = ruleID
        self.sources = sources
        self.onSave = onSave
        _draft = State(initialValue: draft)
        // Loaded up front, not in onAppear, so the first frame already lists them.
        _runningApps = State(initialValue: sources.runningApps())
        _processes = State(initialValue: sources.runningProcesses())
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("이름", text: $draft.name, prompt: Text("예: 영상 내보내는 동안"))
                }
                Section("조건") {
                    Picker("종류", selection: $draft.kind) {
                        ForEach(RuleConditionKind.allCases) { kind in
                            Text(kind.title).tag(kind)
                        }
                    }
                    .pickerStyle(.segmented)
                    switch draft.kind {
                    case .app: appFields
                    case .process: processFields
                    case .schedule: scheduleFields
                    }
                }
                Section("켜둘 대상") {
                    ForEach(KeepAwakeTarget.allCases, id: \.self) { target in
                        Toggle(target.settingsTitle, isOn: targetBinding(target))
                    }
                }
            }
            .formStyle(.grouped)
            Divider()
            HStack(spacing: 12) {
                if let error {
                    Label(error.message, systemImage: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("취소", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("저장", action: save)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(16)
        }
        .frame(width: 500, height: 680)
        .navigationTitle(title)
    }

    // MARK: Condition fields

    @ViewBuilder private var appFields: some View {
        Picker("실행 중인 앱", selection: $draft.app) {
            Text("선택 안 함").tag(AppChoice?.none)
            ForEach(appOptions, id: \.self) { app in
                Text(app.displayName).tag(AppChoice?.some(app))
            }
        }
        LabeledContent("번들 ID") {
            Text(draft.app?.bundleID ?? "—")
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
        }
        HStack {
            Button("응용 프로그램에서 선택…", action: chooseApplication)
            Button("목록 새로 고침") { runningApps = sources.runningApps() }
        }
        if let pickerMessage {
            Text(pickerMessage).font(.callout).foregroundStyle(.red)
        }
    }

    @ViewBuilder private var processFields: some View {
        TextField("검색", text: $processQuery, prompt: Text("작업 이름 또는 PID"))
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(filteredProcesses, id: \.identity) { entry in
                    processRow(entry)
                }
            }
        }
        .frame(height: 120)
        .overlay {
            if filteredProcesses.isEmpty {
                Text("일치하는 작업이 없습니다.").foregroundStyle(.secondary)
            }
        }
        LabeledContent("선택한 작업") {
            Text(verbatim: draft.process.map { "\($0.name) (PID \(String($0.identity.pid)))" } ?? "없음")
                .foregroundStyle(.secondary)
        }
        HStack {
            Text("작업이 끝나면 이 규칙은 자동으로 지워집니다.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Spacer()
            Button("목록 새로 고침") { processes = sources.runningProcesses() }
        }
    }

    private func processRow(_ entry: RunningProcessList.Entry) -> some View {
        let isSelected = draft.process == entry
        return Button {
            draft.process = entry
        } label: {
            HStack {
                Text(entry.name).lineLimit(1)
                Spacer()
                Text(verbatim: "PID \(String(entry.identity.pid))")
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? .white : .secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(isSelected ? Color.accentColor : .clear, in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder private var scheduleFields: some View {
        LabeledContent("요일") {
            HStack(spacing: 4) {
                ForEach(1...7, id: \.self) { day in
                    Toggle(SettingsText.weekdaySymbols[day - 1], isOn: weekdayBinding(day))
                        .toggleStyle(.button)
                }
            }
        }
        Toggle("하루 종일", isOn: $draft.isAllDay)
        if !draft.isAllDay {
            DatePicker("시작", selection: minuteBinding(\.startMinute), displayedComponents: .hourAndMinute)
            DatePicker("끝", selection: minuteBinding(\.endMinute), displayedComponents: .hourAndMinute)
            if draft.endMinute < draft.startMinute {
                Text("끝 시각이 시작보다 이르므로 다음 날 \(SettingsText.time(draft.endMinute))에 끝납니다.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Helpers

    private var appOptions: [AppChoice] {
        guard let selected = draft.app, !runningApps.contains(selected) else { return runningApps }
        return [selected] + runningApps
    }

    private var filteredProcesses: [RunningProcessList.Entry] {
        let query = processQuery.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return processes }
        return processes.filter {
            $0.name.localizedCaseInsensitiveContains(query) || String($0.identity.pid).hasPrefix(query)
        }
    }

    private func chooseApplication() {
        guard let url = sources.chooseApplication() else { return }
        if let app = AppChoice(appURL: url) {
            draft.app = app
            pickerMessage = nil
        } else {
            pickerMessage = "\(url.lastPathComponent)에서 번들 ID를 읽을 수 없습니다."
        }
    }

    private func targetBinding(_ target: KeepAwakeTarget) -> Binding<Bool> {
        Binding(
            get: { draft.targets.contains(target) },
            set: { isOn in
                if isOn { draft.targets.insert(target) } else { draft.targets.remove(target) }
            }
        )
    }

    private func weekdayBinding(_ day: Int) -> Binding<Bool> {
        Binding(
            get: { draft.weekdays.contains(day) },
            set: { isOn in
                if isOn { draft.weekdays.insert(day) } else { draft.weekdays.remove(day) }
            }
        )
    }

    /// Bridges minutes after midnight to the Date a DatePicker edits, on a fixed day without DST changes.
    private func minuteBinding(_ keyPath: WritableKeyPath<RuleDraft, Int>) -> Binding<Date> {
        let calendar = Calendar.current
        let base = calendar.startOfDay(for: Date(timeIntervalSinceReferenceDate: 0))
        return Binding(
            get: { base.addingTimeInterval(TimeInterval(draft[keyPath: keyPath] * 60)) },
            set: { date in
                let parts = calendar.dateComponents([.hour, .minute], from: date)
                draft[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }

    private func save() {
        do {
            onSave(try draft.makeRule(id: ruleID))
            dismiss()
        } catch {
            self.error = error
        }
    }
}
