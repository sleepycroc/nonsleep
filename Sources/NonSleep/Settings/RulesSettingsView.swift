import NonSleepCore
import SwiftUI

struct RulesSettingsView: View {
    let sources: RuleEditorSources

    @EnvironmentObject private var engine: AppEngine
    @State private var selection: UUID?
    @State private var editing: EditRequest?
    @State private var pendingDeletion: Rule?

    private struct EditRequest: Identifiable {
        let id: UUID
        let draft: RuleDraft
        let isNew: Bool
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("조건이 맞는 동안 고른 대상을 자동으로 켜둡니다.")
                .foregroundStyle(.secondary)
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(engine.rules) { rule in
                        RuleRow(rule: rule, isActive: engine.activeRuleIDs.contains(rule.id)) {
                            engine.toggleRule(id: rule.id)
                        }
                        .tag(rule.id)
                    }
                }
                .contextMenu(forSelectionType: UUID.self) { ids in
                    if let rule = rule(ids.first) {
                        Button("편집…") { edit(rule) }
                        Button("삭제…", role: .destructive) { pendingDeletion = rule }
                    }
                } primaryAction: { ids in
                    if let rule = rule(ids.first) { edit(rule) }
                }
                .overlay {
                    if engine.rules.isEmpty {
                        Text("아직 규칙이 없습니다.\n+ 버튼으로 첫 규칙을 추가하세요.")
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.secondary)
                    }
                }
                Divider()
                HStack(spacing: 2) {
                    Button(action: add) {
                        Image(systemName: "plus").frame(width: 22, height: 18)
                    }
                    .help("규칙 추가")
                    Button {
                        pendingDeletion = rule(selection)
                    } label: {
                        Image(systemName: "minus").frame(width: 22, height: 18)
                    }
                    .help("규칙 삭제")
                    .disabled(selection == nil)
                    Spacer()
                    Button("편집…") {
                        if let rule = rule(selection) { edit(rule) }
                    }
                    .disabled(selection == nil)
                }
                .buttonStyle(.borderless)
                .padding(6)
            }
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color(nsColor: .separatorColor)))
            .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .padding(20)
        .sheet(item: $editing) { request in
            RuleEditorView(
                title: request.isNew ? "새 규칙" : "규칙 편집",
                ruleID: request.id,
                draft: request.draft,
                sources: sources
            ) { rule in
                if request.isNew { engine.addRule(rule) } else { engine.updateRule(rule) }
                selection = rule.id
            }
        }
        .confirmationDialog(
            "'\(pendingDeletion?.name ?? "")' 규칙을 삭제할까요?",
            isPresented: Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: pendingDeletion
        ) { rule in
            Button("삭제", role: .destructive) {
                engine.deleteRule(id: rule.id)
                if selection == rule.id { selection = nil }
            }
            Button("취소", role: .cancel) {}
        } message: { _ in
            Text("삭제한 규칙은 되돌릴 수 없습니다.")
        }
    }

    private func rule(_ id: UUID?) -> Rule? {
        engine.rules.first { $0.id == id }
    }

    private func add() {
        editing = EditRequest(id: UUID(), draft: RuleDraft(), isNew: true)
    }

    private func edit(_ rule: Rule) {
        editing = EditRequest(id: rule.id, draft: RuleDraft(rule: rule), isNew: false)
    }
}

private struct RuleRow: View {
    let rule: Rule
    let isActive: Bool
    let toggle: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: rule.condition.settingsSymbol)
                .font(.title3)
                .foregroundStyle(.secondary)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(rule.name).fontWeight(.medium)
                    if isActive {
                        Text("작동 중")
                            .font(.caption)
                            .foregroundStyle(.green)
                    }
                }
                Text(rule.condition.settingsSummary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text("대상: \(rule.targets.settingsSummary)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Toggle("사용", isOn: Binding(get: { rule.isEnabled }, set: { _ in toggle() }))
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.vertical, 4)
    }
}
